-- Normalize legacy metadata lengths without changing payment values, then make
-- delete build every aligned output array from the original ordinals.
update public.reportes_ventas rv
set comentarios_abonos = coalesce((
      select jsonb_agg(rv.comentarios_abonos->i order by i)
      from generate_series(0, jsonb_array_length(coalesce(rv.abonos, '[]'::jsonb)) - 1) as positions(i)
    ), '[]'::jsonb),
    fechas_abonos = coalesce((
      select jsonb_agg(rv.fechas_abonos->i order by i)
      from generate_series(0, jsonb_array_length(coalesce(rv.abonos, '[]'::jsonb)) - 1) as positions(i)
    ), '[]'::jsonb)
where (
    jsonb_array_length(coalesce(rv.comentarios_abonos, '[]'::jsonb)) <> jsonb_array_length(coalesce(rv.abonos, '[]'::jsonb))
    or jsonb_array_length(coalesce(rv.fechas_abonos, '[]'::jsonb)) <> jsonb_array_length(coalesce(rv.abonos, '[]'::jsonb))
  )
  and not exists (
    select 1 from public.facturas_maestras fm
    where fm.organization_id = rv.organization_id
      and fm.ref_fact = rv.ref_fact
      and fm.operational_status = 'cancelled'
  );

create or replace function public.enterprise_delete_report_payment(
  p_request_id uuid,
  p_ref_fact text,
  p_row_number integer,
  p_report_name text,
  p_payment_index integer,
  p_expected_amount numeric,
  p_expected_receipt bigint default null,
  p_expected_comment text default '',
  p_expected_date date default null,
  p_expected_method text default null,
  p_expected_check_number text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  org uuid := public.require_current_organization_id();
  row_data public.reportes_ventas%rowtype;
  n integer;
  actual_method text;
  actual_check_number text;
  normalized_methods text[];
  normalized_check_numbers text[];
  payments jsonb;
  comments jsonb;
  dates jsonb;
  receipts bigint[];
  methods text[];
  check_numbers text[];
begin
  if p_request_id is null
     or nullif(btrim(coalesce(p_ref_fact, '')), '') is null
     or p_row_number < 1
     or p_payment_index < 0
     or p_expected_amount <= 0 then
    raise exception 'invalid_payment';
  end if;

  if exists (
    select 1
    from public.enterprise_requests
    where organization_id = org and request_id = p_request_id
  ) then
    return;
  end if;

  select * into row_data
  from public.reportes_ventas
  where organization_id = org
    and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number
    and mes_reporte = btrim(p_report_name)
  for update;

  if not found then raise exception 'report_row_not_found'; end if;

  if exists (
    select 1
    from public.facturas_maestras
    where organization_id = org
      and ref_fact = row_data.ref_fact
      and operational_status = 'cancelled'
  ) then
    raise exception 'invoice_cancelled';
  end if;

  n := jsonb_array_length(coalesce(row_data.abonos, '[]'::jsonb));
  if p_payment_index >= n then raise exception 'payment_conflict'; end if;

  normalized_methods := coalesce(
    row_data.metodos_pago_abonos,
    array_fill(null::text, array[n])
  );
  normalized_check_numbers := coalesce(
    row_data.numeros_cheque_abonos,
    array_fill(null::text, array[n])
  );
  if cardinality(normalized_methods) <> n then
    normalized_methods := array(
      select normalized_methods[i]
      from generate_series(1, n) as positions(i)
    );
  end if;
  if cardinality(normalized_check_numbers) <> n then
    normalized_check_numbers := array(
      select normalized_check_numbers[i]
      from generate_series(1, n) as positions(i)
    );
  end if;

  actual_method := normalized_methods[p_payment_index + 1];
  actual_check_number := normalized_check_numbers[p_payment_index + 1];
  if (row_data.abonos->>p_payment_index)::numeric is distinct from p_expected_amount
     or row_data.numeros_recibo[p_payment_index + 1] is distinct from p_expected_receipt
     or btrim(coalesce(row_data.comentarios_abonos->>p_payment_index, '')) is distinct from btrim(coalesce(p_expected_comment, ''))
     or nullif(btrim(row_data.fechas_abonos->>p_payment_index), '')::date is distinct from p_expected_date
     or actual_method is distinct from p_expected_method
     or actual_check_number is distinct from nullif(btrim(p_expected_check_number), '') then
    raise exception 'payment_conflict';
  end if;

  payments := coalesce((
    select jsonb_agg(row_data.abonos->(i - 1) order by i)
    from generate_series(1, n) as positions(i)
    where i <> p_payment_index + 1
  ), '[]'::jsonb);
  comments := coalesce((
    select jsonb_agg(nullif(btrim(coalesce(row_data.comentarios_abonos->>(i - 1), '')), '') order by i)
    from generate_series(1, n) as positions(i)
    where i <> p_payment_index + 1
  ), '[]'::jsonb);
  dates := coalesce((
    select jsonb_agg(nullif(btrim(row_data.fechas_abonos->>(i - 1)), '') order by i)
    from generate_series(1, n) as positions(i)
    where i <> p_payment_index + 1
  ), '[]'::jsonb);
  receipts := array(
    select row_data.numeros_recibo[i]
    from generate_series(1, n) as positions(i)
    where i <> p_payment_index + 1
    order by i
  );
  methods := array(
    select normalized_methods[i]
    from generate_series(1, n) as positions(i)
    where i <> p_payment_index + 1
    order by i
  );
  check_numbers := array(
    select normalized_check_numbers[i]
    from generate_series(1, n) as positions(i)
    where i <> p_payment_index + 1
    order by i
  );

  if cardinality(receipts) <> jsonb_array_length(payments)
     or jsonb_array_length(comments) <> jsonb_array_length(payments)
     or jsonb_array_length(dates) <> jsonb_array_length(payments)
     or cardinality(methods) <> jsonb_array_length(payments)
     or cardinality(check_numbers) <> jsonb_array_length(payments) then
    raise exception 'payment_alignment';
  end if;

  update public.reportes_ventas
  set abonos = payments,
      comentarios_abonos = comments,
      fechas_abonos = dates,
      numeros_recibo = receipts,
      metodos_pago_abonos = methods,
      numeros_cheque_abonos = check_numbers
  where organization_id = org
    and ref_fact = row_data.ref_fact
    and nro_fila = p_row_number
    and mes_reporte = btrim(p_report_name);

  insert into public.report_payment_audit(
    organization_id, report_name, row_number, factura_id, payment_index,
    operation, previous_value, previous_date, previous_receipt,
    previous_comment, previous_method, previous_check_number, details
  ) values (
    org, btrim(p_report_name), p_row_number, row_data.ref_fact, p_payment_index,
    'delete', p_expected_amount, p_expected_date, p_expected_receipt,
    nullif(btrim(coalesce(p_expected_comment, '')), ''), p_expected_method,
    nullif(btrim(p_expected_check_number), ''),
    jsonb_build_object('request_id', p_request_id)
  );

  insert into public.enterprise_requests(organization_id, request_id, action, result)
  values (
    org, p_request_id, 'delete_report_payment',
    jsonb_build_object('ref_fact', row_data.ref_fact, 'payment_index', p_payment_index)
  );
end;
$function$;

revoke all on function public.enterprise_delete_report_payment(uuid,text,integer,text,integer,numeric,bigint,text,date,text,text) from public;
revoke all on function public.enterprise_delete_report_payment(uuid,text,integer,text,integer,numeric,bigint,text,date,text,text) from anon;
grant execute on function public.enterprise_delete_report_payment(uuid,text,integer,text,integer,numeric,bigint,text,date,text,text) to authenticated;

notify pgrst, 'reload schema';

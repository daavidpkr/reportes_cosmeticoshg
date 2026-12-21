begin;

-- Final canonical payment boundary.  reportes_ventas stores only the
-- operational payment arrays; sale and cancellation state come from the
-- organization-scoped invoice master.
drop function if exists public.enterprise_upsert_report_payment(
  uuid, integer, text, integer, boolean, numeric, bigint, text, date,
  numeric, bigint, text, date
);

create function public.enterprise_upsert_report_payment(
  p_request_id uuid,
  p_ref_fact text,
  p_row_number integer,
  p_report_name text,
  p_payment_index integer,
  p_is_new boolean,
  p_expected_amount numeric,
  p_expected_receipt bigint,
  p_expected_comment text,
  p_expected_date date,
  p_new_amount numeric,
  p_new_receipt bigint,
  p_new_comment text,
  p_new_date date
) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  org uuid := public.require_current_organization_id();
  row_data public.reportes_ventas%rowtype;
  invoice_total numeric;
  invoice_status text;
  payment_count integer;
  actual_amount numeric;
  actual_receipt bigint;
  actual_comment text;
  actual_date date;
  previous_paid numeric := 0;
  new_paid numeric := 0;
  payments jsonb;
  comments jsonb;
  dates jsonb;
  receipts bigint[];
begin
  if p_request_id is null or nullif(btrim(coalesce(p_ref_fact, '')), '') is null
     or p_row_number is null or p_row_number < 1
     or nullif(btrim(coalesce(p_report_name, '')), '') is null
     or p_payment_index is null or p_payment_index < 0
     or p_new_amount is null or p_new_amount <= 0 then
    raise exception using message = 'invalid_payment', hint = 'verify_payload';
  end if;

  if exists (select 1 from public.enterprise_requests
             where organization_id = org and request_id = p_request_id) then
    return;
  end if;

  select * into row_data
  from public.reportes_ventas rv
  where rv.organization_id = org
    and rv.ref_fact = btrim(p_ref_fact)
    and rv.nro_fila = p_row_number
    and rv.mes_reporte = btrim(p_report_name)
  for update;
  if not found then
    raise exception using message = 'report_row_not_found', hint = 'reload_report';
  end if;

  select f.venta, f.operational_status
    into invoice_total, invoice_status
  from public.facturas_maestras f
  where f.organization_id = org and f.ref_fact = row_data.ref_fact
  for update;
  if not found then
    raise exception using message = 'invoice_not_found', hint = 'reload_report';
  end if;
  if invoice_status = 'cancelled' then
    raise exception using message = 'invoice_cancelled', hint = 'cancelled_invoice_locked';
  end if;
  invoice_total := round(coalesce(invoice_total, 0), 2);

  payments := coalesce(row_data.abonos, '[]'::jsonb);
  comments := coalesce(row_data.comentarios_abonos, '[]'::jsonb);
  dates := coalesce(row_data.fechas_abonos, '[]'::jsonb);
  receipts := coalesce(row_data.numeros_recibo, '{}'::bigint[]);
  payment_count := jsonb_array_length(payments);
  previous_paid := round(coalesce((select sum(value::numeric)
    from jsonb_array_elements_text(payments) value), 0), 2);

  if p_is_new then
    if p_payment_index <> payment_count then
      raise exception using message = 'payment_conflict', hint = 'reload_and_confirm';
    end if;
    payments := payments || jsonb_build_array(round(p_new_amount, 2));
    comments := comments || jsonb_build_array(nullif(btrim(coalesce(p_new_comment, '')), ''));
    dates := dates || jsonb_build_array(p_new_date);
    receipts := array_append(receipts, p_new_receipt);
  else
    if p_payment_index >= payment_count then
      raise exception using message = 'payment_conflict', hint = 'reload_and_confirm';
    end if;
    actual_amount := round(nullif(btrim(payments->>p_payment_index), '')::numeric, 2);
    actual_receipt := receipts[p_payment_index + 1];
    actual_comment := btrim(coalesce(comments->>p_payment_index, ''));
    actual_date := nullif(btrim(dates->>p_payment_index), '')::date;
    if actual_amount is distinct from round(p_expected_amount, 2)
       or actual_receipt is distinct from p_expected_receipt
       or actual_comment is distinct from btrim(coalesce(p_expected_comment, ''))
       or actual_date is distinct from p_expected_date then
      raise exception using message = 'payment_conflict', hint = 'reload_and_confirm';
    end if;
    payments := jsonb_set(payments, array[p_payment_index::text], to_jsonb(round(p_new_amount, 2)));
    comments := jsonb_set(comments, array[p_payment_index::text],
      coalesce(to_jsonb(nullif(btrim(coalesce(p_new_comment, '')), '')), 'null'::jsonb));
    dates := jsonb_set(dates, array[p_payment_index::text],
      coalesce(to_jsonb(p_new_date), 'null'::jsonb));
    if coalesce(array_length(receipts, 1), 0) < payment_count then
      receipts := receipts || array_fill(null::bigint, array[payment_count - coalesce(array_length(receipts, 1), 0)]);
    end if;
    receipts[p_payment_index + 1] := p_new_receipt;
  end if;

  new_paid := round(coalesce((select sum(value::numeric)
    from jsonb_array_elements_text(payments) value), 0), 2);
  if new_paid > invoice_total + .005 then
    raise exception using message = 'payment_overpayment', hint = 'payment_total_exceeds_invoice';
  end if;

  update public.reportes_ventas
  set abonos = payments, comentarios_abonos = comments,
      fechas_abonos = dates, numeros_recibo = receipts
  where organization_id = org and ref_fact = row_data.ref_fact
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);

  insert into public.report_payment_audit(
    organization_id, report_name, row_number, factura_id, payment_index,
    operation, previous_value, new_value, previous_date, new_date,
    previous_receipt, new_receipt, previous_comment, new_comment, details
  ) values (
    org, btrim(p_report_name), p_row_number, row_data.ref_fact, p_payment_index,
    'upsert', case when p_is_new then null else p_expected_amount end, p_new_amount,
    case when p_is_new then null else p_expected_date end, p_new_date,
    case when p_is_new then null else p_expected_receipt end, p_new_receipt,
    case when p_is_new then null else nullif(btrim(coalesce(p_expected_comment, '')), '') end,
    nullif(btrim(coalesce(p_new_comment, '')), ''),
    jsonb_build_object('request_id', p_request_id, 'is_new', p_is_new,
      'previous_paid', previous_paid, 'new_paid', new_paid,
      'previous_balance', round(invoice_total - previous_paid, 2),
      'new_balance', round(invoice_total - new_paid, 2),
      'invoice_total_source', 'facturas_maestras.venta')
  );

  insert into public.enterprise_requests(organization_id, request_id, action, result)
  values (org, p_request_id, 'upsert_report_payment',
    jsonb_build_object('ref_fact', row_data.ref_fact, 'row_number', p_row_number,
      'payment_index', p_payment_index, 'paid', new_paid,
      'balance', round(invoice_total - new_paid, 2)));
end;
$$;

revoke all on function public.enterprise_upsert_report_payment(
  uuid, text, integer, text, integer, boolean, numeric, bigint, text, date,
  numeric, bigint, text, date
) from public, anon;
grant execute on function public.enterprise_upsert_report_payment(
  uuid, text, integer, text, integer, boolean, numeric, bigint, text, date,
  numeric, bigint, text, date
) to authenticated;

-- Recreate the canonical delete function in this same final migration so the
-- remote schema has exactly one PostgREST-visible signature.
drop function if exists public.enterprise_delete_report_payment(
  uuid, text, integer, text, integer, numeric, bigint, text, date
);

create function public.enterprise_delete_report_payment(
  p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text,
  p_payment_index integer, p_expected_amount numeric,
  p_expected_receipt bigint default null, p_expected_comment text default '',
  p_expected_date date default null
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  org uuid := public.require_current_organization_id();
  row_data public.reportes_ventas%rowtype;
  invoice_status text;
  payment_count integer;
  actual_amount numeric;
  actual_receipt bigint;
  actual_comment text;
  actual_date date;
  payments jsonb := '[]'::jsonb;
  comments jsonb := '[]'::jsonb;
  dates jsonb := '[]'::jsonb;
  receipts bigint[] := '{}'::bigint[];
  i integer;
begin
  if p_request_id is null or nullif(btrim(coalesce(p_ref_fact, '')), '') is null
     or p_row_number is null or p_row_number < 1
     or nullif(btrim(coalesce(p_report_name, '')), '') is null
     or p_payment_index is null or p_payment_index < 0
     or p_expected_amount is null or p_expected_amount <= 0 then
    raise exception using message = 'invalid_payment', hint = 'verify_payload';
  end if;
  if exists (select 1 from public.enterprise_requests
             where organization_id = org and request_id = p_request_id) then
    return;
  end if;

  select * into row_data from public.reportes_ventas rv
  where rv.organization_id = org and rv.ref_fact = btrim(p_ref_fact)
    and rv.nro_fila = p_row_number and rv.mes_reporte = btrim(p_report_name)
  for update;
  if not found then
    raise exception using message = 'report_row_not_found', hint = 'reload_report';
  end if;
  select f.operational_status into invoice_status
  from public.facturas_maestras f
  where f.organization_id = org and f.ref_fact = row_data.ref_fact
  for update;
  if not found then
    raise exception using message = 'invoice_not_found', hint = 'reload_report';
  end if;
  if invoice_status = 'cancelled' then
    raise exception using message = 'invoice_cancelled', hint = 'cancelled_invoice_locked';
  end if;

  payment_count := jsonb_array_length(coalesce(row_data.abonos, '[]'::jsonb));
  if p_payment_index >= payment_count then
    raise exception using message = 'payment_conflict', hint = 'reload_and_confirm';
  end if;
  actual_amount := round(nullif(btrim(row_data.abonos->>p_payment_index), '')::numeric, 2);
  actual_receipt := row_data.numeros_recibo[p_payment_index + 1];
  actual_comment := btrim(coalesce(row_data.comentarios_abonos->>p_payment_index, ''));
  actual_date := nullif(btrim(row_data.fechas_abonos->>p_payment_index), '')::date;
  if actual_amount is distinct from round(p_expected_amount, 2)
     or actual_receipt is distinct from p_expected_receipt
     or actual_comment is distinct from btrim(coalesce(p_expected_comment, ''))
     or actual_date is distinct from p_expected_date then
    raise exception using message = 'payment_conflict', hint = 'reload_and_confirm';
  end if;

  for i in 0..payment_count - 1 loop
    if i <> p_payment_index then
      payments := payments || jsonb_build_array(row_data.abonos->i);
      comments := comments || jsonb_build_array(nullif(btrim(coalesce(row_data.comentarios_abonos->>i, '')), ''));
      dates := dates || jsonb_build_array(nullif(btrim(row_data.fechas_abonos->>i), ''));
      receipts := array_append(receipts, row_data.numeros_recibo[i + 1]);
    end if;
  end loop;
  update public.reportes_ventas
  set abonos = payments, comentarios_abonos = comments,
      fechas_abonos = dates, numeros_recibo = receipts
  where organization_id = org and ref_fact = row_data.ref_fact
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);

  insert into public.report_payment_audit(
    organization_id, report_name, row_number, factura_id, payment_index,
    operation, previous_value, previous_date, previous_receipt, previous_comment, details
  ) values (org, btrim(p_report_name), p_row_number, row_data.ref_fact,
    p_payment_index, 'delete', actual_amount, actual_date, actual_receipt,
    nullif(actual_comment, ''), jsonb_build_object('request_id', p_request_id,
      'metadata_aligned', true, 'canonical_reference', row_data.ref_fact));
  insert into public.enterprise_requests(organization_id, request_id, action, result)
  values (org, p_request_id, 'delete_report_payment',
    jsonb_build_object('ref_fact', row_data.ref_fact, 'row_number', p_row_number,
      'payment_index', p_payment_index));
end;
$$;

revoke all on function public.enterprise_delete_report_payment(
  uuid, text, integer, text, integer, numeric, bigint, text, date
) from public, anon;
grant execute on function public.enterprise_delete_report_payment(
  uuid, text, integer, text, integer, numeric, bigint, text, date
) to authenticated;

notify pgrst, 'reload schema';
commit;

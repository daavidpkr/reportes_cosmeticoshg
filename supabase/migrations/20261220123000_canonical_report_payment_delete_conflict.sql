begin;

-- Keep one unambiguous RPC signature for PostgREST.  The reference is the
-- canonical invoice identifier; row/month remain part of the operational key.
drop function if exists public.enterprise_delete_report_payment(
  uuid, integer, text, integer, numeric, bigint, text, date
);
drop function if exists public.enterprise_delete_report_payment(
  uuid, integer, text, integer, numeric, bigint, text
);

create function public.enterprise_delete_report_payment(
  p_request_id uuid,
  p_ref_fact text,
  p_row_number integer,
  p_report_name text,
  p_payment_index integer,
  p_expected_amount numeric,
  p_expected_receipt bigint default null,
  p_expected_comment text default '',
  p_expected_date date default null
) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  org uuid := public.require_current_organization_id();
  row_data public.reportes_ventas%rowtype;
  invoice_status text;
  count_payments integer;
  actual_amount numeric;
  actual_receipt bigint;
  actual_comment text;
  actual_date date;
  expected_comment text := btrim(coalesce(p_expected_comment, ''));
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
  if exists (
    select 1 from public.enterprise_requests
    where organization_id = org and request_id = p_request_id
  ) then
    return;
  end if;

  -- Lock the exact organization-scoped operational row before reading any
  -- selected payment tuple. This is the concurrency boundary for deletion.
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

  count_payments := jsonb_array_length(coalesce(row_data.abonos, '[]'::jsonb));
  if p_payment_index >= count_payments then
    raise exception using message = 'payment_conflict',
      detail = jsonb_build_object('reason','index_out_of_range','index',p_payment_index,
        'payment_count',count_payments)::text,
      hint = 'reload_and_confirm';
  end if;

  actual_amount := round(nullif(btrim(row_data.abonos->>p_payment_index), '')::numeric, 2);
  actual_receipt := nullif(btrim(row_data.numeros_recibo[p_payment_index + 1]::text), '')::bigint;
  actual_comment := btrim(coalesce(row_data.comentarios_abonos->>p_payment_index, ''));
  actual_date := nullif(btrim(row_data.fechas_abonos->>p_payment_index), '')::date;

  if actual_amount is distinct from round(p_expected_amount, 2)
     or actual_receipt is distinct from p_expected_receipt
     or actual_comment is distinct from expected_comment
     or actual_date is distinct from p_expected_date then
    raise exception using message = 'payment_conflict',
      detail = jsonb_build_object(
        'reason','selected_payment_changed',
        'index',p_payment_index,
        'actual_amount',actual_amount,
        'actual_receipt',actual_receipt,
        'actual_comment',actual_comment,
        'actual_date',actual_date,
        'expected_amount',round(p_expected_amount,2),
        'expected_receipt',p_expected_receipt,
        'expected_comment',expected_comment,
        'expected_date',p_expected_date
      )::text,
      hint = 'reload_and_confirm';
  end if;

  if count_payments > 0 then
    for i in 0..count_payments - 1 loop
      if i <> p_payment_index then
        payments := payments || jsonb_build_array(row_data.abonos->i);
        comments := comments || jsonb_build_array(nullif(btrim(coalesce(row_data.comentarios_abonos->>i, '')), ''));
        dates := dates || jsonb_build_array(nullif(btrim(row_data.fechas_abonos->>i), ''));
        receipts := array_append(receipts, row_data.numeros_recibo[i + 1]);
      end if;
    end loop;
  end if;

  update public.reportes_ventas
  set abonos = payments,
      comentarios_abonos = comments,
      fechas_abonos = dates,
      numeros_recibo = receipts
  where organization_id = org
    and ref_fact = row_data.ref_fact
    and nro_fila = p_row_number
    and mes_reporte = btrim(p_report_name);

  insert into public.report_payment_audit(
    organization_id, report_name, row_number, factura_id, payment_index,
    operation, previous_value, previous_date, previous_receipt, previous_comment, details
  ) values (
    org, btrim(p_report_name), p_row_number, row_data.ref_fact, p_payment_index,
    'delete', actual_amount, actual_date, actual_receipt,
    nullif(actual_comment, ''),
    jsonb_build_object('request_id', p_request_id, 'metadata_aligned', true,
      'canonical_reference', row_data.ref_fact)
  );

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

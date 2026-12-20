begin;

-- The invoice amount is canonical in facturas_maestras.venta.  It is not a
-- column of reportes_ventas; keep the payment row as the sole mutable source
-- for payment metadata and lock the master invoice while validating totals.
create or replace function public.enterprise_upsert_report_payment(
  p_request_id uuid, p_row_number integer, p_report_name text,
  p_payment_index integer, p_is_new boolean,
  p_expected_amount numeric, p_expected_receipt bigint,
  p_expected_comment text, p_expected_date date,
  p_new_amount numeric, p_new_receipt bigint, p_new_comment text, p_new_date date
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
  count_payments integer;
  actual_receipt bigint;
  actual_date date;
  actual_comment text;
  previous_paid numeric := 0;
  new_paid numeric := 0;
  payments jsonb;
  comments jsonb;
  dates jsonb;
  receipts bigint[];
begin
  if p_request_id is null or p_payment_index is null or p_payment_index < 0
     or p_row_number < 1 or nullif(trim(coalesce(p_report_name, '')), '') is null
     or p_new_amount is null or p_new_amount <= 0 then
    raise exception 'invalid payment payload';
  end if;

  if exists (
    select 1 from public.enterprise_requests
    where organization_id = org and request_id = p_request_id
  ) then
    return;
  end if;

  select * into row_data
  from public.reportes_ventas rv
  where rv.organization_id = org
    and rv.nro_fila = p_row_number
    and rv.mes_reporte = trim(p_report_name)
  for update;
  if not found then
    raise exception 'enterprise report row not found';
  end if;

  -- This is the same canonical sale source used by the financial snapshot.
  -- Locking it serializes edits/deletes/new payments for the same invoice.
  select f.venta, f.operational_status
    into invoice_total, invoice_status
  from public.facturas_maestras f
  where f.organization_id = org and f.ref_fact = row_data.ref_fact
  for update;
  if not found then
    raise exception 'enterprise invoice not found';
  end if;
  invoice_total := round(coalesce(invoice_total, 0)::numeric, 2);
  if invoice_status = 'cancelled' then
    raise exception 'cancelled invoice cannot change payments';
  end if;

  payments := coalesce(row_data.abonos, '[]'::jsonb);
  comments := coalesce(row_data.comentarios_abonos, '[]'::jsonb);
  dates := coalesce(row_data.fechas_abonos, '[]'::jsonb);
  receipts := coalesce(row_data.numeros_recibo, '{}'::bigint[]);
  previous_paid := round(coalesce((select sum(value::numeric)
    from jsonb_array_elements_text(payments) value), 0)::numeric, 2);
  count_payments := jsonb_array_length(payments);

  if p_is_new then
    if p_payment_index <> count_payments then
      raise exception 'payment changed';
    end if;
    payments := payments || jsonb_build_array(p_new_amount);
    comments := comments || jsonb_build_array(nullif(trim(coalesce(p_new_comment, '')), ''));
    dates := dates || jsonb_build_array(p_new_date);
    receipts := array_append(receipts, p_new_receipt);
  else
    if p_payment_index >= count_payments then
      raise exception 'payment changed';
    end if;
    actual_receipt := receipts[p_payment_index + 1];
    actual_comment := coalesce(comments->>p_payment_index, '');
    actual_date := nullif(dates->>p_payment_index, '')::date;
    if (payments->>p_payment_index)::numeric is distinct from p_expected_amount
       or actual_receipt is distinct from p_expected_receipt
       or actual_comment is distinct from trim(coalesce(p_expected_comment, ''))
       or actual_date is distinct from p_expected_date then
      raise exception 'payment already changed';
    end if;
    payments := jsonb_set(payments, array[p_payment_index::text], to_jsonb(p_new_amount));
    comments := jsonb_set(comments, array[p_payment_index::text],
      coalesce(to_jsonb(nullif(trim(coalesce(p_new_comment, '')), '')), 'null'::jsonb));
    dates := jsonb_set(dates, array[p_payment_index::text],
      coalesce(to_jsonb(p_new_date), 'null'::jsonb));
    receipts[p_payment_index + 1] := p_new_receipt;
  end if;

  new_paid := round(coalesce((select sum(value::numeric)
    from jsonb_array_elements_text(payments) value), 0)::numeric, 2);
  if new_paid > invoice_total + .005 then
    raise exception 'payment total exceeds invoice';
  end if;

  update public.reportes_ventas
  set abonos = payments,
      comentarios_abonos = comments,
      fechas_abonos = dates,
      numeros_recibo = receipts
  where organization_id = org
    and nro_fila = p_row_number
    and mes_reporte = trim(p_report_name);

  insert into public.report_payment_audit(
    organization_id, report_name, row_number, factura_id, payment_index,
    operation, previous_value, new_value, previous_date, new_date,
    previous_receipt, new_receipt, previous_comment, new_comment, details
  ) values (
    org, trim(p_report_name), p_row_number, row_data.ref_fact, p_payment_index,
    'upsert', case when p_is_new then null else p_expected_amount end, p_new_amount,
    case when p_is_new then null else p_expected_date end, p_new_date,
    case when p_is_new then null else p_expected_receipt end, p_new_receipt,
    case when p_is_new then null else nullif(trim(coalesce(p_expected_comment, '')), '') end,
    nullif(trim(coalesce(p_new_comment, '')), ''),
    jsonb_build_object(
      'request_id', p_request_id,
      'is_new', p_is_new,
      'previous_paid', previous_paid,
      'new_paid', new_paid,
      'previous_balance', round(invoice_total - previous_paid, 2),
      'new_balance', round(invoice_total - new_paid, 2),
      'invoice_total_source', 'facturas_maestras.venta',
      'cancellation_confirmed_at_unchanged', true
    )
  );

  insert into public.enterprise_requests(organization_id, request_id, action, result)
  values (org, p_request_id, 'upsert_report_payment',
    jsonb_build_object('row_number', p_row_number, 'payment_index', p_payment_index,
      'paid', new_paid, 'balance', round(invoice_total - new_paid, 2)));
end;
$$;

revoke all on function public.enterprise_upsert_report_payment(
  uuid, integer, text, integer, boolean, numeric, bigint, text, date,
  numeric, bigint, text, date
) from public, anon;
grant execute on function public.enterprise_upsert_report_payment(
  uuid, integer, text, integer, boolean, numeric, bigint, text, date,
  numeric, bigint, text, date
) to authenticated;

-- Keep deletion on the same lock order and canonical invoice boundary.  No
-- reportes_ventas.venta reference is valid or needed here.
create or replace function public.enterprise_delete_report_payment(
  p_request_id uuid, p_row_number integer, p_report_name text, p_payment_index integer,
  p_expected_amount numeric, p_expected_receipt bigint default null,
  p_expected_comment text default '', p_expected_date date default null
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
  actual_date date;
  actual_receipt bigint;
  actual_comment text;
  payments jsonb := '[]'::jsonb;
  comments jsonb := '[]'::jsonb;
  dates jsonb := '[]'::jsonb;
  receipts bigint[] := '{}'::bigint[];
  i integer;
begin
  if p_request_id is null or p_payment_index is null or p_payment_index < 0
     or p_expected_amount is null or p_expected_amount <= 0 then
    raise exception 'invalid payment';
  end if;
  if exists (
    select 1 from public.enterprise_requests
    where organization_id = org and request_id = p_request_id
  ) then
    return;
  end if;

  select * into row_data
  from public.reportes_ventas rv
  where rv.organization_id = org
    and rv.nro_fila = p_row_number
    and rv.mes_reporte = trim(p_report_name)
  for update;
  if not found then
    raise exception 'enterprise report row not found';
  end if;
  select f.operational_status into invoice_status
  from public.facturas_maestras f
  where f.organization_id = org and f.ref_fact = row_data.ref_fact
  for update;
  if not found then
    raise exception 'enterprise invoice not found';
  end if;
  if invoice_status = 'cancelled' then
    raise exception 'cancelled invoice cannot change payments';
  end if;

  count_payments := jsonb_array_length(coalesce(row_data.abonos, '[]'::jsonb));
  if p_payment_index >= count_payments then
    raise exception 'payment already deleted or changed';
  end if;
  actual_receipt := row_data.numeros_recibo[p_payment_index + 1];
  actual_comment := coalesce(row_data.comentarios_abonos->>p_payment_index, '');
  actual_date := nullif(row_data.fechas_abonos->>p_payment_index, '')::date;
  if (row_data.abonos->>p_payment_index)::numeric is distinct from p_expected_amount
     or actual_receipt is distinct from p_expected_receipt
     or actual_comment is distinct from trim(coalesce(p_expected_comment, ''))
     or actual_date is distinct from p_expected_date then
    raise exception 'payment already changed';
  end if;

  if count_payments > 0 then
    for i in 0..count_payments - 1 loop
      if i <> p_payment_index then
        payments := payments || jsonb_build_array(row_data.abonos->i);
        comments := comments || jsonb_build_array(nullif(coalesce(row_data.comentarios_abonos->>i, ''), ''));
        dates := dates || jsonb_build_array(nullif(row_data.fechas_abonos->>i, ''));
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
    and nro_fila = p_row_number
    and mes_reporte = trim(p_report_name);

  insert into public.report_payment_audit(
    organization_id, report_name, row_number, factura_id, payment_index,
    operation, previous_value, previous_date, previous_receipt, previous_comment, details
  ) values (
    org, trim(p_report_name), p_row_number, row_data.ref_fact, p_payment_index,
    'delete', p_expected_amount, p_expected_date, p_expected_receipt,
    nullif(trim(coalesce(p_expected_comment, '')), ''),
    jsonb_build_object('request_id', p_request_id, 'metadata_aligned', true)
  );

  insert into public.enterprise_requests(organization_id, request_id, action, result)
  values (org, p_request_id, 'delete_report_payment',
    jsonb_build_object('row_number', p_row_number, 'payment_index', p_payment_index));
end;
$$;

revoke all on function public.enterprise_delete_report_payment(
  uuid, integer, text, integer, numeric, bigint, text, date
) from public, anon;
grant execute on function public.enterprise_delete_report_payment(
  uuid, integer, text, integer, numeric, bigint, text, date
) to authenticated;

notify pgrst, 'reload schema';
commit;

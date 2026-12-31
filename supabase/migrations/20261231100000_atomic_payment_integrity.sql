begin;

-- Atomic report payment contract. The existing canonical RPC remains available
-- for older clients; this wrapper adds cheque-date persistence in the same
-- PostgreSQL transaction and records a complete idempotency fingerprint.
create or replace function public.enterprise_record_report_payment(
  p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text,
  p_payment_index integer, p_is_new boolean, p_expected_amount numeric,
  p_expected_receipt bigint, p_expected_comment text, p_expected_date date,
  p_expected_method text, p_expected_check_number text,
  p_new_amount numeric, p_new_receipt bigint, p_new_comment text,
  p_new_date date, p_new_method text, p_new_check_number text,
  p_expected_bank text default null, p_new_bank text default null,
  p_check_date date default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  prior_result jsonb;
  request_fingerprint jsonb;
  dates jsonb;
  payment_count integer;
begin
  if p_request_id is null then raise exception 'invalid request id'; end if;
  if p_new_method <> 'cheque' and p_check_date is not null then
    raise exception 'invalid_check_date';
  end if;
  request_fingerprint := jsonb_build_object(
    'operation', 'enterprise_record_report_payment',
    'request', jsonb_build_object(
      'ref_fact', btrim(p_ref_fact), 'row_number', p_row_number,
      'report_name', btrim(p_report_name), 'payment_index', p_payment_index,
      'is_new', p_is_new, 'expected_amount', p_expected_amount,
      'expected_receipt', p_expected_receipt,
      'expected_comment', p_expected_comment, 'expected_date', p_expected_date,
      'expected_method', p_expected_method,
      'expected_check_number', p_expected_check_number,
      'expected_bank', p_expected_bank, 'new_amount', p_new_amount,
      'new_receipt', p_new_receipt, 'new_comment', p_new_comment,
      'new_date', p_new_date, 'new_method', p_new_method,
      'new_check_number', p_new_check_number, 'new_bank', p_new_bank,
      'check_date', p_check_date
    )
  );
  perform pg_advisory_xact_lock(
    hashtextextended(org::text || ':' || p_request_id::text, 0)
  );
  select result into prior_result
  from public.enterprise_requests
  where organization_id = org and request_id = p_request_id;
  if found then
    if prior_result->'atomic_request_fingerprint' is distinct from request_fingerprint then
      raise exception 'request_id_reused';
    end if;
    return;
  end if;

  -- This call and the update below are one transaction. A failure in either
  -- operation rolls back the amount and every payment metadata field.
  perform public.enterprise_upsert_report_payment(
    p_request_id, p_ref_fact, p_row_number, p_report_name, p_payment_index,
    p_is_new, p_expected_amount, p_expected_receipt, p_expected_comment,
    p_expected_date, p_expected_method, p_expected_check_number, p_new_amount,
    p_new_receipt, p_new_comment, p_new_date, p_new_method,
    p_new_check_number, p_expected_bank, p_new_bank
  );

  select jsonb_array_length(coalesce(abonos, '[]'::jsonb)),
         coalesce(fechas_cheque_abonos, '[]'::jsonb)
    into payment_count, dates
  from public.reportes_ventas
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name)
  for update;
  if not found or p_payment_index < 0 or p_payment_index >= payment_count then
    raise exception 'payment_conflict';
  end if;
  dates := (
    select coalesce(jsonb_agg(coalesce(dates -> (i - 1), 'null'::jsonb)
                              order by i), '[]'::jsonb)
    from generate_series(1, payment_count) positions(i)
  );
  dates := jsonb_set(
    dates, array[p_payment_index::text], coalesce(to_jsonb(p_check_date), 'null'::jsonb)
  );
  update public.reportes_ventas
  set fechas_cheque_abonos = dates
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);

  update public.enterprise_requests
  set result = coalesce(result, '{}'::jsonb)
    || jsonb_build_object('atomic_request_fingerprint', request_fingerprint)
  where organization_id = org and request_id = p_request_id;
end; $$;

revoke all on function public.enterprise_record_report_payment(
  uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,
  numeric,bigint,text,date,text,text,text,text,date) from public, anon;
grant execute on function public.enterprise_record_report_payment(
  uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,
  numeric,bigint,text,date,text,text,text,text,date) to authenticated;

-- Calendar payments use the already deployed canonical mutation for the
-- amount and bank metadata, then persist both dates before the transaction
-- returns. The wrapper has its own fingerprint so a reused request id with a
-- changed date is rejected.
create or replace function public.record_calendar_payment_atomic(
  p_request_id uuid, p_reminder_id uuid, p_amount numeric,
  p_comment text default '', p_receipt_number bigint default null,
  p_payment_method text default 'efectivo', p_check_number text default null,
  p_bank_id text default null, p_pay_in_full boolean default false,
  p_payment_date date default null, p_check_date date default null
) returns table(remaining_balance numeric)
language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  prior_result jsonb;
  request_fingerprint jsonb;
  invoice_ref text;
  target_row record;
  payment_index integer;
  current_balance numeric;
  dates jsonb;
  check_dates jsonb;
  payment_count integer;
begin
  if p_request_id is null then raise exception 'invalid request id'; end if;
  if p_payment_method <> 'cheque' and p_check_date is not null then
    raise exception 'invalid_check_date';
  end if;
  request_fingerprint := jsonb_build_object(
    'operation', 'record_calendar_payment_atomic',
    'reminder_id', p_reminder_id, 'amount', p_amount,
    'comment', trim(coalesce(p_comment, '')),
    'receipt_number', p_receipt_number, 'payment_method', p_payment_method,
    'check_number', nullif(btrim(coalesce(p_check_number, '')), ''),
    'bank_id', nullif(btrim(coalesce(p_bank_id, '')), ''),
    'pay_in_full', coalesce(p_pay_in_full, false),
    'payment_date', p_payment_date, 'check_date', p_check_date
  );
  perform pg_advisory_xact_lock(
    hashtextextended(org::text || ':' || p_request_id::text, 0)
  );
  select result into prior_result
  from public.enterprise_requests
  where organization_id = org and request_id = p_request_id;
  if found then
    if prior_result->'atomic_request_fingerprint' is distinct from request_fingerprint then
      raise exception 'request_id_reused';
    end if;
    return query select (prior_result->>'remaining_balance')::numeric;
    return;
  end if;

  select r.factura_id into invoice_ref
  from public.payment_reminders r
  where r.id = p_reminder_id and r.organization_id = org and r.active
  for update;
  if not found then raise exception 'pending invoice not found'; end if;
  select rv.nro_fila, rv.mes_reporte,
         jsonb_array_length(coalesce(rv.abonos, '[]'::jsonb)) as n
    into target_row
  from public.reportes_ventas rv
  join public.facturas_maestras f
    on f.organization_id = rv.organization_id and f.ref_fact = rv.ref_fact
  where rv.organization_id = org and rv.ref_fact = invoice_ref
    and f.operational_status <> 'cancelled'
  order by rv.mes_reporte, rv.nro_fila limit 1
  for update of rv;
  if not found then raise exception 'report row not found'; end if;
  payment_index := target_row.n;

  -- The legacy calendar RPC also updates abonos before this wrapper can write
  -- the cheque-date projection. Extend it first so the check constraint holds
  -- throughout the delegated transaction.
  update public.reportes_ventas
  set fechas_cheque_abonos = (
    select coalesce(jsonb_agg(coalesce(fechas_cheque_abonos -> (i - 1), 'null'::jsonb)
                              order by i), '[]'::jsonb)
    from generate_series(1, payment_index + 1) positions(i)
  )
  where organization_id = org and ref_fact = invoice_ref
    and nro_fila = target_row.nro_fila and mes_reporte = target_row.mes_reporte;

  select r.remaining_balance into current_balance
  from public.record_calendar_payment(
    p_request_id, p_reminder_id, p_amount, p_comment, p_receipt_number,
    p_payment_method, p_check_number, p_bank_id, p_pay_in_full
  ) r;

  select jsonb_array_length(coalesce(abonos, '[]'::jsonb)),
         coalesce(fechas_abonos, '[]'::jsonb),
         coalesce(fechas_cheque_abonos, '[]'::jsonb)
    into payment_count, dates, check_dates
  from public.reportes_ventas
  where organization_id = org and ref_fact = invoice_ref
    and nro_fila = target_row.nro_fila and mes_reporte = target_row.mes_reporte
  for update;
  if payment_count <> payment_index + 1 then raise exception 'payment_conflict'; end if;
  dates := (
    select coalesce(jsonb_agg(coalesce(dates -> (i - 1), 'null'::jsonb)
                              order by i), '[]'::jsonb)
    from generate_series(1, payment_count) positions(i)
  );
  dates := jsonb_set(
    dates, array[payment_index::text],
    coalesce(to_jsonb(p_payment_date), to_jsonb(timezone('America/Guayaquil', now())::date))
  );
  check_dates := (
    select coalesce(jsonb_agg(coalesce(check_dates -> (i - 1), 'null'::jsonb)
                              order by i), '[]'::jsonb)
    from generate_series(1, payment_count) positions(i)
  );
  check_dates := jsonb_set(
    check_dates, array[payment_index::text], coalesce(to_jsonb(p_check_date), 'null'::jsonb)
  );
  update public.reportes_ventas
  set fechas_abonos = dates, fechas_cheque_abonos = check_dates
  where organization_id = org and ref_fact = invoice_ref
    and nro_fila = target_row.nro_fila and mes_reporte = target_row.mes_reporte;
  update public.enterprise_requests
  set result = coalesce(result, '{}'::jsonb)
    || jsonb_build_object(
      'remaining_balance', current_balance,
      'atomic_request_fingerprint', request_fingerprint
    )
  where organization_id = org and request_id = p_request_id;
  return query select current_balance;
end; $$;

-- Keep delete compatible with the canonical contract while preserving the
-- cheque-date ordinal projection when the delegated legacy function shrinks
-- all payment arrays.
create or replace function public.enterprise_delete_report_payment(
  p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text,
  p_payment_index integer, p_expected_amount numeric,
  p_expected_receipt bigint default null, p_expected_comment text default '',
  p_expected_date date default null, p_expected_method text default null,
  p_expected_check_number text default null, p_expected_bank text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  before_banks text[];
  before_dates jsonb;
  after_banks text[];
  after_dates jsonb;
  n integer;
  prior_result jsonb;
  request_fingerprint jsonb;
begin
  if p_request_id is null then raise exception 'invalid request id'; end if;
  request_fingerprint := jsonb_build_object(
    'operation', 'delete_report_payment', 'ref_fact', btrim(p_ref_fact),
    'row_number', p_row_number, 'report_name', btrim(p_report_name),
    'payment_index', p_payment_index, 'expected_amount', p_expected_amount,
    'expected_receipt', p_expected_receipt, 'expected_comment', p_expected_comment,
    'expected_date', p_expected_date, 'expected_method', p_expected_method,
    'expected_check_number', p_expected_check_number, 'expected_bank', p_expected_bank
  );
  perform pg_advisory_xact_lock(hashtextextended(org::text || ':' || p_request_id::text, 0));
  select result into prior_result from public.enterprise_requests
  where organization_id = org and request_id = p_request_id;
  if found then
    if prior_result->'request_fingerprint' is distinct from request_fingerprint then
      raise exception 'request_id_reused';
    end if;
    return;
  end if;
  if exists (select 1 from public.enterprise_requests
             where organization_id = org and request_id = p_request_id) then
    raise exception 'request_id_reused';
  end if;
  select bancos_emisores_abonos, coalesce(fechas_cheque_abonos, '[]'::jsonb),
         jsonb_array_length(coalesce(abonos, '[]'::jsonb))
    into before_banks, before_dates, n
  from public.reportes_ventas
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name)
  for update;
  if not found or p_payment_index < 0 or p_payment_index >= n then
    raise exception 'payment_conflict';
  end if;
  if p_expected_bank is not null
     and before_banks[p_payment_index + 1] is distinct from p_expected_bank then
    raise exception 'payment_conflict';
  end if;
  before_dates := (
    select coalesce(jsonb_agg(coalesce(before_dates -> (i - 1), 'null'::jsonb)
                              order by i), '[]'::jsonb)
    from generate_series(1, n) positions(i)
  );
  before_banks := coalesce(before_banks, array_fill(null::text, array[n]));
  while cardinality(before_banks) < n loop
    before_banks := array_append(before_banks, null::text);
  end loop;
  update public.reportes_ventas set bancos_emisores_abonos = null,
    fechas_cheque_abonos = null
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);

  perform public.enterprise_delete_report_payment_legacy(
    p_request_id, p_ref_fact, p_row_number, p_report_name, p_payment_index,
    p_expected_amount, p_expected_receipt, p_expected_comment, p_expected_date,
    p_expected_method, p_expected_check_number
  );
  update public.enterprise_requests
  set result = coalesce(result, '{}'::jsonb)
    || jsonb_build_object('request_fingerprint', request_fingerprint)
  where organization_id = org and request_id = p_request_id;
  select coalesce(array_agg(value order by ordinality)
                  filter (where ordinality <> p_payment_index + 1), '{}'::text[])
    into after_banks
  from unnest(before_banks) with ordinality as bank_values(value, ordinality);
  after_dates := (
    select coalesce(jsonb_agg(coalesce(before_dates -> (i - 1), 'null'::jsonb)
                              order by i), '[]'::jsonb)
    from generate_series(1, n) positions(i)
    where i <> p_payment_index + 1
  );
  update public.reportes_ventas set bancos_emisores_abonos = after_banks,
    fechas_cheque_abonos = after_dates
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);
end; $$;

revoke all on function public.record_calendar_payment_atomic(
  uuid,uuid,numeric,text,bigint,text,text,text,boolean,date,date)
  from public, anon;
grant execute on function public.record_calendar_payment_atomic(
  uuid,uuid,numeric,text,bigint,text,text,text,boolean,date,date)
  to authenticated;

notify pgrst, 'reload schema';
commit;

begin;

-- Pending RPC changes. The production owner confirmed only the constraint
-- correction; validate this file in an isolated PostgreSQL database first.
create or replace function public.enterprise_upsert_report_payment(
  p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text,
  p_payment_index integer, p_is_new boolean, p_expected_amount numeric,
  p_expected_receipt bigint, p_expected_comment text, p_expected_date date,
  p_expected_method text, p_expected_check_number text,
  p_new_amount numeric, p_new_receipt bigint, p_new_comment text,
  p_new_date date, p_new_method text, p_new_check_number text
) returns void language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  row_data public.reportes_ventas%rowtype;
  invoice_total numeric;
  invoice_status text;
  payment_count integer;
  actual_method text;
  actual_check_number text;
  payments jsonb;
  comments jsonb;
  dates jsonb;
  receipts bigint[];
  methods text[];
  check_numbers text[];
  previous_paid numeric := 0;
  new_paid numeric := 0;
begin
  if p_request_id is null
     or nullif(btrim(coalesce(p_ref_fact, '')), '') is null
     or p_row_number is null or p_row_number < 1
     or nullif(btrim(coalesce(p_report_name, '')), '') is null
     or p_payment_index is null or p_payment_index < 0
     or p_new_amount is null or p_new_amount <= 0
     or p_new_method is null
     or p_new_method not in ('transferencia', 'efectivo', 'cheque')
     or (p_new_method = 'cheque' and nullif(btrim(coalesce(p_new_check_number, '')), '') is null)
     or (p_new_method <> 'cheque' and p_new_check_number is not null) then
    raise exception using message = 'invalid_payment', hint = 'verify_payload';
  end if;

  if exists (select 1 from public.enterprise_requests
             where organization_id = org and request_id = p_request_id) then
    return;
  end if;

  select * into row_data
  from public.reportes_ventas rv
  where rv.organization_id = org and rv.ref_fact = btrim(p_ref_fact)
    and rv.nro_fila = p_row_number and rv.mes_reporte = btrim(p_report_name)
  for update;
  if not found then raise exception using message = 'report_row_not_found', hint = 'reload_report'; end if;

  select f.venta, f.operational_status into invoice_total, invoice_status
  from public.facturas_maestras f
  where f.organization_id = org and f.ref_fact = row_data.ref_fact
  for update;
  if not found then raise exception using message = 'invoice_not_found', hint = 'reload_report'; end if;
  if invoice_status = 'cancelled' then
    raise exception using message = 'invoice_cancelled', hint = 'cancelled_invoice_locked';
  end if;

  payments := coalesce(row_data.abonos, '[]'::jsonb);
  payment_count := jsonb_array_length(payments);
  if jsonb_array_length(coalesce(row_data.comentarios_abonos, '[]'::jsonb)) > payment_count
     or jsonb_array_length(coalesce(row_data.fechas_abonos, '[]'::jsonb)) > payment_count
     or cardinality(coalesce(row_data.numeros_recibo, '{}'::bigint[])) > payment_count
     or cardinality(coalesce(row_data.metodos_pago_abonos, '{}'::text[])) > payment_count
     or cardinality(coalesce(row_data.numeros_cheque_abonos, '{}'::text[])) > payment_count then
    raise exception using message = 'payment_metadata_alignment', hint = 'repair_metadata_before_retry';
  end if;
  comments := coalesce((select jsonb_agg(coalesce(row_data.comentarios_abonos->(i - 1), 'null'::jsonb) order by i)
                       from generate_series(1, payment_count) as positions(i)), '[]'::jsonb);
  dates := coalesce((select jsonb_agg(coalesce(row_data.fechas_abonos->(i - 1), 'null'::jsonb) order by i)
                    from generate_series(1, payment_count) as positions(i)), '[]'::jsonb);
  receipts := coalesce(array(select row_data.numeros_recibo[i] from generate_series(1, payment_count) as positions(i) order by i), '{}'::bigint[]);
  methods := coalesce(array(select row_data.metodos_pago_abonos[i] from generate_series(1, payment_count) as positions(i) order by i), array_fill(null::text, array[0]));
  check_numbers := coalesce(array(select row_data.numeros_cheque_abonos[i] from generate_series(1, payment_count) as positions(i) order by i), array_fill(null::text, array[0]));
  previous_paid := coalesce((select sum(value::numeric) from jsonb_array_elements_text(payments) value), 0);

  if p_is_new then
    if p_payment_index <> payment_count then raise exception using message = 'payment_conflict', hint = 'reload_and_confirm'; end if;
    payments := payments || jsonb_build_array(round(p_new_amount, 2));
    comments := comments || jsonb_build_array(nullif(btrim(coalesce(p_new_comment, '')), ''));
    dates := dates || jsonb_build_array(p_new_date);
    receipts := array_append(receipts, p_new_receipt);
    methods := array_append(methods, p_new_method);
    check_numbers := array_append(check_numbers, nullif(btrim(p_new_check_number), ''));
  else
    if p_payment_index >= payment_count then raise exception using message = 'payment_conflict', hint = 'reload_and_confirm'; end if;
    actual_method := methods[p_payment_index + 1];
    actual_check_number := check_numbers[p_payment_index + 1];
    if (payments->>p_payment_index)::numeric is distinct from round(p_expected_amount, 2)
       or receipts[p_payment_index + 1] is distinct from p_expected_receipt
       or btrim(coalesce(comments->>p_payment_index, '')) is distinct from btrim(coalesce(p_expected_comment, ''))
       or nullif(btrim(dates->>p_payment_index), '')::date is distinct from p_expected_date
       or actual_method is distinct from p_expected_method
       or actual_check_number is distinct from nullif(btrim(p_expected_check_number), '') then
      raise exception using message = 'payment_conflict', hint = 'reload_and_confirm';
    end if;
    payments := jsonb_set(payments, array[p_payment_index::text], to_jsonb(round(p_new_amount, 2)));
    comments := jsonb_set(comments, array[p_payment_index::text], coalesce(to_jsonb(nullif(btrim(coalesce(p_new_comment, '')), '')), 'null'::jsonb));
    dates := jsonb_set(dates, array[p_payment_index::text], coalesce(to_jsonb(p_new_date), 'null'::jsonb));
    receipts[p_payment_index + 1] := p_new_receipt;
    methods[p_payment_index + 1] := p_new_method;
    check_numbers[p_payment_index + 1] := nullif(btrim(p_new_check_number), '');
  end if;

  new_paid := coalesce((select sum(value::numeric) from jsonb_array_elements_text(payments) value), 0);
  if new_paid > invoice_total + .005 then
    raise exception using message = 'payment_overpayment', hint = 'payment_total_exceeds_invoice';
  end if;

  update public.reportes_ventas
  set abonos = payments, comentarios_abonos = comments, fechas_abonos = dates,
      numeros_recibo = receipts, metodos_pago_abonos = methods,
      numeros_cheque_abonos = check_numbers
  where organization_id = org and ref_fact = row_data.ref_fact
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);

  insert into public.report_payment_audit(
    organization_id, report_name, row_number, factura_id, payment_index, operation,
    previous_value, new_value, previous_date, new_date, previous_receipt,
    new_receipt, previous_comment, new_comment, previous_method, new_method,
    previous_check_number, new_check_number, details)
  values (org, btrim(p_report_name), p_row_number, row_data.ref_fact, p_payment_index,
    'upsert', case when p_is_new then null else p_expected_amount end, p_new_amount,
    case when p_is_new then null else p_expected_date end, p_new_date,
    case when p_is_new then null else p_expected_receipt end, p_new_receipt,
    case when p_is_new then null else nullif(btrim(coalesce(p_expected_comment, '')), '') end,
    nullif(btrim(coalesce(p_new_comment, '')), ''),
    case when p_is_new then null else p_expected_method end, p_new_method,
    case when p_is_new then null else nullif(btrim(p_expected_check_number), '') end,
    nullif(btrim(p_new_check_number), ''),
    jsonb_build_object('request_id', p_request_id, 'is_new', p_is_new,
                       'previous_paid', previous_paid, 'new_paid', new_paid));

  insert into public.enterprise_requests(organization_id, request_id, action, result)
  values (org, p_request_id, 'upsert_report_payment',
          jsonb_build_object('ref_fact', row_data.ref_fact, 'payment_index', p_payment_index));
end;
$$;

revoke all on function public.enterprise_upsert_report_payment(
  uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,
  numeric,bigint,text,date,text,text) from public, anon;
grant execute on function public.enterprise_upsert_report_payment(
  uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,
  numeric,bigint,text,date,text,text) to authenticated;

-- Calendar insertion uses the same ordinal normalization before appending.
create or replace function public.record_calendar_payment(
  p_request_id uuid, p_reminder_id uuid, p_amount numeric,
  p_comment text default '', p_receipt_number bigint default null,
  p_payment_method text default 'efectivo', p_check_number text default null,
  p_pay_in_full boolean default false
) returns table(remaining_balance numeric)
language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id(); invoice_ref text; invoice_total numeric;
  already_paid numeric; current_balance numeric; invoice_status text;
  target_row record; target_data public.reportes_ventas%rowtype;
  stored jsonb; n integer; normalized_comments jsonb; normalized_methods text[];
  normalized_checks text[]; normalized_receipts bigint[]; normalized_dates jsonb;
begin
  if not coalesce(p_pay_in_full, false) and (p_amount is null or p_amount <= 0) then raise exception 'payment must be greater than zero'; end if;
  if p_receipt_number is not null and p_receipt_number <= 0 then raise exception 'invalid receipt number'; end if;
  if p_payment_method is null or p_payment_method not in ('transferencia','efectivo','cheque') then raise exception 'invalid payment method'; end if;
  if p_payment_method = 'cheque' and nullif(btrim(coalesce(p_check_number,'')), '') is null then raise exception 'invalid check number'; end if;
  if p_payment_method <> 'cheque' and p_check_number is not null then raise exception 'invalid check number'; end if;
  if char_length(trim(coalesce(p_comment, ''))) > 500 then raise exception 'comment too long'; end if;
  select er.result into stored from public.enterprise_requests er where er.organization_id=org and er.request_id=p_request_id and er.action='record_calendar_payment';
  if found then return query select (stored->>'remaining_balance')::numeric; return; end if;
  select r.factura_id, f.venta into invoice_ref, invoice_total from public.payment_reminders r join public.facturas_maestras f on f.organization_id=r.organization_id and f.ref_fact=r.factura_id where r.id=p_reminder_id and r.organization_id=org and r.active for update of r,f;
  if not found then raise exception 'pending invoice not found'; end if;
  select f.operational_status into invoice_status
  from public.facturas_maestras f
  where f.organization_id = org and f.ref_fact = invoice_ref
  for update;
  if invoice_status = 'cancelled' then raise exception 'invoice_cancelled'; end if;
  perform 1 from public.reportes_ventas rv where rv.organization_id=org and rv.ref_fact=invoice_ref for update;
  select coalesce(sum((select coalesce(sum(value::numeric),0) from jsonb_array_elements_text(coalesce(rv.abonos,'[]'::jsonb)))),0) into already_paid from public.reportes_ventas rv where rv.organization_id=org and rv.ref_fact=invoice_ref;
  current_balance:=greatest(invoice_total-already_paid,0); if current_balance<=.005 then raise exception 'invoice is already paid'; end if;
  if coalesce(p_pay_in_full,false) then p_amount:=current_balance; end if; if p_amount>current_balance+.005 then raise exception 'payment exceeds current balance'; end if;
  select rv.nro_fila,rv.mes_reporte into target_row from public.reportes_ventas rv where rv.organization_id=org and rv.ref_fact=invoice_ref order by rv.mes_reporte,rv.nro_fila limit 1;
  if not found then raise exception 'report row not found'; end if;
  select * into target_data from public.reportes_ventas rv where rv.organization_id=org and rv.nro_fila=target_row.nro_fila and rv.mes_reporte=target_row.mes_reporte for update;
  n:=jsonb_array_length(coalesce(target_data.abonos,'[]'::jsonb));
  if jsonb_array_length(coalesce(target_data.comentarios_abonos, '[]'::jsonb)) > n
     or jsonb_array_length(coalesce(target_data.fechas_abonos, '[]'::jsonb)) > n
     or cardinality(coalesce(target_data.numeros_recibo, '{}'::bigint[])) > n
     or cardinality(coalesce(target_data.metodos_pago_abonos, '{}'::text[])) > n
     or cardinality(coalesce(target_data.numeros_cheque_abonos, '{}'::text[])) > n then
    raise exception 'payment_metadata_alignment';
  end if;
  normalized_comments:=coalesce((select jsonb_agg(coalesce(target_data.comentarios_abonos->(i-1),'null'::jsonb) order by i) from generate_series(1,n) positions(i)),'[]'::jsonb);
  normalized_dates:=coalesce((select jsonb_agg(coalesce(target_data.fechas_abonos->(i-1),'null'::jsonb) order by i) from generate_series(1,n) positions(i)),'[]'::jsonb);
  normalized_receipts:=coalesce(array(select target_data.numeros_recibo[i] from generate_series(1,n) positions(i) order by i),'{}'::bigint[]);
  normalized_methods:=coalesce(array(select target_data.metodos_pago_abonos[i] from generate_series(1,n) positions(i) order by i),array_fill(null::text,array[0]));
  normalized_checks:=coalesce(array(select target_data.numeros_cheque_abonos[i] from generate_series(1,n) positions(i) order by i),array_fill(null::text,array[0]));
  update public.reportes_ventas rv set
    abonos=coalesce(target_data.abonos,'[]'::jsonb)||to_jsonb(p_amount),
    numeros_recibo=normalized_receipts||p_receipt_number,
    comentarios_abonos=normalized_comments||jsonb_build_array(nullif(btrim(coalesce(p_comment,'')),'')),
    fechas_abonos=normalized_dates||jsonb_build_array(to_char(timezone('America/Guayaquil', statement_timestamp())::date, 'YYYY-MM-DD')),
    metodos_pago_abonos=normalized_methods||p_payment_method,
    numeros_cheque_abonos=normalized_checks||nullif(btrim(p_check_number),'')
  where rv.organization_id=org and rv.nro_fila=target_row.nro_fila and rv.mes_reporte=target_row.mes_reporte;
  current_balance:=greatest(current_balance-p_amount,0); stored:=jsonb_build_object('remaining_balance',current_balance);
  insert into public.enterprise_requests(organization_id,request_id,action,result) values(org,p_request_id,'record_calendar_payment',stored);
  return query select current_balance;
end; $$;

revoke all on function public.record_calendar_payment(uuid,uuid,numeric,text,bigint,text,text,boolean) from public,anon;
grant execute on function public.record_calendar_payment(uuid,uuid,numeric,text,bigint,text,text,boolean) to authenticated;

notify pgrst, 'reload schema';
commit;

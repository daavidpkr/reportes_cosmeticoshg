begin;

alter table public.reportes_ventas
  add column if not exists numeros_cheque_abonos text[];

alter table public.reportes_ventas
  drop constraint if exists reportes_ventas_check_numbers_check;
alter table public.reportes_ventas
  add constraint reportes_ventas_check_numbers_check check (
    numeros_cheque_abonos is null or (
      cardinality(numeros_cheque_abonos) = jsonb_array_length(coalesce(abonos, '[]'::jsonb))
      and array_position(numeros_cheque_abonos, '') is null
    )
  );

alter table public.report_payment_audit
  add column if not exists previous_check_number text,
  add column if not exists new_check_number text;

alter table public.report_payment_audit
  drop constraint if exists report_payment_audit_check_numbers_check;
alter table public.report_payment_audit
  add constraint report_payment_audit_check_numbers_check check (
    (previous_check_number is null or nullif(btrim(previous_check_number), '') is not null)
    and (new_check_number is null or nullif(btrim(new_check_number), '') is not null)
  );

drop function if exists public.enterprise_upsert_report_payment(
  uuid, text, integer, text, integer, boolean, numeric, bigint, text, date,
  text, numeric, bigint, text, date, text
);

create function public.enterprise_upsert_report_payment(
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
  if p_request_id is null or nullif(btrim(coalesce(p_ref_fact, '')), '') is null
     or p_row_number is null or p_row_number < 1
     or nullif(btrim(coalesce(p_report_name, '')), '') is null
     or p_payment_index is null or p_payment_index < 0
     or p_new_amount is null or p_new_amount <= 0
     or p_new_method not in ('transferencia', 'efectivo', 'cheque')
     or (p_new_method = 'cheque' and nullif(btrim(coalesce(p_new_check_number, '')), '') is null)
     or (p_new_method <> 'cheque' and p_new_check_number is not null) then
    raise exception using message = 'invalid_payment', hint = 'verify_payload';
  end if;
  if exists (select 1 from public.enterprise_requests
             where organization_id = org and request_id = p_request_id) then return; end if;

  select * into row_data from public.reportes_ventas rv
   where rv.organization_id = org and rv.ref_fact = btrim(p_ref_fact)
     and rv.nro_fila = p_row_number and rv.mes_reporte = btrim(p_report_name) for update;
  if not found then raise exception using message = 'report_row_not_found', hint = 'reload_report'; end if;
  select f.venta, f.operational_status into invoice_total, invoice_status
    from public.facturas_maestras f where f.organization_id = org and f.ref_fact = row_data.ref_fact for update;
  if not found then raise exception using message = 'invoice_not_found', hint = 'reload_report'; end if;
  if invoice_status = 'cancelled' then raise exception using message = 'invoice_cancelled', hint = 'cancelled_invoice_locked'; end if;

  payments := coalesce(row_data.abonos, '[]'::jsonb);
  comments := coalesce(row_data.comentarios_abonos, '[]'::jsonb);
  dates := coalesce(row_data.fechas_abonos, '[]'::jsonb);
  receipts := coalesce(row_data.numeros_recibo, '{}'::bigint[]);
  methods := coalesce(row_data.metodos_pago_abonos, array_fill(null::text, array[jsonb_array_length(payments)]));
  check_numbers := coalesce(row_data.numeros_cheque_abonos, array_fill(null::text, array[jsonb_array_length(payments)]));
  payment_count := jsonb_array_length(payments);
  if cardinality(methods) < payment_count then methods := methods || array_fill(null::text, array[payment_count-cardinality(methods)]); end if;
  if cardinality(check_numbers) < payment_count then check_numbers := check_numbers || array_fill(null::text, array[payment_count-cardinality(check_numbers)]); end if;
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
    if cardinality(receipts) < payment_count then receipts := receipts || array_fill(null::bigint, array[payment_count-cardinality(receipts)]); end if;
    receipts[p_payment_index + 1] := p_new_receipt;
    methods[p_payment_index + 1] := p_new_method;
    check_numbers[p_payment_index + 1] := nullif(btrim(p_new_check_number), '');
  end if;
  new_paid := coalesce((select sum(value::numeric) from jsonb_array_elements_text(payments) value), 0);
  if new_paid > invoice_total + .005 then raise exception using message = 'payment_overpayment', hint = 'payment_total_exceeds_invoice'; end if;

  update public.reportes_ventas set abonos=payments, comentarios_abonos=comments,
    fechas_abonos=dates, numeros_recibo=receipts, metodos_pago_abonos=methods,
    numeros_cheque_abonos=check_numbers
   where organization_id=org and ref_fact=row_data.ref_fact and nro_fila=p_row_number and mes_reporte=btrim(p_report_name);
  insert into public.report_payment_audit(organization_id,report_name,row_number,factura_id,payment_index,operation,
    previous_value,new_value,previous_date,new_date,previous_receipt,new_receipt,previous_comment,new_comment,
    previous_method,new_method,previous_check_number,new_check_number,details)
   values(org,btrim(p_report_name),p_row_number,row_data.ref_fact,p_payment_index,'upsert',
    case when p_is_new then null else p_expected_amount end,p_new_amount,
    case when p_is_new then null else p_expected_date end,p_new_date,
    case when p_is_new then null else p_expected_receipt end,p_new_receipt,
    case when p_is_new then null else nullif(btrim(coalesce(p_expected_comment,'')),'') end,
    nullif(btrim(coalesce(p_new_comment,'')),''),case when p_is_new then null else p_expected_method end,p_new_method,
    case when p_is_new then null else nullif(btrim(p_expected_check_number),'') end,
    nullif(btrim(p_new_check_number),''),jsonb_build_object('request_id',p_request_id,'is_new',p_is_new,'previous_paid',previous_paid,'new_paid',new_paid));
  insert into public.enterprise_requests(organization_id,request_id,action,result)
   values(org,p_request_id,'upsert_report_payment',jsonb_build_object('ref_fact',row_data.ref_fact,'payment_index',p_payment_index));
end; $$;

revoke all on function public.enterprise_upsert_report_payment(uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,numeric,bigint,text,date,text,text) from public, anon;
grant execute on function public.enterprise_upsert_report_payment(uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,numeric,bigint,text,date,text,text) to authenticated;

drop function if exists public.enterprise_delete_report_payment(uuid,text,integer,text,integer,numeric,bigint,text,date,text);
create function public.enterprise_delete_report_payment(
  p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text,
  p_payment_index integer, p_expected_amount numeric, p_expected_receipt bigint default null,
  p_expected_comment text default '', p_expected_date date default null,
  p_expected_method text default null, p_expected_check_number text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare org uuid := public.require_current_organization_id(); row_data public.reportes_ventas%rowtype;
  n integer; actual_method text; actual_check_number text;
  payments jsonb:='[]'; comments jsonb:='[]'; dates jsonb:='[]'; receipts bigint[]:='{}'; methods text[]:='{}'; check_numbers text[]:='{}';
begin
  if p_request_id is null or nullif(btrim(coalesce(p_ref_fact,'')),'') is null or p_row_number<1 or p_payment_index<0 or p_expected_amount<=0 then raise exception 'invalid_payment'; end if;
  if exists(select 1 from public.enterprise_requests where organization_id=org and request_id=p_request_id) then return; end if;
  select * into row_data from public.reportes_ventas where organization_id=org and ref_fact=btrim(p_ref_fact) and nro_fila=p_row_number and mes_reporte=btrim(p_report_name) for update;
  if not found then raise exception 'report_row_not_found'; end if;
  if exists(select 1 from public.facturas_maestras where organization_id=org and ref_fact=row_data.ref_fact and operational_status='cancelled') then raise exception 'invoice_cancelled'; end if;
  n:=jsonb_array_length(coalesce(row_data.abonos,'[]')); if p_payment_index>=n then raise exception 'payment_conflict'; end if;
  methods:=coalesce(row_data.metodos_pago_abonos,array_fill(null::text,array[n])); check_numbers:=coalesce(row_data.numeros_cheque_abonos,array_fill(null::text,array[n]));
  if cardinality(methods)<n then methods:=methods||array_fill(null::text,array[n-cardinality(methods)]); end if;
  if cardinality(check_numbers)<n then check_numbers:=check_numbers||array_fill(null::text,array[n-cardinality(check_numbers)]); end if;
  actual_method:=methods[p_payment_index+1]; actual_check_number:=check_numbers[p_payment_index+1];
  if (row_data.abonos->>p_payment_index)::numeric is distinct from p_expected_amount or row_data.numeros_recibo[p_payment_index+1] is distinct from p_expected_receipt or btrim(coalesce(row_data.comentarios_abonos->>p_payment_index,'')) is distinct from btrim(coalesce(p_expected_comment,'')) or nullif(btrim(row_data.fechas_abonos->>p_payment_index),'')::date is distinct from p_expected_date or actual_method is distinct from p_expected_method or actual_check_number is distinct from nullif(btrim(p_expected_check_number),'') then raise exception 'payment_conflict'; end if;
  for i in 0..n-1 loop if i<>p_payment_index then payments:=payments||jsonb_build_array(row_data.abonos->i); comments:=comments||jsonb_build_array(nullif(btrim(coalesce(row_data.comentarios_abonos->>i,'')),'')); dates:=dates||jsonb_build_array(nullif(btrim(row_data.fechas_abonos->>i),'')); receipts:=array_append(receipts,row_data.numeros_recibo[i+1]); methods:=array_append(methods,methods[i+1]); check_numbers:=array_append(check_numbers,check_numbers[i+1]); end if; end loop;
  update public.reportes_ventas set abonos=payments,comentarios_abonos=comments,fechas_abonos=dates,numeros_recibo=receipts,metodos_pago_abonos=methods,numeros_cheque_abonos=check_numbers where organization_id=org and ref_fact=row_data.ref_fact and nro_fila=p_row_number and mes_reporte=btrim(p_report_name);
  insert into public.report_payment_audit(organization_id,report_name,row_number,factura_id,payment_index,operation,previous_value,previous_date,previous_receipt,previous_comment,previous_method,previous_check_number,details) values(org,btrim(p_report_name),p_row_number,row_data.ref_fact,p_payment_index,'delete',p_expected_amount,p_expected_date,p_expected_receipt,nullif(btrim(coalesce(p_expected_comment,'')),''),p_expected_method,nullif(btrim(p_expected_check_number),''),jsonb_build_object('request_id',p_request_id));
  insert into public.enterprise_requests(organization_id,request_id,action,result) values(org,p_request_id,'delete_report_payment',jsonb_build_object('ref_fact',row_data.ref_fact,'payment_index',p_payment_index));
end; $$;
revoke all on function public.enterprise_delete_report_payment(uuid,text,integer,text,integer,numeric,bigint,text,date,text,text) from public,anon;
grant execute on function public.enterprise_delete_report_payment(uuid,text,integer,text,integer,numeric,bigint,text,date,text,text) to authenticated;

drop function if exists public.enterprise_save_report_row(uuid,integer,text,text,text,text,date,numeric,text,numeric,jsonb,jsonb,jsonb,text,jsonb);
create function public.enterprise_save_report_row(
  p_request_id uuid, p_row_number integer, p_report_name text, p_ref_fact text,
  p_cliente text, p_commercial_name text, p_invoice_date date, p_sale numeric,
  p_seller text, p_nail_polish numeric, p_payments jsonb, p_payment_receipts jsonb,
  p_payment_comments jsonb, p_invoice_number text, p_payment_methods jsonb,
  p_check_numbers jsonb
) returns void language plpgsql security definer set search_path = '' as $$
declare org uuid := public.require_current_organization_id(); methods text[]; checks text[];
begin
  if p_payment_methods is not null and exists (select 1 from jsonb_array_elements(p_payment_methods) item where item is not null and item <> 'null'::jsonb and item #>> '{}' not in ('transferencia','efectivo','cheque')) then raise exception 'invalid_payment_method'; end if;
  if p_check_numbers is not null and exists (select 1 from jsonb_array_elements(p_check_numbers) item where item is not null and item <> 'null'::jsonb and nullif(btrim(item #>> '{}'),'') is null) then raise exception 'invalid_check_number'; end if;
  perform public.enterprise_save_report_row(p_request_id,p_row_number,p_report_name,p_ref_fact,p_cliente,p_commercial_name,p_invoice_date,p_sale,p_seller,p_nail_polish,p_payments,p_payment_receipts,p_payment_comments,p_invoice_number);
  if p_payment_methods is not null then select array_agg(nullif(item #>> '{}','null') order by ordinality)::text[] into methods from jsonb_array_elements(p_payment_methods) with ordinality as x(item,ordinality); end if;
  if p_check_numbers is not null then select array_agg(nullif(item #>> '{}','null') order by ordinality)::text[] into checks from jsonb_array_elements(p_check_numbers) with ordinality as x(item,ordinality); end if;
  update public.reportes_ventas set metodos_pago_abonos=methods,numeros_cheque_abonos=checks where organization_id=org and ref_fact=btrim(p_ref_fact) and nro_fila=p_row_number and mes_reporte=btrim(p_report_name);
end; $$;
revoke all on function public.enterprise_save_report_row(uuid,integer,text,text,text,text,date,numeric,text,numeric,jsonb,jsonb,jsonb,text,jsonb,jsonb) from public,anon;
grant execute on function public.enterprise_save_report_row(uuid,integer,text,text,text,text,date,numeric,text,numeric,jsonb,jsonb,jsonb,text,jsonb,jsonb) to authenticated;

create or replace function public.get_invoice_detail(p_ref_fact text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare org uuid := public.require_current_organization_id(); result jsonb;
begin
  if nullif(trim(p_ref_fact), '') is null then raise exception 'invalid invoice reference'; end if;
  select jsonb_build_object(
    'reference', invoice.ref_fact, 'invoice_number', coalesce(nullif(invoice.nro_fact, ''), invoice.ref_fact), 'invoice_date', invoice.fecha,
    'cliente', coalesce(invoice.cliente, ''), 'commercial_name', coalesce(invoice.nombre_comercial, ''), 'sale', invoice.venta,
    'report_month', coalesce(report.mes_reporte, ''), 'row_number', coalesce(report.nro_fila, 0), 'seller', coalesce(report.vendedor, ''),
    'operational_status', invoice.operational_status, 'original_xml_status', invoice.original_xml_status, 'cancellation_method', invoice.cancellation_method,
    'cancellation_confirmed_at', invoice.cancellation_confirmed_at, 'credit_note_number', invoice.credit_note_number, 'cancellation_comment', invoice.cancellation_comment,
    'nail_polish', coalesce(report.esmaltes, 0), 'abonos', coalesce(report.abonos, '[]'::jsonb), 'payment_receipts', coalesce(to_jsonb(report.numeros_recibo), '[]'::jsonb),
    'payment_comments', coalesce(report.comentarios_abonos, '[]'::jsonb), 'payment_dates', coalesce(report.fechas_abonos, '[]'::jsonb),
    'payment_methods', coalesce(to_jsonb(report.metodos_pago_abonos), 'null'::jsonb), 'check_numbers', coalesce(to_jsonb(report.numeros_cheque_abonos), 'null'::jsonb),
    'payment_term_days', customer.payment_term_days,
    'scheduled_date', case when invoice.operational_status = 'cancelled' then null else reminder.payment_date end,
    'next_collection_date', case when invoice.operational_status = 'cancelled' or invoice.venta - payment.total <= .005 then null else reminder.payment_date end,
    'schedule_source', case when invoice.operational_status = 'cancelled' then null else reminder.date_source end,
    'overdue', coalesce(invoice.operational_status <> 'cancelled' and invoice.venta - payment.total > .005 and reminder.payment_date < timezone('America/Guayaquil', now())::date, false)
  ) into result
  from public.facturas_maestras invoice
  left join lateral (select rv.* from public.reportes_ventas rv where rv.organization_id=org and rv.ref_fact=invoice.ref_fact order by rv.mes_reporte desc, rv.nro_fila desc, rv.id desc limit 1) report on true
  left join lateral (select bc.payment_term_days from public.invoice_payment_terms term join public.billing_customers bc on bc.organization_id=term.organization_id and bc.id=term.customer_id where term.organization_id=org and term.factura_id=invoice.ref_fact and term.active order by term.updated_at desc limit 1) customer on true
  left join lateral (select pr.payment_date, pr.date_source from public.payment_reminders pr where pr.organization_id=org and pr.factura_id=invoice.ref_fact and pr.active order by pr.updated_at desc, pr.id desc limit 1) reminder on true
  cross join lateral (select coalesce(sum(value::numeric),0) total from jsonb_array_elements_text(coalesce(report.abonos,'[]'::jsonb)) value) payment
  where invoice.organization_id=org and invoice.ref_fact=trim(p_ref_fact);
  return result;
end; $$;
revoke all on function public.get_invoice_detail(text) from public,anon;
grant execute on function public.get_invoice_detail(text) to authenticated;

drop function if exists public.record_calendar_payment(uuid,uuid,numeric,text,bigint,boolean);
create function public.record_calendar_payment(
  p_request_id uuid, p_reminder_id uuid, p_amount numeric,
  p_comment text default '', p_receipt_number bigint default null,
  p_payment_method text default 'efectivo', p_check_number text default null,
  p_pay_in_full boolean default false
) returns table(remaining_balance numeric)
language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id(); invoice_ref text; invoice_total numeric;
  already_paid numeric; current_balance numeric; target_row record; stored jsonb;
begin
  if not coalesce(p_pay_in_full, false) and (p_amount is null or p_amount <= 0) then raise exception 'payment must be greater than zero'; end if;
  if p_receipt_number is not null and p_receipt_number <= 0 then raise exception 'invalid receipt number'; end if;
  if p_payment_method not in ('transferencia','efectivo','cheque') then raise exception 'invalid payment method'; end if;
  if p_payment_method = 'cheque' and nullif(btrim(coalesce(p_check_number,'')), '') is null then raise exception 'invalid check number'; end if;
  if p_payment_method <> 'cheque' and p_check_number is not null then raise exception 'invalid check number'; end if;
  if char_length(trim(coalesce(p_comment, ''))) > 500 then raise exception 'comment too long'; end if;
  select er.result into stored from public.enterprise_requests er where er.organization_id=org and er.request_id=p_request_id and er.action='record_calendar_payment';
  if found then return query select (stored->>'remaining_balance')::numeric; return; end if;
  select r.factura_id, f.venta into invoice_ref, invoice_total from public.payment_reminders r join public.facturas_maestras f on f.organization_id=r.organization_id and f.ref_fact=r.factura_id where r.id=p_reminder_id and r.organization_id=org and r.active for update of r,f;
  if not found then raise exception 'pending invoice not found'; end if;
  perform 1 from public.reportes_ventas rv where rv.organization_id=org and rv.ref_fact=invoice_ref for update;
  select coalesce(sum((select coalesce(sum(value::numeric),0) from jsonb_array_elements_text(coalesce(rv.abonos,'[]'::jsonb)))),0) into already_paid from public.reportes_ventas rv where rv.organization_id=org and rv.ref_fact=invoice_ref and upper(trim(coalesce(rv.vendedor,''))) <> 'ANULADA';
  current_balance:=greatest(invoice_total-already_paid,0); if current_balance<=.005 then raise exception 'invoice is already paid'; end if;
  if coalesce(p_pay_in_full,false) then p_amount:=current_balance; end if; if p_amount>current_balance+.005 then raise exception 'payment exceeds current balance'; end if;
  select rv.nro_fila,rv.mes_reporte into target_row from public.reportes_ventas rv where rv.organization_id=org and rv.ref_fact=invoice_ref and upper(trim(coalesce(rv.vendedor,''))) <> 'ANULADA' order by rv.mes_reporte,rv.nro_fila limit 1;
  if not found then raise exception 'report row not found'; end if;
  update public.reportes_ventas rv set
    abonos=coalesce(rv.abonos,'[]'::jsonb)||to_jsonb(p_amount),
    numeros_recibo=array_append(coalesce(rv.numeros_recibo,'{}'::bigint[]),p_receipt_number),
    comentarios_abonos=coalesce(rv.comentarios_abonos,'[]'::jsonb)||to_jsonb(nullif(trim(coalesce(p_comment,'')),'')),
    metodos_pago_abonos=array_append(coalesce(rv.metodos_pago_abonos,'{}'::text[]),p_payment_method),
    numeros_cheque_abonos=array_append(coalesce(rv.numeros_cheque_abonos,'{}'::text[]),nullif(btrim(p_check_number),''))
  where rv.organization_id=org and rv.nro_fila=target_row.nro_fila and rv.mes_reporte=target_row.mes_reporte;
  current_balance:=greatest(current_balance-p_amount,0); stored:=jsonb_build_object('remaining_balance',current_balance);
  insert into public.enterprise_requests(organization_id,request_id,action,result) values(org,p_request_id,'record_calendar_payment',stored);
  return query select current_balance;
end; $$;
revoke all on function public.record_calendar_payment(uuid,uuid,numeric,text,bigint,text,text,boolean) from public,anon;
grant execute on function public.record_calendar_payment(uuid,uuid,numeric,text,bigint,text,text,boolean) to authenticated;

notify pgrst, 'reload schema';
commit;

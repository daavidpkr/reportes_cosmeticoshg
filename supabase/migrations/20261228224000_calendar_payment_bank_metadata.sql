begin;

-- Extends the existing calendar-payment RPC with the cheque issuer id.
-- The old eight-argument signature is removed so PostgREST cannot route
-- calendar writes to a contract that silently drops the bank metadata.
drop function if exists public.record_calendar_payment(uuid,uuid,numeric,text,bigint,text,text,text,boolean);

create function public.record_calendar_payment(
  p_request_id uuid, p_reminder_id uuid, p_amount numeric,
  p_comment text default '', p_receipt_number bigint default null,
  p_payment_method text default 'efectivo', p_check_number text default null,
  p_bank_id text default null, p_pay_in_full boolean default false
) returns table(remaining_balance numeric)
language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  invoice_ref text;
  invoice_total numeric;
  invoice_status text;
  already_paid numeric;
  current_balance numeric;
  target_row record;
  stored jsonb;
  prior_result jsonb;
  request_fingerprint jsonb;
begin
  if p_request_id is null then
    raise exception 'invalid request id';
  end if;
  if not coalesce(p_pay_in_full, false)
     and (p_amount is null or p_amount <= 0) then
    raise exception 'payment must be greater than zero';
  end if;
  if p_receipt_number is not null and p_receipt_number <= 0 then
    raise exception 'invalid receipt number';
  end if;
  if p_payment_method is null
     or p_payment_method not in ('transferencia','efectivo','cheque') then
    raise exception 'invalid payment method';
  end if;
  if p_payment_method = 'cheque'
     and nullif(btrim(coalesce(p_check_number,'')), '') is null then
    raise exception 'invalid check number';
  end if;
  if p_payment_method = 'cheque'
     and (nullif(btrim(coalesce(p_bank_id,'')), '') is null
       or nullif(btrim(coalesce(p_bank_id,'')), '') not in
         ('internacional','austro','pichincha','pacifico','produbanco')) then
    raise exception 'invalid cheque issuer';
  end if;
  if p_payment_method <> 'cheque'
     and (p_check_number is not null or p_bank_id is not null) then
    raise exception 'invalid cheque metadata';
  end if;
  if char_length(trim(coalesce(p_comment,''))) > 500 then
    raise exception 'comment too long';
  end if;
  request_fingerprint := jsonb_build_object(
    'operation', 'record_calendar_payment',
    'reminder_id', p_reminder_id,
    'amount', p_amount,
    'comment', trim(coalesce(p_comment, '')),
    'receipt_number', p_receipt_number,
    'payment_method', p_payment_method,
    'check_number', nullif(btrim(coalesce(p_check_number, '')), ''),
    'bank_id', nullif(btrim(coalesce(p_bank_id, '')), ''),
    'pay_in_full', coalesce(p_pay_in_full, false)
  );
  perform pg_advisory_xact_lock(
    hashtextextended(org::text || ':' || p_request_id::text, 0)
  );
  select er.result into prior_result
  from public.enterprise_requests er
  where er.organization_id=org and er.request_id=p_request_id
    and er.action='record_calendar_payment';
  if found then
    if prior_result->'request_fingerprint' is distinct from request_fingerprint then
      raise exception 'request_id_reused';
    end if;
    return query select (prior_result->>'remaining_balance')::numeric;
    return;
  end if;
  if exists (
    select 1 from public.enterprise_requests er
    where er.organization_id=org and er.request_id=p_request_id
      and er.action <> 'record_calendar_payment'
  ) then
    raise exception 'request_id_reused';
  end if;
  select r.factura_id, f.venta, f.operational_status
    into invoice_ref, invoice_total, invoice_status
  from public.payment_reminders r
  join public.facturas_maestras f
    on f.organization_id=r.organization_id and f.ref_fact=r.factura_id
  where r.id=p_reminder_id and r.organization_id=org and r.active
  for update of r,f;
  if not found then raise exception 'pending invoice not found'; end if;
  if invoice_status = 'cancelled' then
    raise exception 'invoice_cancelled';
  end if;
  perform 1 from public.reportes_ventas rv
  where rv.organization_id=org and rv.ref_fact=invoice_ref for update;
  select coalesce(sum((select coalesce(sum(value::numeric),0)
    from jsonb_array_elements_text(coalesce(rv.abonos,'[]'::jsonb)))),0)
    into already_paid
  from public.reportes_ventas rv
  join public.facturas_maestras row_invoice
    on row_invoice.organization_id=rv.organization_id
   and row_invoice.ref_fact=rv.ref_fact
  where rv.organization_id=org and rv.ref_fact=invoice_ref
    and row_invoice.operational_status <> 'cancelled';
  current_balance:=greatest(invoice_total-already_paid,0);
  if current_balance<=.005 then raise exception 'invoice is already paid'; end if;
  if coalesce(p_pay_in_full,false) then p_amount:=current_balance; end if;
  if p_amount>current_balance+.005 then
    raise exception 'payment exceeds current balance';
  end if;
  select rv.nro_fila,rv.mes_reporte into target_row
  from public.reportes_ventas rv
  join public.facturas_maestras row_invoice
    on row_invoice.organization_id=rv.organization_id
   and row_invoice.ref_fact=rv.ref_fact
  where rv.organization_id=org and rv.ref_fact=invoice_ref
    and row_invoice.operational_status <> 'cancelled'
  order by rv.mes_reporte,rv.nro_fila limit 1;
  if not found then raise exception 'report row not found'; end if;
  update public.reportes_ventas rv set
    abonos=coalesce(rv.abonos,'[]'::jsonb)||to_jsonb(p_amount),
    numeros_recibo=(select coalesce(array_agg(rv.numeros_recibo[position_index]
      order by position_index), '{}'::bigint[])||p_receipt_number
      from generate_series(1, jsonb_array_length(coalesce(rv.abonos,'[]'::jsonb)))
        as positions(position_index)),
    comentarios_abonos=(select coalesce(jsonb_agg(
      coalesce(rv.comentarios_abonos -> (position_index - 1), 'null'::jsonb)
      order by position_index), '[]'::jsonb)
      from generate_series(1, jsonb_array_length(coalesce(rv.abonos,'[]'::jsonb)))
        as positions(position_index))
      || case when nullif(trim(coalesce(p_comment,'')), '') is null
        then 'null'::jsonb
        else to_jsonb(trim(p_comment)) end,
    fechas_abonos=(select coalesce(jsonb_agg(
      coalesce(rv.fechas_abonos -> (position_index - 1), 'null'::jsonb)
      order by position_index), '[]'::jsonb)
      from generate_series(1, jsonb_array_length(coalesce(rv.abonos,'[]'::jsonb)))
        as positions(position_index))
      || to_jsonb(timezone('America/Guayaquil', now())::date),
    metodos_pago_abonos=(select coalesce(array_agg(rv.metodos_pago_abonos[position_index]
      order by position_index), '{}'::text[])||p_payment_method
      from generate_series(1, jsonb_array_length(coalesce(rv.abonos,'[]'::jsonb)))
        as positions(position_index)),
    numeros_cheque_abonos=(select coalesce(array_agg(rv.numeros_cheque_abonos[position_index]
      order by position_index), '{}'::text[])||nullif(btrim(p_check_number),'')
      from generate_series(1, jsonb_array_length(coalesce(rv.abonos,'[]'::jsonb)))
        as positions(position_index)),
    bancos_emisores_abonos=(select coalesce(array_agg(rv.bancos_emisores_abonos[position_index]
      order by position_index), '{}'::text[])||nullif(btrim(p_bank_id),'')
      from generate_series(1, jsonb_array_length(coalesce(rv.abonos,'[]'::jsonb)))
        as positions(position_index))
  where rv.organization_id=org and rv.nro_fila=target_row.nro_fila
    and rv.mes_reporte=target_row.mes_reporte;
  current_balance:=greatest(current_balance-p_amount,0);
  stored:=jsonb_build_object(
    'remaining_balance', current_balance,
    'request_fingerprint', request_fingerprint
  );
  insert into public.enterprise_requests(organization_id,request_id,action,result)
    values(org,p_request_id,'record_calendar_payment',stored);
  return query select current_balance;
end; $$;

revoke all on function public.record_calendar_payment(uuid,uuid,numeric,text,bigint,text,text,text,boolean)
  from public,anon;
grant execute on function public.record_calendar_payment(uuid,uuid,numeric,text,bigint,text,text,text,boolean)
  to authenticated;

notify pgrst, 'reload schema';

commit;

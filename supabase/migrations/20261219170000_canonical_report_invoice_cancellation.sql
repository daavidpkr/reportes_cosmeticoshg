begin;

-- Cancellation from the report seller selector has the same transaction and
-- audit contract as import cancellation. Financial history is deliberately
-- untouched; only the operational status and seller are changed.
create or replace function public.enterprise_cancel_invoice(
  p_request_id uuid,
  p_ref_fact text,
  p_report_name text,
  p_row_number integer,
  p_cancellation_method text,
  p_cancellation_confirmed_at date,
  p_credit_note_number text,
  p_reason text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  ref text := trim(coalesce(p_ref_fact, ''));
  old_status text;
  old_seller text;
  result jsonb;
begin
  if p_request_id is null or ref = '' or p_row_number < 1
     or nullif(trim(coalesce(p_report_name, '')), '') is null
     or p_cancellation_method not in ('sri', 'credit_note')
     or p_cancellation_confirmed_at is null
     or (p_cancellation_method = 'credit_note'
         and nullif(trim(coalesce(p_credit_note_number, '')), '') is null) then
    raise exception 'invalid invoice cancellation';
  end if;

  if exists (select 1 from public.enterprise_requests
    where organization_id = org and request_id = p_request_id) then
    return (select er.result from public.enterprise_requests er
      where er.organization_id = org and er.request_id = p_request_id);
  end if;

  select f.operational_status into old_status
    from public.facturas_maestras f
    where f.organization_id = org and f.ref_fact = ref
    for update;
  if not found then raise exception 'enterprise invoice not found'; end if;

  select rv.vendedor into old_seller
    from public.reportes_ventas rv
    where rv.organization_id = org and rv.ref_fact = ref
    order by rv.mes_reporte desc, rv.nro_fila desc, rv.id desc
    limit 1;

  if old_status = 'cancelled' then
    result := jsonb_build_object('reference', ref,
      'operational_status', 'cancelled');
  else
    update public.facturas_maestras
      set operational_status = 'cancelled',
          cancellation_method = p_cancellation_method,
          cancellation_confirmed_at = p_cancellation_confirmed_at,
          credit_note_number = nullif(trim(coalesce(p_credit_note_number, '')), ''),
          cancellation_comment = nullif(trim(coalesce(p_reason, '')), '')
      where organization_id = org and ref_fact = ref;

    update public.reportes_ventas
      set vendedor = null
      where organization_id = org and ref_fact = ref;

    insert into public.invoice_cancellation_audit
      (organization_id, factura_id, previous_seller, previous_status, new_status,
       cancellation_method, cancellation_confirmed_at, credit_note_number,
       cancellation_comment, source, details)
    values (org, ref, old_seller, coalesce(old_status, 'normal'), 'cancelled',
      p_cancellation_method, p_cancellation_confirmed_at,
      nullif(trim(coalesce(p_credit_note_number, '')), ''),
      nullif(trim(coalesce(p_reason, '')), ''), 'report_seller_selector',
      jsonb_build_object('request_id', p_request_id,
        'report_name', p_report_name, 'row_number', p_row_number));

    update public.payment_reminders
      set active = false
      where organization_id = org and factura_id = ref and active;

    result := jsonb_build_object('reference', ref,
      'operational_status', 'cancelled');
  end if;

  insert into public.enterprise_requests(organization_id, request_id, action, result)
    values (org, p_request_id, 'cancel_invoice', result);
  return result;
end;
$$;

revoke all on function public.enterprise_cancel_invoice(uuid,text,text,integer,text,date,text,text)
  from public, anon;
grant execute on function public.enterprise_cancel_invoice(uuid,text,text,integer,text,date,text,text)
  to authenticated;
notify pgrst, 'reload schema';
commit;

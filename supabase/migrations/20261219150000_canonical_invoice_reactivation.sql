begin;

-- Reactivation is deliberately available only through this RPC.  The trigger
-- rejects every direct cancelled -> normal update, while this SECURITY
-- DEFINER function opens a transaction-local capability for its own update.
create or replace function public.enforce_invoice_cancellation_invariants()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE'
     and old.operational_status = 'cancelled'
     and new.operational_status <> 'cancelled'
     and coalesce(current_setting('app.authorized_invoice_reactivation', true), '') <> 'on' then
    raise exception 'cancelled invoice % cannot be reactivated directly', old.ref_fact;
  end if;
  return new;
end;
$$;

create or replace function public.enterprise_reactivate_invoice(
  p_request_id uuid,
  p_ref_fact text,
  p_seller_code text,
  p_report_name text,
  p_row_number integer
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  ref text := trim(coalesce(p_ref_fact, ''));
  seller text := upper(trim(coalesce(p_seller_code, '')));
  old_status text;
  old_seller text;
  result jsonb;
begin
  if p_request_id is null or ref = '' or seller = ''
     or seller in ('ANUL', 'ANULADA') or p_row_number < 1
     or nullif(trim(coalesce(p_report_name, '')), '') is null then
    raise exception 'invalid invoice reactivation';
  end if;
  if exists (select 1 from public.enterprise_requests
    where organization_id = org and request_id = p_request_id) then
    return (select er.result from public.enterprise_requests er
      where er.organization_id = org and er.request_id = p_request_id);
  end if;
  if not exists (select 1 from public.vendedores
    where organization_id = org and upper(trim(codigo)) = seller) then
    raise exception 'invalid seller for invoice reactivation';
  end if;

  select f.operational_status into old_status
    from public.facturas_maestras f
    where f.organization_id = org and f.ref_fact = ref
    for update;
  if not found then raise exception 'enterprise invoice not found'; end if;
  if old_status <> 'cancelled' then
    raise exception 'invoice % is not cancelled', ref;
  end if;

  select rv.vendedor into old_seller
    from public.reportes_ventas rv
    where rv.organization_id = org and rv.ref_fact = ref
    order by rv.mes_reporte desc, rv.nro_fila desc, rv.id desc
    limit 1;

  perform set_config('app.authorized_invoice_reactivation', 'on', true);
  update public.facturas_maestras
    set operational_status = 'normal',
        cancellation_method = null,
        cancellation_confirmed_at = null,
        credit_note_number = null,
        cancellation_comment = null
    where organization_id = org and ref_fact = ref;

  -- Keep all report rows, payments, polish and payment history intact.  Only
  -- the seller marker is restored, so every aggregate/filter sees the row as
  -- normal on the next snapshot.
  update public.reportes_ventas
    set vendedor = seller
    where organization_id = org and ref_fact = ref;

  insert into public.invoice_cancellation_audit
    (organization_id, factura_id, previous_seller, previous_status, new_status,
     source, details)
  values (org, ref, old_seller, 'cancelled', 'normal',
          'invoice_reactivation',
          jsonb_build_object('request_id', p_request_id,
                             'report_name', p_report_name,
                             'row_number', p_row_number,
                             'seller_code', seller));

  -- A reactivated unpaid invoice resumes its canonical reminder schedule.
  if exists (select 1 from public.invoice_payment_terms t
    where t.organization_id = org and t.factura_id = ref and t.active) then
    perform public.sync_enterprise_reminder(
      org, ref, p_request_id, 'Automatic schedule after invoice reactivation');
  end if;

  result := jsonb_build_object('reference', ref, 'seller', seller,
                               'operational_status', 'normal');
  insert into public.enterprise_requests(organization_id, request_id, action, result)
    values (org, p_request_id, 'reactivate_invoice', result);
  return result;
end;
$$;

drop trigger if exists enforce_invoice_cancellation_invariants
  on public.facturas_maestras;
create constraint trigger enforce_invoice_cancellation_invariants
after insert or update of operational_status, cancellation_method,
  cancellation_confirmed_at, credit_note_number on public.facturas_maestras
deferrable initially deferred for each row
execute function public.enforce_invoice_cancellation_invariants();

revoke all on function public.enforce_invoice_cancellation_invariants() from public, anon, authenticated;
revoke all on function public.enterprise_reactivate_invoice(uuid,text,text,text,integer) from public, anon;
grant execute on function public.enterprise_reactivate_invoice(uuid,text,text,text,integer) to authenticated;
notify pgrst, 'reload schema';
commit;

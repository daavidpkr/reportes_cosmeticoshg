begin;

alter table public.facturas_maestras
  add column if not exists original_xml_status text not null default 'AUTORIZADO',
  add column if not exists operational_status text not null default 'normal',
  add column if not exists cancellation_method text,
  add column if not exists cancellation_confirmed_at date,
  add column if not exists credit_note_number text,
  add column if not exists cancellation_comment text;

alter table public.reportes_ventas
  alter column vendedor drop not null;

alter table public.facturas_maestras
  drop constraint if exists facturas_maestras_operational_status_check,
  drop constraint if exists facturas_maestras_cancellation_fields_check;
alter table public.facturas_maestras
  add constraint facturas_maestras_operational_status_check
  check (operational_status in ('normal', 'pending_verification', 'cancelled')),
  add constraint facturas_maestras_cancellation_fields_check
  check (
    (operational_status = 'cancelled'
      and cancellation_method in ('sri', 'credit_note')
      and cancellation_confirmed_at is not null
      and (cancellation_method = 'sri'
        or nullif(btrim(credit_note_number), '') is not null))
    or
    (operational_status <> 'cancelled'
      and cancellation_method is null
      and cancellation_confirmed_at is null
      and credit_note_number is null)
  );

create table if not exists public.invoice_cancellation_audit (
  id bigint generated always as identity primary key,
  organization_id uuid not null,
  factura_id text not null,
  previous_seller text,
  previous_status text not null,
  new_status text not null,
  cancellation_method text,
  cancellation_confirmed_at date,
  credit_note_number text,
  cancellation_comment text,
  changed_by uuid default auth.uid(),
  changed_at timestamptz not null default clock_timestamp(),
  source text not null,
  details jsonb not null default '{}'::jsonb,
  constraint invoice_cancellation_audit_status_check
    check (previous_status in ('normal', 'pending_verification', 'cancelled')
      and new_status in ('normal', 'pending_verification', 'cancelled'))
);

alter table public.invoice_cancellation_audit enable row level security;
alter table public.invoice_cancellation_audit force row level security;
drop policy if exists invoice_cancellation_audit_same_org_read
  on public.invoice_cancellation_audit;
create policy invoice_cancellation_audit_same_org_read
  on public.invoice_cancellation_audit for select to authenticated
  using (organization_id = public.require_current_organization_id());
revoke all on table public.invoice_cancellation_audit from public, anon, authenticated;
grant select on table public.invoice_cancellation_audit to authenticated;
revoke all on sequence public.invoice_cancellation_audit_id_seq from public, anon, authenticated;

create index if not exists invoice_cancellation_audit_org_invoice_idx
  on public.invoice_cancellation_audit (organization_id, factura_id, changed_at desc);
create index if not exists facturas_maestras_operational_status_idx
  on public.facturas_maestras (organization_id, operational_status);

create or replace function public.enforce_invoice_cancellation_invariants()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.operational_status = 'cancelled' then
    if exists (
      select 1 from public.reportes_ventas rv
      where rv.organization_id = new.organization_id
        and rv.ref_fact = new.ref_fact
        and jsonb_array_length(coalesce(rv.abonos, '[]'::jsonb)) > 0
    ) then
      raise exception 'cancelled invoice % cannot have payments or abonos', new.ref_fact;
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists enforce_invoice_cancellation_invariants
  on public.facturas_maestras;
create constraint trigger enforce_invoice_cancellation_invariants
after insert or update of operational_status, cancellation_method,
  cancellation_confirmed_at, credit_note_number on public.facturas_maestras
deferrable initially deferred for each row
execute function public.enforce_invoice_cancellation_invariants();

create or replace function public.enforce_report_cancellation_invariants()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if jsonb_array_length(coalesce(new.abonos, '[]'::jsonb)) > 0
    and exists (
      select 1 from public.facturas_maestras f
      where f.organization_id = new.organization_id
        and f.ref_fact = new.ref_fact
        and f.operational_status = 'cancelled'
    ) then
    raise exception 'cancelled invoice % cannot have payments or abonos', new.ref_fact;
  end if;
  return new;
end;
$$;
drop trigger if exists enforce_report_cancellation_invariants
  on public.reportes_ventas;
create trigger enforce_report_cancellation_invariants
before insert or update of abonos, ref_fact, organization_id
on public.reportes_ventas for each row
execute function public.enforce_report_cancellation_invariants();

revoke all on function public.enforce_invoice_cancellation_invariants() from public, anon, authenticated;
revoke all on function public.enforce_report_cancellation_invariants() from public, anon, authenticated;

insert into public.invoice_cancellation_audit
  (organization_id, factura_id, previous_seller, previous_status, new_status,
   source, details)
select rv.organization_id, rv.ref_fact, rv.vendedor, 'normal',
       'pending_verification', 'legacy_seller_migration',
       jsonb_build_object('report_month', rv.mes_reporte, 'row_number', rv.nro_fila)
from public.reportes_ventas rv
where upper(trim(coalesce(rv.vendedor, ''))) in ('ANUL', 'ANULADA')
  and not exists (
    select 1 from public.invoice_cancellation_audit a
    where a.organization_id = rv.organization_id and a.factura_id = rv.ref_fact
      and a.source = 'legacy_seller_migration'
  );

update public.facturas_maestras f
set operational_status = 'pending_verification'
where exists (
  select 1 from public.reportes_ventas rv
  where rv.organization_id = f.organization_id and rv.ref_fact = f.ref_fact
    and upper(trim(coalesce(rv.vendedor, ''))) in ('ANUL', 'ANULADA')
);

update public.reportes_ventas rv
set vendedor = null
where upper(trim(coalesce(rv.vendedor, ''))) in ('ANUL', 'ANULADA');

create or replace function public.enterprise_import_monthly_invoices(
  p_request_id uuid, p_year integer, p_month integer, p_invoices jsonb
) returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_organization_id uuid := public.require_current_organization_id();
  v_item jsonb; v_invoice_ref text; v_invoice_date date; v_seller_code text;
  v_report_name text; v_next_row integer; v_inserted_rows integer := 0;
  v_customer_id uuid; v_proposed_days integer; v_canonical_days integer;
  v_exceptional_days integer; v_upsert_result jsonb; v_has_payment boolean;
  v_payment_amount numeric; v_payment_receipt bigint; v_status text;
  v_method text; v_confirmed_at date; v_credit_note text; v_comment text;
  v_old_status text; v_old_seller text;
begin
  if p_year < 2000 or p_month not between 1 and 12 or p_invoices is null
    or jsonb_typeof(p_invoices) <> 'array' then
    raise exception 'invalid monthly invoice batch';
  end if;
  if exists (select 1 from public.enterprise_requests er
    where er.organization_id = v_organization_id and er.request_id = p_request_id) then
    return coalesce((select (er.result->>'inserted_rows')::integer
      from public.enterprise_requests er where er.organization_id = v_organization_id
        and er.request_id = p_request_id), 0);
  end if;

  for v_item in select value from jsonb_array_elements(p_invoices) loop
    v_status := coalesce(nullif(v_item->>'operational_status', ''), 'normal');
    if v_status not in ('normal', 'pending_verification', 'cancelled') then
      raise exception 'invalid operational status for invoice %', coalesce(v_item->>'ref_fact', '');
    end if;
    v_method := nullif(v_item->>'cancellation_method', '');
    v_confirmed_at := nullif(v_item->>'cancellation_confirmed_at', '')::date;
    v_credit_note := nullif(btrim(v_item->>'credit_note_number'), '');
    if v_status = 'cancelled' then
      if v_method not in ('sri', 'credit_note') or v_confirmed_at is null
        or (v_method = 'credit_note' and v_credit_note is null) then
        raise exception 'cancelled invoice % requires valid method and confirmation date', coalesce(v_item->>'ref_fact', '');
      end if;
      if v_item ? 'abonos' or v_item ? 'numeros_recibo' or v_item ? 'comentarios_abonos' then
        raise exception 'cancelled invoice % cannot receive payment', coalesce(v_item->>'ref_fact', '');
      end if;
    elsif v_method is not null or v_confirmed_at is not null or v_credit_note is not null then
      raise exception 'non-cancelled invoice % cannot have cancellation fields', coalesce(v_item->>'ref_fact', '');
    end if;
    v_seller_code := trim(coalesce(v_item->>'vendedor', ''));
    if v_status = 'normal' then
      if v_seller_code = '' or upper(v_seller_code) in ('ANUL', 'ANULADA') then
        raise exception 'invalid seller "%" for invoice %', v_seller_code, coalesce(v_item->>'ref_fact', '');
      end if;
      if not exists (select 1 from public.vendedores seller
        where seller.organization_id = v_organization_id and trim(seller.codigo) = v_seller_code) then
        raise exception 'invalid seller "%" for invoice %', v_seller_code, coalesce(v_item->>'ref_fact', '');
      end if;
    elsif v_seller_code <> '' and upper(v_seller_code) not in ('ANUL', 'ANULADA') then
      raise exception 'cancelled or pending invoice % must not include a seller', coalesce(v_item->>'ref_fact', '');
    else
      v_seller_code := null;
    end if;
    if v_item ? 'payment_term_days' then
      begin v_proposed_days := (v_item->>'payment_term_days')::integer;
      exception when others then raise exception 'invalid payment term'; end;
      if v_proposed_days < 0 or v_proposed_days > 3650 then raise exception 'invalid payment term'; end if;
    end if;
    v_has_payment := v_item ? 'abonos' or v_item ? 'numeros_recibo' or v_item ? 'comentarios_abonos';
    if v_has_payment then
      if v_status = 'cancelled' or not (v_item ? 'abonos') or not (v_item ? 'numeros_recibo')
        or not (v_item ? 'comentarios_abonos') or jsonb_typeof(v_item->'abonos') <> 'array'
        or jsonb_typeof(v_item->'numeros_recibo') <> 'array'
        or jsonb_typeof(v_item->'comentarios_abonos') <> 'array'
        or jsonb_array_length(v_item->'abonos') <> 1
        or jsonb_array_length(v_item->'numeros_recibo') <> 1
        or jsonb_array_length(v_item->'comentarios_abonos') <> 1 then
        raise exception 'import payment arrays must contain one aligned tuple';
      end if;
      if jsonb_typeof(v_item->'abonos'->0) <> 'number' then raise exception 'invalid import payment amount'; end if;
      v_payment_amount := (v_item->'abonos'->>0)::numeric;
      if v_payment_amount <= 0 or abs(v_payment_amount - (v_item->>'venta')::numeric) > .005 then
        raise exception 'import payment must cover the full invoice balance';
      end if;
      if v_item->'numeros_recibo'->0 <> 'null'::jsonb then
        if jsonb_typeof(v_item->'numeros_recibo'->0) <> 'number'
          or (v_item->'numeros_recibo'->>0) !~ '^[0-9]+$' then raise exception 'invalid import receipt number'; end if;
        v_payment_receipt := (v_item->'numeros_recibo'->>0)::bigint;
        if v_payment_receipt <= 0 or v_payment_receipt > 9007199254740991 then raise exception 'invalid import receipt number'; end if;
      else v_payment_receipt := null; end if;
      if v_item->'comentarios_abonos'->0 <> 'null'::jsonb
        and jsonb_typeof(v_item->'comentarios_abonos'->0) <> 'string' then raise exception 'invalid import payment comment'; end if;
    end if;
  end loop;

  v_report_name := (array['Enero','Febrero','Marzo','Abril','Mayo','Junio','Julio','Agosto','Septiembre','Octubre','Noviembre','Diciembre'])[p_month] || ' ' || p_year::text;
  perform 1 from public.reportes_mensuales rm where rm.id = p_year::text || '-' || lpad(p_month::text, 2, '0') and rm.organization_id = v_organization_id for update;
  if not found then raise exception 'monthly report not found'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_organization_id::text || ':' || v_report_name, 0));
  select coalesce(max(rv.nro_fila), 0) into v_next_row from public.reportes_ventas rv where rv.organization_id = v_organization_id and rv.mes_reporte = v_report_name;

  for v_item in select value from jsonb_array_elements(p_invoices) order by trim(value->>'ref_fact') loop
    v_invoice_ref := trim(coalesce(v_item->>'ref_fact', ''));
    v_status := coalesce(nullif(v_item->>'operational_status', ''), 'normal');
    v_seller_code := nullif(trim(coalesce(v_item->>'vendedor', '')), '');
    v_invoice_date := (v_item->>'fecha')::date;
    v_has_payment := v_item ? 'abonos';
    if v_invoice_ref = '' or v_invoice_ref <> trim(coalesce(v_item->>'nro_fact', ''))
      or v_invoice_date < make_date(p_year, p_month, 1)
      or v_invoice_date >= (make_date(p_year, p_month, 1) + interval '1 month')::date then
      raise exception 'invalid invoice % for selected report', v_invoice_ref;
    end if;
    if v_status = 'normal' and v_seller_code is null then raise exception 'invalid seller "%" for invoice %', '', v_invoice_ref; end if;

    v_upsert_result := public.enterprise_upsert_invoice(gen_random_uuid(), v_invoice_ref,
      trim(coalesce(v_item->>'cliente', '')), trim(coalesce(v_item->>'nombre_comercial', '')),
      v_invoice_date, v_invoice_ref, (v_item->>'venta')::numeric,
      coalesce(v_item->>'identificacion_comprador', ''), coalesce(v_item->>'tipo_identificacion_comprador', ''),
      coalesce(v_item->>'direccion_comprador', ''), coalesce(v_item->>'telefono_comprador', ''),
      coalesce(v_item->>'correo_comprador', ''));
    v_customer_id := (v_upsert_result->>'customer_id')::uuid;
    select bc.payment_term_days, ipt.exceptional_term_days into v_canonical_days, v_exceptional_days
      from public.billing_customers bc join public.invoice_payment_terms ipt on ipt.organization_id = bc.organization_id and ipt.customer_id = bc.id and ipt.factura_id = v_invoice_ref and ipt.active
      where bc.id = v_customer_id and bc.organization_id = v_organization_id for update of bc, ipt;
    if not found and v_status <> 'cancelled' then raise exception 'customer could not be resolved for invoice %', v_invoice_ref; end if;
    if v_status <> 'cancelled' and coalesce(v_exceptional_days, v_canonical_days) is null then
      if not (v_item ? 'payment_term_days') then raise exception 'customer payment term is pending for invoice %', v_invoice_ref; end if;
      update public.billing_customers bc set payment_term_days = v_proposed_days, configuration_active = true, updated_at = clock_timestamp(), updated_by = auth.uid()
        where bc.id = v_customer_id and bc.organization_id = v_organization_id and bc.payment_term_days is null;
    end if;

    select f.operational_status, rv.vendedor into v_old_status, v_old_seller
      from public.facturas_maestras f left join lateral (select r.vendedor from public.reportes_ventas r where r.organization_id = f.organization_id and r.ref_fact = f.ref_fact order by r.mes_reporte desc, r.nro_fila desc, r.id desc limit 1) rv on true
      where f.organization_id = v_organization_id and f.ref_fact = v_invoice_ref for update of f;
    update public.facturas_maestras f set original_xml_status = 'AUTORIZADO', operational_status = v_status,
      cancellation_method = case when v_status = 'cancelled' then nullif(v_item->>'cancellation_method', '') else null end,
      cancellation_confirmed_at = case when v_status = 'cancelled' then nullif(v_item->>'cancellation_confirmed_at', '')::date else null end,
      credit_note_number = case when v_status = 'cancelled' then nullif(btrim(v_item->>'credit_note_number'), '') else null end,
      cancellation_comment = case when v_status = 'cancelled' then nullif(v_item->>'cancellation_comment', '') else null end
      where f.organization_id = v_organization_id and f.ref_fact = v_invoice_ref;
    if v_status <> coalesce(v_old_status, 'normal') then
      insert into public.invoice_cancellation_audit(organization_id, factura_id, previous_seller, previous_status, new_status, cancellation_method, cancellation_confirmed_at, credit_note_number, cancellation_comment, source, details)
      values(v_organization_id, v_invoice_ref, v_old_seller, coalesce(v_old_status, 'normal'), v_status,
        nullif(v_item->>'cancellation_method', ''), nullif(v_item->>'cancellation_confirmed_at', '')::date,
        nullif(btrim(v_item->>'credit_note_number'), ''), nullif(v_item->>'cancellation_comment', ''), 'invoice_import', jsonb_build_object('request_id', p_request_id));
    end if;
    if not exists (select 1 from public.reportes_ventas rv where rv.organization_id = v_organization_id and rv.mes_reporte = v_report_name and rv.ref_fact = v_invoice_ref) then
      v_next_row := v_next_row + 1;
      insert into public.reportes_ventas(organization_id, nro_fila, ref_fact, vendedor, esmaltes, abonos, numeros_recibo, comentarios_abonos, mes_reporte)
      values(v_organization_id, v_next_row, v_invoice_ref, case when v_status = 'normal' then v_seller_code else null end, 0,
        case when v_has_payment then jsonb_build_array((v_item->'abonos'->>0)::numeric) else '[]'::jsonb end,
        case when v_has_payment then array[v_payment_receipt]::bigint[] else '{}'::bigint[] end,
        case when v_has_payment then v_item->'comentarios_abonos' else '[]'::jsonb end, v_report_name);
      v_inserted_rows := v_inserted_rows + 1;
    end if;
    if v_status = 'cancelled' then
      update public.payment_reminders r set active = false where r.organization_id = v_organization_id and r.factura_id = v_invoice_ref and r.active;
    elsif v_has_payment then
      update public.payment_reminders r set active = false where r.organization_id = v_organization_id and r.factura_id = v_invoice_ref and r.active;
    elsif public.sync_enterprise_reminder(v_organization_id, v_invoice_ref, p_request_id, 'Atomic schedule after invoice import') is null then
      raise exception 'invoice % could not be scheduled: customer or payment term missing', v_invoice_ref;
    end if;
  end loop;
  insert into public.enterprise_requests(organization_id, request_id, action, result) values(v_organization_id, p_request_id, 'import_monthly_invoices', jsonb_build_object('inserted_rows', v_inserted_rows));
  return v_inserted_rows;
end;
$$;
revoke all on function public.enterprise_import_monthly_invoices(uuid, integer, integer, jsonb) from public, anon;
grant execute on function public.enterprise_import_monthly_invoices(uuid, integer, integer, jsonb) to authenticated;

create or replace function public.get_invoice_detail(p_ref_fact text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare org uuid := public.require_current_organization_id(); result jsonb;
begin
  if nullif(trim(p_ref_fact), '') is null then raise exception 'invalid invoice reference'; end if;
  select jsonb_build_object('reference', invoice.ref_fact, 'invoice_number', coalesce(nullif(invoice.nro_fact, ''), invoice.ref_fact), 'invoice_date', invoice.fecha, 'cliente', coalesce(invoice.cliente, ''), 'commercial_name', coalesce(invoice.nombre_comercial, ''), 'sale', invoice.venta, 'report_month', coalesce(report.mes_reporte, ''), 'row_number', coalesce(report.nro_fila, 0), 'seller', coalesce(report.vendedor, ''), 'operational_status', invoice.operational_status, 'original_xml_status', invoice.original_xml_status, 'cancellation_method', invoice.cancellation_method, 'cancellation_confirmed_at', invoice.cancellation_confirmed_at, 'credit_note_number', invoice.credit_note_number, 'cancellation_comment', invoice.cancellation_comment, 'nail_polish', coalesce(report.esmaltes, 0), 'abonos', coalesce(report.abonos, '[]'::jsonb), 'payment_receipts', coalesce(to_jsonb(report.numeros_recibo), '[]'::jsonb), 'payment_comments', coalesce(report.comentarios_abonos, '[]'::jsonb), 'payment_dates', coalesce(report.fechas_abonos, '[]'::jsonb), 'payment_term_days', customer.payment_term_days, 'scheduled_date', case when invoice.operational_status = 'cancelled' then null else reminder.payment_date end, 'next_collection_date', case when invoice.operational_status = 'cancelled' or invoice.venta - payment.total <= .005 then null else reminder.payment_date end, 'schedule_source', case when invoice.operational_status = 'cancelled' then null else reminder.date_source end, 'overdue', coalesce(invoice.operational_status <> 'cancelled' and invoice.venta - payment.total > .005 and reminder.payment_date < timezone('America/Guayaquil', now())::date, false)) into result
  from public.facturas_maestras invoice
  left join lateral (select rv.* from public.reportes_ventas rv where rv.organization_id = org and rv.ref_fact = invoice.ref_fact order by rv.mes_reporte desc, rv.nro_fila desc, rv.id desc limit 1) report on true
  left join lateral (select bc.payment_term_days from public.invoice_payment_terms term join public.billing_customers bc on bc.organization_id = term.organization_id and bc.id = term.customer_id where term.organization_id = org and term.factura_id = invoice.ref_fact and term.active order by term.updated_at desc limit 1) customer on true
  left join lateral (select pr.payment_date, pr.date_source from public.payment_reminders pr where pr.organization_id = org and pr.factura_id = invoice.ref_fact and pr.active order by pr.updated_at desc, pr.id desc limit 1) reminder on true
  cross join lateral (select coalesce(sum(value::numeric), 0) total from jsonb_array_elements_text(coalesce(report.abonos, '[]'::jsonb)) value) payment
  where invoice.organization_id = org and invoice.ref_fact = trim(p_ref_fact);
  return result;
end;
$$;
revoke all on function public.get_invoice_detail(text) from public, anon;
grant execute on function public.get_invoice_detail(text) to authenticated;

create or replace function public.list_enterprise_customer_summaries()
returns setof jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'name', c.name, 'commercial_name', c.commercial_name, 'payment_term_days', c.payment_term_days, 'configuration_active', c.configuration_active, 'invoice_count', coalesce(x.invoice_count, 0), 'debt', coalesce(x.debt, 0), 'next_collection_date', x.next_collection_date, 'overdue', coalesce(x.overdue, false))
  from public.billing_customers c
  left join lateral (select count(*)::integer invoice_count, coalesce(sum(case when f.operational_status = 'cancelled' then 0 else greatest(f.venta - coalesce(p.paid, 0), 0) end), 0) debt, min(case when f.operational_status <> 'cancelled' and r.active and f.venta - coalesce(p.paid, 0) > .005 then r.payment_date end) next_collection_date, bool_or(f.operational_status <> 'cancelled' and r.active and f.venta - coalesce(p.paid, 0) > .005 and r.payment_date < timezone('America/Guayaquil', now())::date) overdue
    from public.invoice_payment_terms t join public.facturas_maestras f on f.organization_id = t.organization_id and f.ref_fact = t.factura_id
    left join lateral (select coalesce(sum(value::numeric), 0) paid from public.reportes_ventas rv, jsonb_array_elements_text(coalesce(rv.abonos, '[]'::jsonb)) value where rv.organization_id = f.organization_id and rv.ref_fact = f.ref_fact) p on true
    left join lateral (select pr.active, pr.payment_date from public.payment_reminders pr where pr.organization_id = f.organization_id and pr.factura_id = f.ref_fact order by pr.updated_at desc, pr.id desc limit 1) r on true
    where t.organization_id = c.organization_id and t.customer_id = c.id and t.active) x on true
  where c.organization_id = public.require_current_organization_id() and c.configuration_active order by c.name;
$$;
revoke all on function public.list_enterprise_customer_summaries() from public, anon;
grant execute on function public.list_enterprise_customer_summaries() to authenticated;

notify pgrst, 'reload schema';

commit;

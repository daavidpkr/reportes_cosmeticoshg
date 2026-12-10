begin;

alter table public.facturas_maestras
  add column if not exists original_xml_status text not null default 'AUTORIZADO',
  add column if not exists operational_status text not null default 'normal',
  add column if not exists cancellation_method text,
  add column if not exists cancellation_confirmed_at date,
  add column if not exists credit_note_number text,
  add column if not exists cancellation_comment text;

alter table public.facturas_maestras
  drop constraint if exists facturas_maestras_operational_status_check;
alter table public.facturas_maestras
  add constraint facturas_maestras_operational_status_check
  check (operational_status in ('normal', 'pending_verification', 'cancelled'));

create table if not exists public.invoice_cancellation_audit (
  id bigint generated always as identity primary key,
  organization_id uuid not null,
  factura_id text not null,
  previous_seller text,
  source text not null,
  migrated_at timestamptz not null default clock_timestamp(),
  migrated_by uuid default auth.uid(),
  details jsonb not null default '{}'::jsonb
);

insert into public.invoice_cancellation_audit
  (organization_id, factura_id, previous_seller, source, details)
select rv.organization_id, rv.ref_fact, rv.vendedor, 'legacy_seller_migration',
       jsonb_build_object('report_month', rv.mes_reporte, 'row_number', rv.nro_fila)
from public.reportes_ventas rv
where upper(trim(coalesce(rv.vendedor, ''))) in ('ANUL', 'ANULADA')
  and not exists (select 1 from public.invoice_cancellation_audit a
    where a.organization_id = rv.organization_id and a.factura_id = rv.ref_fact
      and a.source = 'legacy_seller_migration');

update public.facturas_maestras f
set operational_status = 'pending_verification'
where exists (select 1 from public.reportes_ventas rv
  where rv.organization_id = f.organization_id and rv.ref_fact = f.ref_fact
    and upper(trim(coalesce(rv.vendedor, ''))) in ('ANUL', 'ANULADA'));

update public.reportes_ventas rv set vendedor = ''
where upper(trim(coalesce(rv.vendedor, ''))) in ('ANUL', 'ANULADA');

create or replace function public.list_enterprise_customer_summaries()
returns setof jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', c.id, 'name', c.name, 'commercial_name', c.commercial_name,
    'payment_term_days', c.payment_term_days,
    'configuration_active', c.configuration_active,
    'invoice_count', coalesce(x.invoice_count, 0), 'debt', coalesce(x.debt, 0),
    'next_collection_date', x.next_collection_date,
    'overdue', coalesce(x.overdue, false))
  from public.billing_customers c
  left join lateral (
    select count(*)::integer invoice_count,
      coalesce(sum(greatest(f.venta - coalesce(p.paid, 0), 0)), 0) debt,
      min(case when r.active and f.venta - coalesce(p.paid, 0) > .005
               then r.payment_date end) next_collection_date,
      bool_or(r.active and f.venta - coalesce(p.paid, 0) > .005
              and r.payment_date < timezone('America/Guayaquil', now())::date) overdue
    from public.invoice_payment_terms t
    join public.facturas_maestras f on f.organization_id = t.organization_id
      and f.ref_fact = t.factura_id
    left join lateral (select coalesce(sum(value::numeric), 0) paid
      from public.reportes_ventas rv,
        jsonb_array_elements_text(coalesce(rv.abonos, '[]'::jsonb)) value
      where rv.organization_id = f.organization_id and rv.ref_fact = f.ref_fact) p on true
    left join lateral (select pr.active, pr.payment_date
      from public.payment_reminders pr where pr.organization_id = f.organization_id
        and pr.factura_id = f.ref_fact order by pr.updated_at desc, pr.id desc limit 1) r on true
    where t.organization_id = c.organization_id and t.customer_id = c.id and t.active
      and f.operational_status <> 'cancelled'
  ) x on true
  where c.organization_id = public.require_current_organization_id()
    and c.configuration_active order by c.name;
$$;
revoke all on function public.list_enterprise_customer_summaries() from public, anon;
grant execute on function public.list_enterprise_customer_summaries() to authenticated;

-- Preserve the deployed atomic/idempotent body while replacing only the
-- seller comparison and cancellation side effects.
do $$
declare d text;
begin
  select pg_get_functiondef('public.enterprise_import_monthly_invoices(uuid,integer,integer,jsonb)'::regprocedure) into d;
  d := replace(d, 'or v_seller_label='''' then',
    'or (v_seller_label='''' and coalesce(v_item->>''operational_status'', ''normal'') = ''normal'') then');
  d := replace(d, 'v_seller_label=case when trim(seller.codigo)='''' then trim(seller.nombre) else trim(seller.codigo)||'' - ''||trim(seller.nombre) end',
    'trim(seller.codigo)=v_seller_label');
  d := replace(d, 'if not exists(select 1 from public.vendedores seller',
    'if coalesce(v_item->>''operational_status'', ''normal'') = ''normal'' and not exists(select 1 from public.vendedores seller');
  d := replace(d, 'or v_seller_label='''' then',
    'or (v_seller_label='''' and coalesce(v_item->>''operational_status'', ''normal'') = ''normal'') then');
  d := replace(d, 'if not found then raise exception' || chr(10) ||
      '      ''customer could not be resolved for invoice %'',v_invoice_ref; end if;',
    'if not found and coalesce(v_item->>''operational_status'', ''normal'') = ''normal'' then raise exception' || chr(10) ||
      '      ''customer could not be resolved for invoice %'',v_invoice_ref; end if;');
  d := replace(d, 'if coalesce(v_exceptional_days,v_canonical_days) is null then',
    'if coalesce(v_exceptional_days,v_canonical_days) is null and coalesce(v_item->>''operational_status'', ''normal'') = ''normal'' then');
  d := replace(d, 'values(v_organization_id,v_next_row,v_invoice_ref,v_seller_label,0,',
    'values(v_organization_id,v_next_row,v_invoice_ref,case when coalesce(v_item->>''operational_status'', ''normal'') <> ''normal'' then '''' else v_seller_label end,0,');
  d := replace(d, '    if not exists(select 1 from public.reportes_ventas rv',
    '    update public.facturas_maestras set original_xml_status = ''AUTORIZADO'', operational_status = coalesce(nullif(v_item->>''operational_status'', ''''), ''normal''), cancellation_method = nullif(v_item->>''cancellation_method'', ''''), cancellation_confirmed_at = nullif(v_item->>''cancellation_confirmed_at'', '''')::date, credit_note_number = nullif(v_item->>''credit_note_number'', ''''), cancellation_comment = nullif(v_item->>''cancellation_comment'', '''') where organization_id = v_organization_id and ref_fact = v_invoice_ref;' || chr(10) ||
    '    if not exists(select 1 from public.reportes_ventas rv');
  d := replace(d, '    if v_has_payment then' || chr(10) ||
      '      update public.payment_reminders r set active=false',
    '    if coalesce(v_item->>''operational_status'', ''normal'') in (''cancelled'', ''pending_verification'') then' || chr(10) ||
      '      update public.payment_reminders r set active=false');
  execute d;
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef('public.get_invoice_detail(text)'::regprocedure) into d;
  d := replace(d, '''seller'', coalesce(report.vendedor, ''''),',
    '''seller'', coalesce(report.vendedor, ''''), ''operational_status'', invoice.operational_status,');
  d := replace(d, 'upper(trim(coalesce(report.vendedor, ''''))) in (''ANUL'', ''ANULADA'')',
    'invoice.operational_status = ''cancelled''');
  d := replace(d, 'upper(trim(coalesce(report.vendedor, ''''))) not in (''ANUL'', ''ANULADA'')',
    'invoice.operational_status <> ''cancelled''');
  execute d;
end $$;

notify pgrst, 'reload schema';
commit;

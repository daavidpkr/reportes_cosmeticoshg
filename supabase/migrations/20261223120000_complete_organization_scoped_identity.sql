-- Complete organization-scoped business identities without changing existing
-- financial rows. Technical identifiers are preserved where they already
-- exist; only the business uniqueness and dependent foreign keys change.

begin;

set local lock_timeout = '15s';
set local statement_timeout = '180s';

lock table
  public.facturas_maestras,
  public.invoice_payment_terms,
  public.payment_reminders,
  public.reportes_ventas,
  public.reportes_mensuales,
  public.vendedores
  in share row exclusive mode;

do $$
declare
  invalid_count bigint;
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name in (
        'facturas_maestras','reportes_ventas','reportes_mensuales',
        'vendedores','invoice_payment_terms','payment_reminders'
      )
      and column_name = 'organization_id'
      and is_nullable <> 'NO'
  ) then
    raise exception 'organization_id must remain NOT NULL on organization-owned tables';
  end if;

  select count(*) into invalid_count
  from (select id from public.facturas_maestras group by id having count(*) <> 1) q;
  if invalid_count <> 0 then
    raise exception 'facturas_maestras.id is not a stable technical identity';
  end if;

  if exists (select 1 from public.facturas_maestras where id is null) then
    raise exception 'facturas_maestras.id contains NULL';
  end if;
  if exists (select 1 from public.facturas_maestras where organization_id is null) then
    raise exception 'facturas_maestras has NULL organization_id';
  end if;
  if exists (
    select 1 from public.facturas_maestras
    group by organization_id, ref_fact having count(*) > 1
  ) then
    raise exception 'duplicate invoice identity inside an organization';
  end if;
  if exists (
    select 1 from public.reportes_mensuales
    group by organization_id, id having count(*) > 1
  ) then
    raise exception 'duplicate monthly report identity inside an organization';
  end if;
  if exists (
    select 1 from public.reportes_mensuales
    group by organization_id, anio, mes having count(*) > 1
  ) then
    raise exception 'duplicate monthly report period inside an organization';
  end if;
  if exists (
    select 1 from public.reportes_ventas
    group by organization_id, nro_fila, mes_reporte having count(*) > 1
  ) then
    raise exception 'duplicate report row identity inside an organization';
  end if;
  if exists (
    select 1 from public.vendedores
    group by organization_id, codigo having count(*) > 1
  ) then
    raise exception 'duplicate seller identity inside an organization';
  end if;
  if exists (
    select 1
    from public.reportes_ventas r
    left join public.facturas_maestras f
      on f.organization_id = r.organization_id and f.ref_fact = r.ref_fact
    where nullif(trim(r.ref_fact), '') is not null and f.id is null
  ) then
    raise exception 'report rows contain cross-organization or orphan invoice references';
  end if;
  if exists (
    select 1
    from public.invoice_payment_terms t
    left join public.facturas_maestras f
      on f.organization_id = t.organization_id and f.ref_fact = t.factura_id
    where f.id is null
  ) then
    raise exception 'invoice payment terms contain cross-organization or orphan references';
  end if;
  if exists (
    select 1
    from public.payment_reminders r
    left join public.facturas_maestras f
      on f.organization_id = r.organization_id and f.ref_fact = r.factura_id
    where f.id is null
  ) then
    raise exception 'payment reminders contain cross-organization or orphan references';
  end if;
end;
$$;

-- The old foreign keys target the globally unique ref_fact. Remove them only
-- after the preflight above has proved that the organization-aware relation is
-- complete and unambiguous.
alter table public.invoice_payment_terms
  drop constraint invoice_payment_terms_factura_id_fkey;
alter table public.payment_reminders
  drop constraint payment_reminders_factura_id_fkey;
alter table public.reportes_ventas
  drop constraint reportes_ventas_ref_fact_fkey;

-- Preserve the technical invoice id as the primary key and scope the business
-- reference by organization.
alter table public.facturas_maestras
  drop constraint facturas_maestras_ref_fact_key,
  drop constraint facturas_maestras_pkey;
alter table public.facturas_maestras
  add constraint facturas_maestras_pkey primary key (id),
  add constraint facturas_maestras_organization_id_ref_fact_key
    unique (organization_id, ref_fact);

-- A report id is a business label (YYYY-MM), not a global technical id.
alter table public.reportes_mensuales
  drop constraint reportes_mensuales_anio_mes_key,
  drop constraint reportes_mensuales_pkey;
alter table public.reportes_mensuales
  add constraint reportes_mensuales_pkey primary key (organization_id, id),
  add constraint reportes_mensuales_organization_id_anio_mes_key
    unique (organization_id, anio, mes);

alter table public.reportes_ventas
  drop constraint reportes_ventas_nro_fila_mes_reporte_key;
alter table public.reportes_ventas
  add constraint reportes_ventas_organization_id_nro_fila_mes_reporte_key
    unique (organization_id, nro_fila, mes_reporte);

alter table public.vendedores
  drop constraint vendedores_pkey;
alter table public.vendedores
  add constraint vendedores_pkey primary key (organization_id, codigo);

alter table public.invoice_payment_terms
  add constraint invoice_payment_terms_organization_factura_fkey
    foreign key (organization_id, factura_id)
    references public.facturas_maestras (organization_id, ref_fact)
    on update cascade on delete cascade;
alter table public.payment_reminders
  add constraint payment_reminders_organization_factura_fkey
    foreign key (organization_id, factura_id)
    references public.facturas_maestras (organization_id, ref_fact)
    on update cascade on delete cascade;
alter table public.reportes_ventas
  add constraint reportes_ventas_organization_ref_fact_fkey
    foreign key (organization_id, ref_fact)
    references public.facturas_maestras (organization_id, ref_fact)
    on delete cascade;

-- The legacy user/invoice uniqueness was also global with respect to the
-- invoice reference. Keep its idempotency intent but make the organization an
-- explicit part of the identity.
alter table public.payment_reminders
  drop constraint payment_reminders_user_factura_key;
alter table public.payment_reminders
  add constraint payment_reminders_user_organization_factura_key
    unique (user_id, organization_id, factura_id);

-- Update only the live RPC definitions. Assertions make the migration fail
-- instead of silently changing an unexpected future definition.
do $$
declare
  d text;
  changed text;
begin
  select pg_get_functiondef(
    'public.enterprise_upsert_invoice(uuid,text,text,text,date,text,numeric,text,text,text,text,text)'::regprocedure
  ) into d;
  if length(d) - length(replace(lower(d), 'on conflict (ref_fact)', ''))
       <> length('on conflict (ref_fact)') then
    raise exception 'unexpected enterprise_upsert_invoice conflict contract';
  end if;
  changed := replace(d, 'on conflict (ref_fact)',
                    'on conflict (organization_id, ref_fact)');
  execute changed;

  select pg_get_functiondef(
    'public.enterprise_save_report_row_unchecked(uuid,integer,text,text,text,text,date,numeric,text,numeric,jsonb,jsonb,jsonb,text)'::regprocedure
  ) into d;
  changed := replace(d, 'on conflict(ref_fact)',
                    'on conflict(organization_id,ref_fact)');
  changed := replace(changed, 'on conflict(nro_fila,mes_reporte)',
                    'on conflict(organization_id,nro_fila,mes_reporte)');
  changed := replace(changed, 'organization_id is distinct from org', 'false');
  if changed = d or changed like '%on conflict(ref_fact)%'
     or changed like '%on conflict(nro_fila,mes_reporte)%'
     or changed like '%organization_id is distinct from org%' then
    raise exception 'enterprise_save_report_row_unchecked organization rewrite failed';
  end if;
  execute changed;

  select pg_get_functiondef(
    'public.enterprise_save_monthly_report(uuid,integer,integer)'::regprocedure
  ) into d;
  changed := replace(d, 'on conflict(id)', 'on conflict(organization_id,id)');
  changed := replace(changed, 'organization_id is distinct from org', 'false');
  if changed = d or changed like '%on conflict(id)%'
     or changed like '%organization_id is distinct from org%' then
    raise exception 'enterprise_save_monthly_report organization rewrite failed';
  end if;
  execute changed;

  select pg_get_functiondef(
    'public.enterprise_import_monthly_invoices_without_terms(uuid,integer,integer,jsonb)'::regprocedure
  ) into d;
  changed := replace(d, 'f.organization_id is distinct from org', 'false');
  if changed = d or changed like '%organization_id is distinct from org%' then
    raise exception 'enterprise_import_monthly_invoices_without_terms organization rewrite failed';
  end if;
  execute changed;
end;
$$;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.facturas_maestras'::regclass
      and conname = 'facturas_maestras_organization_id_ref_fact_key'
  ) or not exists (
    select 1 from pg_constraint
    where conrelid = 'public.reportes_mensuales'::regclass
      and conname = 'reportes_mensuales_organization_id_anio_mes_key'
  ) or not exists (
    select 1 from pg_constraint
    where conrelid = 'public.reportes_ventas'::regclass
      and conname = 'reportes_ventas_organization_id_nro_fila_mes_reporte_key'
  ) or not exists (
    select 1 from pg_constraint
    where conrelid = 'public.vendedores'::regclass
      and conname = 'vendedores_pkey'
      and pg_get_constraintdef(oid) = 'PRIMARY KEY (organization_id, codigo)'
  ) then
    raise exception 'organization-scoped identity constraints were not installed';
  end if;
end;
$$;

notify pgrst, 'reload schema';

commit;

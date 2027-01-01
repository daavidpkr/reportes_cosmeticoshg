begin;

-- Synthetic-only fixture for the historical July repair migration. It is
-- intentionally isolated to the test project and must not be run in
-- production. The fixed UUIDs make cleanup and auditing deterministic.
select set_config('request.jwt.claim.sub',
  '11111111-1111-4111-8111-111111111111', false);

insert into auth.users (id, aud, role, email, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at)
values ('11111111-1111-4111-8111-111111111111', 'authenticated',
  'authenticated', 'phase4-repair@example.invalid', '{}'::jsonb,
  '{}'::jsonb, clock_timestamp(), clock_timestamp())
on conflict (id) do nothing;

insert into public.organizations (id, name)
values ('22222222-2222-4222-8222-222222222222', 'FASE 4 — FIXTURE SINTÉTICA')
on conflict (id) do nothing;

insert into public.organization_members (organization_id, user_id, role)
values ('22222222-2222-4222-8222-222222222222',
  '11111111-1111-4111-8111-111111111111', 'admin')
on conflict (organization_id, user_id) do nothing;

insert into public.facturas_maestras (
  ref_fact, cliente, nombre_comercial, fecha, nro_fact, venta,
  organization_id)
select lpad(value::text, 9, '0'), 'Cliente sintético', 'Local sintético',
  date '2026-07-01' + (value - 655), lpad(value::text, 9, '0'), 100,
  '22222222-2222-4222-8222-222222222222'
from generate_series(655, 666) value
on conflict (ref_fact) do nothing;

insert into public.reportes_mensuales (id, anio, mes, organization_id)
values ('2026-07', 2026, 7, '22222222-2222-4222-8222-222222222222')
on conflict (id) do nothing;

insert into public.reportes_ventas (
  nro_fila, ref_fact, vendedor, esmaltes, abonos, numeros_recibo,
  comentarios_abonos, mes_reporte, organization_id)
values
  (100, '000000655', '', 0, '[]'::jsonb, '{}'::bigint[], '[]'::jsonb,
    'Julio 2026', '22222222-2222-4222-8222-222222222222'),
  (101, '000000666', '', 0, '[]'::jsonb, '{}'::bigint[], '[]'::jsonb,
    'Julio 2026', '22222222-2222-4222-8222-222222222222')
on conflict (nro_fila, mes_reporte) do nothing;

insert into auth.users (id, aud, role, email, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at)
values ('33333333-3333-4333-8333-333333333333', 'authenticated',
  'authenticated', 'phase4-cancellation@example.invalid', '{}'::jsonb,
  '{}'::jsonb, clock_timestamp(), clock_timestamp())
on conflict (id) do nothing;

insert into public.organizations (id, name)
values ('5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c',
  'FASE 4 — CANCELLATION FIXTURE')
on conflict (id) do nothing;

insert into public.organization_members (organization_id, user_id, role)
values ('5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c',
  '33333333-3333-4333-8333-333333333333', 'admin')
on conflict (organization_id, user_id) do nothing;

select set_config('request.jwt.claim.sub',
  '33333333-3333-4333-8333-333333333333', false);

insert into public.facturas_maestras (
  ref_fact, cliente, nombre_comercial, fecha, nro_fact, venta,
  organization_id, operational_status)
select ref, 'Cliente sintético de cancelación', '', date '2026-07-01', ref,
  1, '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c', 'pending_verification'
from unnest(array[
  '000000594','000000625','000000648','000000681','000000726',
  '000000728','000000754','000000773','000000850','000000874'
]) ref
on conflict (ref_fact) do nothing;

insert into public.invoice_cancellation_audit (
  organization_id, factura_id, previous_seller, previous_status,
  new_status, source, changed_by)
select '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c', ref, 'ANULADA', 'normal',
  'pending_verification', 'legacy_seller_migration',
  '33333333-3333-4333-8333-333333333333'
from unnest(array[
  '000000594','000000625','000000648','000000681','000000726',
  '000000728','000000754','000000773','000000850','000000874'
]) ref
where not exists (
  select 1 from public.invoice_cancellation_audit a
  where a.organization_id = '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c'
    and a.factura_id = ref and a.source = 'legacy_seller_migration'
);

insert into public.facturas_maestras (
  ref_fact, cliente, nombre_comercial, fecha, nro_fact, venta,
  organization_id, operational_status, cancellation_method,
  cancellation_confirmed_at)
values ('000000898', 'Cliente sintético de cancelación', '', date '2026-07-20',
  '000000898', 1, '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c', 'cancelled',
  'sri', date '2026-07-20')
on conflict (ref_fact) do nothing;

select set_config('request.jwt.claim.sub',
  '11111111-1111-4111-8111-111111111111', false);

-- The production catalog already contains this corrected definition. The
-- historical migration below has a replacement bug when replayed from an
-- empty baseline: it forgets to add operational_status to GROUP BY. Normalize
-- the test copy before replaying that migration; this changes no data.
do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = 'enterprise_preview_bulk_invoice_rescheduling';
  if definition is not null then
    updated := replace(definition,
      'coalesce(bool_or(upper(trim(coalesce(rv.vendedor,'''')))=''ANULADA''),false) cancelled',
      'f.operational_status = ''cancelled'' cancelled');
    updated := replace(updated,
      'r.updated_at,f.venta' || chr(10) || '), classified',
      'r.updated_at,f.venta,f.operational_status' || chr(10) || '), classified');
    if updated <> definition then execute updated; end if;
  end if;
end;
$$;

insert into public.facturas_maestras (
  ref_fact, cliente, nombre_comercial, fecha, nro_fact, venta,
  organization_id)
values ('000000708', 'GETY SALUD Y DIAGNÓSTICO S.A.S.', 'FARMACITY',
  date '2026-07-12', '000000708', 10,
  '22222222-2222-4222-8222-222222222222')
on conflict (ref_fact) do nothing;

insert into public.billing_customers (
  organization_id, name, commercial_name, buyer_identification,
  buyer_identification_normalized, payment_term_days, configuration_active,
  updated_by)
values ('22222222-2222-4222-8222-222222222222',
  'N24 GETY SALUD Y DIAGNÓSTICO S.A.S.', 'FARMACITY', '0195172153001',
  '0195172153001', 60, true, '11111111-1111-4111-8111-111111111111')
on conflict (organization_id, normalized_name, normalized_commercial_name)
do nothing;

insert into public.invoice_payment_terms (
  organization_id, factura_id, customer_id, active, updated_by)
select '22222222-2222-4222-8222-222222222222', '000000708', id, true,
  '11111111-1111-4111-8111-111111111111'
from public.billing_customers
where organization_id = '22222222-2222-4222-8222-222222222222'
  and name like 'N24 %' and commercial_name = 'FARMACITY'
on conflict (organization_id, factura_id) do nothing;

insert into public.fcm_devices (
  user_id, token, platform, active, organization_id)
select '11111111-1111-4111-8111-111111111111',
  'phase4-repair-device-' || value::text, 'android', true,
  '22222222-2222-4222-8222-222222222222'
from generate_series(1, 5) value
on conflict (token) do nothing;

insert into public.facturas_maestras (
  ref_fact, cliente, nombre_comercial, fecha, nro_fact, venta,
  organization_id)
values
  ('000000598', 'GETY SALUD Y DIAGNÓSTICO S.A.S.', 'FARMACITY',
    date '2026-07-10', '000000598', 50.00,
    '22222222-2222-4222-8222-222222222222'),
  ('000000707', 'GETY SALUD Y DIAGNÓSTICO S.A.S.', '',
    date '2026-07-11', '000000707', 63.17,
    '22222222-2222-4222-8222-222222222222')
on conflict (ref_fact) do nothing;

insert into public.billing_customers (
  organization_id, name, commercial_name, updated_by)
values
  ('22222222-2222-4222-8222-222222222222',
    'GETY SALUD Y DIAGNÓSTICO S.A.S.', 'FARMACITY',
    '11111111-1111-4111-8111-111111111111'),
  ('22222222-2222-4222-8222-222222222222',
    'GETY SALUD Y DIAGNÓSTICO S.A.S.', '',
    '11111111-1111-4111-8111-111111111111')
on conflict (organization_id, normalized_name, normalized_commercial_name)
do nothing;

insert into public.invoice_payment_terms (
  organization_id, factura_id, customer_id, active, updated_by)
select '22222222-2222-4222-8222-222222222222', invoice.ref_fact,
  customer.id, true, '11111111-1111-4111-8111-111111111111'
from (values ('000000598', 'FARMACITY'), ('000000707', '')) as invoice(ref_fact, commercial_name)
join public.billing_customers customer
  on customer.organization_id = '22222222-2222-4222-8222-222222222222'
 and customer.commercial_name = invoice.commercial_name
on conflict (organization_id, factura_id) do nothing;

insert into public.reportes_ventas (
  nro_fila, ref_fact, vendedor, esmaltes, abonos, numeros_recibo,
  comentarios_abonos, mes_reporte, organization_id)
values
  (200, '000000598', '', 0, '[25.335]'::jsonb, ARRAY[1::bigint], '[""]'::jsonb,
    'Julio 2026', '22222222-2222-4222-8222-222222222222'),
  (201, '000000707', '', 0, '[25.335]'::jsonb, ARRAY[2::bigint], '[""]'::jsonb,
    'Julio 2026', '22222222-2222-4222-8222-222222222222')
on conflict (nro_fila, mes_reporte) do nothing;

commit;

-- Fase 4: prueba reversible de prioridad manual por campo.
-- Ejecutar únicamente en el proyecto de pruebas preparado, nunca en producción.
begin;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000000040","role":"authenticated"}';

insert into auth.users(id, email, raw_app_meta_data, raw_user_meta_data)
values ('00000000-0000-0000-0000-000000000040', 'phase4@example.invalid', '{}', '{}');
insert into public.organizations(id, name, environment)
values ('00000000-0000-0000-0000-000000000040', 'Fase 4 aislada', 'production');
insert into public.organization_members(organization_id, user_id, role)
values ('00000000-0000-0000-0000-000000000040',
        '00000000-0000-0000-0000-000000000040', 'admin');

do $$
declare customer_id uuid;
begin
  insert into public.billing_customers(
    id, organization_id, name, commercial_name, buyer_identification,
    buyer_identification_normalized, address, phone, email, updated_by)
  values ('00000000-0000-0000-0000-000000000041',
    '00000000-0000-0000-0000-000000000040', 'Cliente Fase 4', 'Comercial Fase 4',
    '0102030405', '0102030405', 'Dirección original', '0991111111',
    'original@example.invalid', auth.uid()) returning id into customer_id;

  insert into public.facturas_maestras(
    id, ref_fact, cliente, nombre_comercial, fecha, nro_fact, venta,
    organization_id, identificacion_comprador, direccion_comprador,
    telefono_comprador, correo_comprador)
  values (400040, 'F4-0001', 'Cliente Fase 4', 'Comercial Fase 4', '2026-12-01',
    'F4-0001', 100, '00000000-0000-0000-0000-000000000040', '0102030405',
    'Dirección factura 1', '0993333333', 'factura1@example.invalid');
  insert into public.invoice_payment_terms(
    organization_id, factura_id, customer_id, active, updated_by)
  values ('00000000-0000-0000-0000-000000000040', 'F4-0001', customer_id, true, auth.uid());

  perform public.update_customer_contact(customer_id,
    'Dirección manual', '0992222222', 'manual@example.invalid');
  perform public.enterprise_upsert_invoice(
    '00000000-0000-0000-0000-000000000042', 'F4-0002', 'Cliente Fase 4',
    'Comercial Fase 4', '2026-12-02', 'F4-0002', 120, '0102030405',
    '', 'Dirección factura 2', '0993333333', 'factura2@example.invalid');
  if (select phone from public.billing_customers where id = customer_id)
      <> '0992222222' then raise exception 'manual phone was overwritten'; end if;
  if (select email from public.billing_customers where id = customer_id)
      <> 'manual@example.invalid' then raise exception 'manual email was overwritten'; end if;
  if (select manual_fields->>'phone' from public.billing_customers where id = customer_id)
      <> 'manual' then raise exception 'manual phone provenance was not saved'; end if;

  perform public.restore_customer_field(customer_id, 'phone');
  if (select phone from public.billing_customers where id = customer_id)
      <> '0993333333' then raise exception 'invoice phone was not restored'; end if;
  if (select manual_fields ? 'phone' from public.billing_customers where id = customer_id)
      then raise exception 'phone priority was not removed'; end if;
end $$;

rollback;

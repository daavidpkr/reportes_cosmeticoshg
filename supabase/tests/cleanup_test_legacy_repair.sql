begin;

-- Cleanup for the synthetic-only replay fixture. Run only while the test
-- project is linked; never run this file against production.
delete from public.payment_followups where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.payment_notification_deliveries where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.payment_notification_events where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.notification_test_deliveries where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.notification_test_executions where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.payment_reminders where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.invoice_payment_terms where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.reportes_ventas where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.billing_customers where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.facturas_maestras where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.reportes_mensuales where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.fcm_devices where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.vendedores where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.catalogos where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.organization_members where organization_id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');
delete from public.organizations where id in (
  '22222222-2222-4222-8222-222222222222', '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c');

delete from auth.users
where id in (
  '11111111-1111-4111-8111-111111111111'::uuid,
  '33333333-3333-4333-8333-333333333333'::uuid
);

do $$
begin
  if exists (select 1 from public.organizations where id in (
    '22222222-2222-4222-8222-222222222222'::uuid,
    '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c'::uuid
  )) then
    raise exception 'synthetic test organizations were not fully removed';
  end if;
end;
$$;

commit;

-- Fase 3.5: prueba ficticia, aislada y reversible. Ejecutar en pruebas,
-- después de aplicar 20261231150000_scope_seller_save_rpc.sql.
begin;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000000351","role":"authenticated"}';

insert into auth.users(id, email, raw_app_meta_data, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-000000000351', 'phase35-a@example.invalid', '{}', '{}'),
  ('00000000-0000-0000-0000-000000000352', 'phase35-b@example.invalid', '{}', '{}');
insert into public.organizations(id, name, environment)
values
  ('00000000-0000-0000-0000-000000000351', 'Fase 3.5 A', 'production'),
  ('00000000-0000-0000-0000-000000000352', 'Fase 3.5 B', 'test');
insert into public.organization_members(organization_id, user_id, role)
values
  ('00000000-0000-0000-0000-000000000351', '00000000-0000-0000-0000-000000000351', 'admin'),
  ('00000000-0000-0000-0000-000000000352', '00000000-0000-0000-0000-000000000352', 'admin');

-- The session helper is deliberately switched between the two organizations.
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000000351","role":"authenticated","organization_id":"00000000-0000-0000-0000-000000000351"}', true);
select public.enterprise_save_seller('00000000-0000-0000-0000-000000000351'::uuid, null, ' 008 ', '  Vendedor A  ');

select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000000352","role":"authenticated","organization_id":"00000000-0000-0000-0000-000000000352"}', true);
select public.enterprise_save_seller('00000000-0000-0000-0000-000000000352'::uuid, null, '008', 'Vendedor B');

do $$
begin
  if (select count(*) from public.vendedores where codigo = '008') <> 2 then
    raise exception 'same seller code was not independent per organization';
  end if;
  if (select count(*) from public.vendedores where codigo = '008' and nombre = 'Vendedor A') <> 1
     or (select count(*) from public.vendedores where codigo = '008' and nombre = 'Vendedor B') <> 1 then
    raise exception 'seller normalization or names are incorrect';
  end if;
end $$;

-- A second insert in B is rejected by the organization-scoped primary key.
do $$
begin
  perform public.enterprise_save_seller('00000000-0000-0000-0000-000000000353'::uuid, null, '008', 'Otro B');
  raise exception 'duplicate seller code inside organization was accepted';
exception when unique_violation then null;
end $$;

-- Idempotent replay does not create a second row.
select public.enterprise_save_seller('00000000-0000-0000-0000-000000000352'::uuid, null, '008', 'Vendedor B');
do $$
begin
  if (select count(*) from public.vendedores where codigo = '008') <> 2 then
    raise exception 'seller retry duplicated a row';
  end if;
end $$;

select public.enterprise_delete_seller('00000000-0000-0000-0000-000000000354'::uuid, '008');
do $$
begin
  if exists (select 1 from public.vendedores where organization_id = '00000000-0000-0000-0000-000000000352' and codigo = '008') then
    raise exception 'seller B was not deleted';
  end if;
  if not exists (select 1 from public.vendedores where organization_id = '00000000-0000-0000-0000-000000000351' and codigo = '008') then
    raise exception 'seller A was deleted with seller B';
  end if;
end $$;

rollback;

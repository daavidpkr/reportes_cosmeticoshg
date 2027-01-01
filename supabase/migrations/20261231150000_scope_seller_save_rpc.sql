begin;

-- The vendedores primary key is already (organization_id, codigo). The old
-- RPC nevertheless rejected a code found in another organization, which made
-- the valid cross-organization case impossible. This replacement keeps the
-- current organization as the only write scope and lets the database primary
-- key reject duplicates inside that organization.
do $$
declare
  definition text;
begin
  select pg_get_functiondef(
    'public.enterprise_save_seller(uuid,text,text,text)'::regprocedure
  ) into definition;
  if definition is null then
    raise exception 'enterprise_save_seller RPC not found';
  end if;
  if definition not like '%organization_id is distinct from org%' then
    raise exception 'enterprise_save_seller definition did not match expected legacy guard';
  end if;
end;
$$;

create or replace function public.enterprise_save_seller(
  p_request_id uuid,
  p_old_code text,
  p_code text,
  p_name text
)
returns boolean
language plpgsql
security definer
set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  clean_code text := upper(trim(coalesce(p_code, '')));
  clean_name text := trim(coalesce(p_name, ''));
  old_code text := upper(trim(coalesce(p_old_code, '')));
begin
  if p_request_id is null or clean_code = '' or clean_name = '' then
    raise exception 'invalid seller' using errcode = '22023';
  end if;

  if exists (
    select 1 from public.enterprise_requests
    where organization_id = org
      and request_id = p_request_id
      and action = 'save_seller'
  ) then
    return true;
  end if;

  if p_old_code is null then
    insert into public.vendedores(codigo, nombre, organization_id)
    values(clean_code, clean_name, org);
  else
    update public.vendedores
       set codigo = clean_code, nombre = clean_name
     where organization_id = org and codigo = old_code;
    if not found then
      raise exception 'enterprise seller not found' using errcode = 'P0002';
    end if;
  end if;

  insert into public.enterprise_requests
    values(org, p_request_id, 'save_seller', '{}', clock_timestamp());
  return true;
end;
$$;

create or replace function public.enterprise_delete_seller(
  p_request_id uuid,
  p_code text
)
returns void
language plpgsql
security definer
set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  clean_code text := upper(trim(coalesce(p_code, '')));
begin
  if p_request_id is null or clean_code = '' then
    raise exception 'invalid seller code' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.enterprise_requests
    where organization_id = org
      and request_id = p_request_id
      and action = 'delete_seller'
  ) then
    return;
  end if;

  delete from public.vendedores
   where organization_id = org and codigo = clean_code;
  insert into public.enterprise_requests
    values(org, p_request_id, 'delete_seller', '{}', clock_timestamp());
end;
$$;

revoke all on function public.enterprise_save_seller(uuid,text,text,text)
  from public, anon;
revoke all on function public.enterprise_delete_seller(uuid,text)
  from public, anon;
grant execute on function public.enterprise_save_seller(uuid,text,text,text)
  to authenticated;
grant execute on function public.enterprise_delete_seller(uuid,text)
  to authenticated;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.vendedores'::regclass
      and conname = 'vendedores_pkey'
      and pg_get_constraintdef(oid) = 'PRIMARY KEY (organization_id, codigo)'
  ) then
    raise exception 'seller organization-scoped primary key is missing';
  end if;
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'vendedores'
      and policyname = 'members read enterprise sellers'
  ) then
    raise exception 'seller RLS policy is missing';
  end if;
end;
$$;

notify pgrst, 'reload schema';
commit;

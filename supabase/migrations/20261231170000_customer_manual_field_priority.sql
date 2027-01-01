begin;

-- Manual profile edits are tracked per field.  This is intentionally metadata
-- on the existing profile, so invoice documents remain immutable and no
-- historical document is rewritten.
alter table public.billing_customers
  add column if not exists manual_fields jsonb not null default '{}'::jsonb,
  add column if not exists manual_fields_updated_at jsonb not null default '{}'::jsonb,
  add column if not exists manual_fields_updated_by jsonb not null default '{}'::jsonb;

create or replace function public.get_customer_profile(p_customer_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare org uuid := public.require_current_organization_id(); result jsonb;
begin
  select jsonb_build_object(
    'id', c.id, 'name', c.name, 'commercial_name', c.commercial_name,
    'payment_term_days', c.payment_term_days, 'horario_atencion', c.horario_atencion,
    'configuration_active', c.configuration_active, 'address', c.address,
    'phone', c.phone, 'email', c.email,
    'contact_invoice_date', c.contact_invoice_date,
    'contact_invoice_ref', c.contact_invoice_ref,
    'manual_fields', c.manual_fields
  ) into result from public.billing_customers c
  where c.id = p_customer_id and c.organization_id = org;
  if result is null then raise exception 'enterprise customer not found'; end if;
  return result;
end;
$$;

create or replace function public.preserve_manual_customer_fields()
returns trigger language plpgsql set search_path = '' as $$
begin
  if coalesce(current_setting('app.customer_manual_edit_customer', true), '')
      <> old.id::text then
    if coalesce(old.manual_fields->>'name', '') = 'manual' then new.name := old.name; end if;
    if coalesce(old.manual_fields->>'commercial_name', '') = 'manual' then
      new.commercial_name := old.commercial_name;
    end if;
    if coalesce(old.manual_fields->>'address', '') = 'manual' then new.address := old.address; end if;
    if coalesce(old.manual_fields->>'phone', '') = 'manual' then new.phone := old.phone; end if;
    if coalesce(old.manual_fields->>'email', '') = 'manual' then new.email := old.email; end if;
    if coalesce(old.manual_fields->>'horario_atencion', '') = 'manual' then
      new.horario_atencion := old.horario_atencion;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists preserve_manual_customer_fields on public.billing_customers;
create trigger preserve_manual_customer_fields
before update on public.billing_customers
for each row execute function public.preserve_manual_customer_fields();

create or replace function public.update_customer_contact(
  p_customer_id uuid, p_address text, p_phone text, p_email text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  normalized_address text := public.clean_buyer_address(p_address);
  normalized_phone text := public.clean_buyer_phone(p_phone);
  normalized_email text := public.clean_buyer_email(p_email);
  old_row public.billing_customers%rowtype;
begin
  if trim(coalesce(p_phone, '')) <> '' and normalized_phone = '' then
    raise exception 'invalid customer phone';
  end if;
  if trim(coalesce(p_email, '')) <> '' and normalized_email = '' then
    raise exception 'invalid customer email';
  end if;
  select * into old_row from public.billing_customers c
    where c.id = p_customer_id and c.organization_id = org
      and c.configuration_active for update;
  if not found then raise exception 'enterprise customer not available for editing'; end if;
  perform set_config('app.customer_manual_edit_customer', p_customer_id::text, true);
  update public.billing_customers c set
    address = normalized_address, phone = normalized_phone, email = normalized_email,
    manual_fields = c.manual_fields || jsonb_build_object(
      'address', case when normalized_address is distinct from old_row.address then 'manual' else coalesce(c.manual_fields->>'address','') end,
      'phone', case when normalized_phone is distinct from old_row.phone then 'manual' else coalesce(c.manual_fields->>'phone','') end,
      'email', case when normalized_email is distinct from old_row.email then 'manual' else coalesce(c.manual_fields->>'email','') end),
    manual_fields_updated_at = c.manual_fields_updated_at || jsonb_build_object(
      'address', case when normalized_address is distinct from old_row.address then to_jsonb(clock_timestamp()) else c.manual_fields_updated_at->'address' end,
      'phone', case when normalized_phone is distinct from old_row.phone then to_jsonb(clock_timestamp()) else c.manual_fields_updated_at->'phone' end,
      'email', case when normalized_email is distinct from old_row.email then to_jsonb(clock_timestamp()) else c.manual_fields_updated_at->'email' end),
    manual_fields_updated_by = c.manual_fields_updated_by || jsonb_build_object(
      'address', case when normalized_address is distinct from old_row.address then to_jsonb(auth.uid()) else c.manual_fields_updated_by->'address' end,
      'phone', case when normalized_phone is distinct from old_row.phone then to_jsonb(auth.uid()) else c.manual_fields_updated_by->'phone' end,
      'email', case when normalized_email is distinct from old_row.email then to_jsonb(auth.uid()) else c.manual_fields_updated_by->'email' end),
    updated_at = clock_timestamp(), updated_by = auth.uid()
  where c.id = p_customer_id and c.organization_id = org;
  perform set_config('app.customer_manual_edit_customer', '', true);
  return public.get_customer_profile(p_customer_id);
end;
$$;

create or replace function public.restore_customer_field(
  p_customer_id uuid, p_field text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  source_cliente text;
  source_commercial_name text;
  source_address text;
  source_phone text;
  source_email text;
begin
  if p_field not in ('name','commercial_name','address','phone','email','horario_atencion') then
    raise exception 'invalid customer field';
  end if;
  select f.cliente, f.nombre_comercial, f.direccion_comprador,
    f.telefono_comprador, f.correo_comprador
  into source_cliente, source_commercial_name, source_address,
    source_phone, source_email
  from public.invoice_payment_terms t
  join public.facturas_maestras f
    on f.organization_id = t.organization_id and f.ref_fact = t.factura_id
  where t.organization_id = org and t.customer_id = p_customer_id and t.active
  order by f.fecha desc, f.ref_fact desc
  limit 1;

  perform set_config('app.customer_manual_edit_customer', p_customer_id::text, true);
  update public.billing_customers c set
    name = case when p_field = 'name' and source_cliente is not null
      then trim(source_cliente) else c.name end,
    commercial_name = case when p_field = 'commercial_name'
      and source_commercial_name is not null
      then trim(source_commercial_name) else c.commercial_name end,
    address = case when p_field = 'address'
      and nullif(trim(coalesce(source_address, '')), '') is not null
      then public.clean_buyer_address(source_address) else c.address end,
    phone = case when p_field = 'phone'
      and nullif(trim(coalesce(source_phone, '')), '') is not null
      then public.clean_buyer_phone(source_phone) else c.phone end,
    email = case when p_field = 'email'
      and nullif(trim(coalesce(source_email, '')), '') is not null
      then public.clean_buyer_email(source_email) else c.email end,
    manual_fields = c.manual_fields - p_field,
    manual_fields_updated_at = c.manual_fields_updated_at - p_field,
    manual_fields_updated_by = c.manual_fields_updated_by - p_field,
    updated_at = clock_timestamp(), updated_by = auth.uid()
  where c.id = p_customer_id and c.organization_id = org and c.configuration_active;
  if not found then raise exception 'enterprise customer not available for editing'; end if;
  perform set_config('app.customer_manual_edit_customer', '', true);
  return public.get_customer_profile(p_customer_id);
end;
$$;

revoke all on function public.update_customer_contact(uuid,text,text,text) from public, anon;
revoke all on function public.restore_customer_field(uuid,text) from public, anon;
grant execute on function public.update_customer_contact(uuid,text,text,text) to authenticated;
grant execute on function public.restore_customer_field(uuid,text) to authenticated;
notify pgrst, 'reload schema';
commit;

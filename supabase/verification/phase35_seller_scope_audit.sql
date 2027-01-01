-- Read-only audit for FASE 3.5. Run once against each authorized project.
-- It intentionally returns evidence and never changes application data.

select
  n.nspname as schema_name,
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as arguments,
  p.prosecdef as security_definer,
  pg_get_functiondef(p.oid) as definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('enterprise_save_seller', 'enterprise_delete_seller');

select
  conname,
  contype,
  pg_get_constraintdef(oid) as definition
from pg_constraint
where conrelid = 'public.vendedores'::regclass
order by conname;

select
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual,
  with_check
from pg_policies
where schemaname = 'public'
  and tablename = 'vendedores'
order by policyname;

select
  indexname,
  indexdef
from pg_indexes
where schemaname = 'public'
  and tablename = 'vendedores'
order by indexname;

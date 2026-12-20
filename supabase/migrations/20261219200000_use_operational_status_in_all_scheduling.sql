begin;

-- All cancellation decisions must use facturas_maestras.operational_status.
-- The replacements are guarded so rerunning this migration is a no-op after
-- the canonical definitions are already installed.
do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = 'list_customer_invoice_history'
    and pg_get_function_identity_arguments(p.oid) =
      'p_customer_id uuid, p_offset integer, p_limit integer, p_status text, p_search text, p_sort text';
  if definition is null then raise exception 'list_customer_invoice_history not found'; end if;
  updated := replace(definition,
    'max(rv.vendedor) filter (' || chr(10) ||
      '          where upper(trim(coalesce(rv.vendedor, ''''))) <> ''ANULADA''' || chr(10) ||
      '        ) as seller',
    'max(rv.vendedor) as seller');
  updated := replace(updated,
    'bool_or(upper(trim(coalesce(rv.vendedor, ''''))) = ''ANULADA'') as cancelled',
    'f.operational_status = ''cancelled'' as cancelled');
  if updated <> definition then execute updated; end if;
end $$;

do $$
declare
  definition text;
  updated text;
  old_status text := 'bool_or(upper(trim(coalesce(rv.vendedor, ''''))) = ''ANULADA'') as cancelled';
  new_status text := 'max(f.operational_status) = ''cancelled'' as cancelled';
  old_from text := 'from public.reportes_ventas rv';
  new_from text := 'from public.reportes_ventas rv' || chr(10) ||
    '      join public.facturas_maestras f' || chr(10) ||
    '        on f.organization_id = rv.organization_id and f.ref_fact = rv.ref_fact';
begin
  for definition in
    select pg_get_functiondef(p.oid)
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('list_pending_payment_calendar', 'search_schedulable_invoices')
  loop
    updated := replace(definition, old_status, new_status);
    updated := replace(updated, old_from, new_from);
    if updated <> definition then execute updated; end if;
  end loop;
end $$;

do $$
declare
  definition text;
  updated text;
  old_status text := 'coalesce(bool_or(upper(trim(coalesce(rv.vendedor,'''')))=''ANULADA''),false)';
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = 'invoice_term_recalculation_state';
  if definition is null then raise exception 'invoice_term_recalculation_state not found'; end if;
  updated := replace(definition, old_status,
    'invoice.operational_status = ''cancelled''');
  if updated <> definition then execute updated; end if;
end $$;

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
  if definition is null then raise exception 'enterprise_preview_bulk_invoice_rescheduling not found'; end if;
  updated := replace(definition,
    'coalesce(bool_or(upper(trim(coalesce(rv.vendedor,'''')))=''ANULADA''),false) cancelled',
    'f.operational_status = ''cancelled'' cancelled');
  if updated <> definition then execute updated; end if;
end $$;

do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = 'schedule_invoice_on_calendar';
  if definition is null then raise exception 'schedule_invoice_on_calendar not found'; end if;
  updated := replace(definition,
    'coalesce(bool_or(upper(trim(coalesce(rv.vendedor, ''''))) = ''ANULADA''), false)',
    'invoice.operational_status = ''cancelled''');
  if updated <> definition then execute updated; end if;
end $$;

notify pgrst, 'reload schema';
commit;

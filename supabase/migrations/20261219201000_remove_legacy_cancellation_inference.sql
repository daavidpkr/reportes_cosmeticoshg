begin;

-- Remove the remaining runtime decisions based on the historical seller
-- marker.  Legacy text may be validated at import boundaries, but it never
-- determines operational state or financial eligibility.
do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'enterprise_search_invoice_rows';
  if definition is null then raise exception 'enterprise_search_invoice_rows not found'; end if;
  updated := replace(definition,
    'when upper(trim(coalesce(row.vendedor, ''''))) = ''ANULADA'' then ''anulada''',
    'when invoice.operational_status = ''cancelled'' then ''anulada''');
  if updated <> definition then execute updated; end if;
end $$;

do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'sync_enterprise_reminder';
  if definition is null then raise exception 'sync_enterprise_reminder not found'; end if;
  updated := replace(definition,
    'bool_or(upper(trim(coalesce(rv.vendedor,'''')))=''ANULADA'')',
    'max(f.operational_status) = ''cancelled''');
  updated := replace(updated,
    'from public.reportes_ventas rv' || chr(10) ||
      '  where rv.organization_id=p_organization_id',
    'from public.reportes_ventas rv' || chr(10) ||
      '  join public.facturas_maestras f on f.organization_id=rv.organization_id and f.ref_fact=rv.ref_fact' || chr(10) ||
      '  where rv.organization_id=p_organization_id');
  if updated <> definition then execute updated; end if;
end $$;

do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'preview_enterprise_customer_term';
  if definition is null then raise exception 'preview_enterprise_customer_term not found'; end if;
  updated := replace(definition,
    'having not bool_or(upper(trim(coalesce(rv.vendedor,'''')))=''ANULADA'')',
    'having f.operational_status <> ''cancelled''');
  if updated <> definition then execute updated; end if;
end $$;

do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'list_same_day_payment_notification_invoices';
  if definition is null then raise exception 'list_same_day_payment_notification_invoices not found'; end if;
  updated := replace(definition,
    'bool_or(upper(trim(coalesce(rv.vendedor,'''')))=''ANULADA'') cancelled',
    'max(f.operational_status) = ''cancelled'' cancelled');
  updated := replace(updated,
    'from public.reportes_ventas rv' || chr(10) ||
      '    where nullif(trim(rv.ref_fact),'''') is not null',
    'from public.reportes_ventas rv' || chr(10) ||
      '    join public.facturas_maestras f on f.organization_id=rv.organization_id and f.ref_fact=rv.ref_fact' || chr(10) ||
      '    where nullif(trim(rv.ref_fact),'''') is not null');
  if updated <> definition then execute updated; end if;
end $$;

do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'list_pending_payment_calendar';
  if definition is null then raise exception 'list_pending_payment_calendar not found'; end if;
  updated := replace(definition,
    'bool_or(upper(trim(coalesce(rv.vendedor,''''))) = ''ANULADA'') as cancelled',
    'max(f.operational_status) = ''cancelled'' as cancelled');
  if updated <> definition then execute updated; end if;
end $$;

do $$
declare
  definition text;
  updated text;
begin
  select pg_get_functiondef(p.oid) into definition
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'record_calendar_payment';
  if definition is null then raise exception 'record_calendar_payment not found'; end if;
  updated := replace(definition,
    'and upper(trim(coalesce(rv.vendedor, ''''))) <> ''ANULADA''',
    'and invoice_ref = rv.ref_fact');
  if updated <> definition then execute updated; end if;
end $$;

notify pgrst, 'reload schema';
commit;

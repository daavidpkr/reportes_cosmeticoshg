-- Read-only remote contract audit. Execute with:
-- npx supabase db query --linked --file supabase/verification/verify_canonical_payment_contract.sql
do $$
declare
  expected_upsert constant text :=
    'p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text, p_payment_index integer, p_is_new boolean, p_expected_amount numeric, p_expected_receipt bigint, p_expected_comment text, p_expected_date date, p_expected_method text, p_expected_check_number text, p_new_amount numeric, p_new_receipt bigint, p_new_comment text, p_new_date date, p_new_method text, p_new_check_number text';
  expected_delete constant text :=
    'p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text, p_payment_index integer, p_expected_amount numeric, p_expected_receipt bigint, p_expected_comment text, p_expected_date date, p_expected_method text, p_expected_check_number text';
  actual integer;
begin
  if not exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'reportes_ventas' and column_name = 'numeros_cheque_abonos') then
    raise exception 'contract: reportes_ventas.numeros_cheque_abonos is missing';
  end if;
  if not exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'facturas_maestras' and column_name = 'venta') then
    raise exception 'contract: facturas_maestras.venta is missing';
  end if;
  if not exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'facturas_maestras' and column_name = 'operational_status') then
    raise exception 'contract: facturas_maestras.operational_status is missing';
  end if;
  if exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'reportes_ventas'
      and column_name in ('venta', 'operational_status')) then
    raise exception 'contract: prohibited invoice column exists on reportes_ventas';
  end if;

  select count(*) into actual from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'enterprise_upsert_report_payment'
    and pg_get_function_identity_arguments(p.oid) = expected_upsert;
  if actual <> 1 then raise exception 'contract: expected exactly one upsert RPC signature'; end if;

  select count(*) into actual from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'enterprise_delete_report_payment'
    and pg_get_function_identity_arguments(p.oid) = expected_delete;
  if actual <> 1 then raise exception 'contract: expected exactly one delete RPC signature'; end if;

  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('enterprise_upsert_report_payment', 'enterprise_delete_report_payment')
      and (not p.prosecdef or coalesce(array_to_string(p.proconfig, ','), '') not like '%search_path=""%'
        or has_function_privilege('public', p.oid, 'EXECUTE')
        or has_function_privilege('anon', p.oid, 'EXECUTE')
        or not has_function_privilege('authenticated', p.oid, 'EXECUTE'))) then
    raise exception 'contract: RPC security or permissions are invalid';
  end if;

  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and lower(pg_get_functiondef(p.oid)) like '%reportes_ventas.venta%') then
    raise exception 'contract: functional reportes_ventas.venta reference remains';
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and lower(pg_get_functiondef(p.oid)) like '%reportes_ventas.operational_status%') then
    raise exception 'contract: functional reportes_ventas.operational_status reference remains';
  end if;
end;
$$;

select 'canonical payment contract verified' as result;

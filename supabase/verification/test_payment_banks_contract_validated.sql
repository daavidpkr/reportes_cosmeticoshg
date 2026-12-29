-- Contrato de solo lectura (verificado en proyecto de pruebas).
do $$
declare
  column_count integer;
  bank_rpc_count integer;
  search_rpc_count integer;
  calendar_payment_count integer;
  constraint_count integer;
begin
  select count(*) into column_count
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'reportes_ventas'
    and column_name = 'bancos_emisores_abonos';
  if column_count <> 1 then
    raise exception 'missing reportes_ventas.bancos_emisores_abonos';
  end if;

  select count(*) into bank_rpc_count
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and (
      (p.proname = 'enterprise_upsert_report_payment' and pg_get_function_identity_arguments(p.oid) like '%p_expected_bank text, p_new_bank text')
      or (p.proname = 'enterprise_delete_report_payment' and pg_get_function_identity_arguments(p.oid) like '%p_expected_bank text')
      or (p.proname = 'enterprise_save_report_row' and pg_get_function_identity_arguments(p.oid) like '%p_payment_banks jsonb')
    );
  if bank_rpc_count <> 3 then
    raise exception 'canonical payment bank RPC contracts not found';
  end if;
  if not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'enterprise_upsert_report_payment'
      and pg_get_function_identity_arguments(p.oid) like '%p_expected_bank text, p_new_bank text'
  ) or not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'enterprise_delete_report_payment'
      and pg_get_function_identity_arguments(p.oid) like '%p_expected_bank text'
  ) or not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'enterprise_save_report_row'
      and pg_get_function_identity_arguments(p.oid) like '%p_payment_banks jsonb'
  ) then
    raise exception 'canonical bank parameters are missing';
  end if;

  select count(*) into search_rpc_count
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname in ('enterprise_search_invoice_rows',
                      'enterprise_search_calendar_invoice_rows')
    and pg_get_function_identity_arguments(p.oid) =
      'p_search text, p_offset integer, p_limit integer';
  if search_rpc_count <> 2 then
    raise exception 'search RPC contracts not found';
  end if;

  select count(*) into calendar_payment_count
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = 'record_calendar_payment'
    and pg_get_function_identity_arguments(p.oid) =
      'p_request_id uuid, p_reminder_id uuid, p_amount numeric, p_comment text, p_receipt_number bigint, p_payment_method text, p_check_number text, p_bank_id text, p_pay_in_full boolean';
  if calendar_payment_count <> 1 then
    raise exception 'calendar payment bank RPC contract not found';
  end if;

  select count(*) into constraint_count
  from pg_constraint
  where conrelid = 'public.reportes_ventas'::regclass
    and conname = 'reportes_ventas_payment_banks_check'
    and convalidated;
  if constraint_count <> 1 then
    raise exception 'payment bank constraint is absent or not validated';
  end if;

  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'enterprise_set_payment_banks'
  ) then
    raise exception 'independent payment bank RPC must not remain';
  end if;
end $$;

select table_name, column_name, data_type, udt_name
from information_schema.columns
where table_schema = 'public'
  and table_name = 'reportes_ventas'
  and column_name = 'bancos_emisores_abonos';

  select routine_name, routine_type
from information_schema.routines
where specific_schema = 'public'
  and routine_name in ('enterprise_upsert_report_payment',
                       'enterprise_delete_report_payment',
                       'enterprise_save_report_row',
                       'enterprise_search_invoice_rows',
                       'enterprise_search_calendar_invoice_rows')
order by routine_name;



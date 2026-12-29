-- Read-only verification for an authorized Supabase SQL session.
select column_name, data_type, udt_name
from information_schema.columns
where table_schema = 'public' and table_name = 'reportes_ventas'
  and column_name = 'bancos_emisores_abonos';

select p.proname, pg_get_function_identity_arguments(p.oid) as arguments,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_can_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('enterprise_search_invoice_rows',
                    'enterprise_search_calendar_invoice_rows',
                    'enterprise_upsert_report_payment',
                    'enterprise_delete_report_payment',
                    'enterprise_save_report_row',
                    'record_calendar_payment', 'get_invoice_detail');

select conname, convalidated, pg_get_constraintdef(oid) as definition
from pg_constraint
where conrelid = 'public.reportes_ventas'::regclass
  and conname in ('reportes_ventas_payment_banks_check',
                  'reportes_ventas_check_numbers_check');

select tgname, tgenabled, pg_get_triggerdef(oid) as definition
from pg_trigger
where tgrelid = 'public.reportes_ventas'::regclass
  and not tgisinternal
  and tgname = 'normalize_report_payment_metadata';

select count(*) filter (where cardinality(bancos_emisores_abonos) = jsonb_array_length(coalesce(abonos,'[]'::jsonb))) as aligned,
       count(*) filter (where bancos_emisores_abonos is null) as historical_or_empty,
       count(*) as total
from public.reportes_ventas;

select ref_fact, nro_fila, mes_reporte, bancos_emisores_abonos, metodos_pago_abonos,
       numeros_cheque_abonos
from public.reportes_ventas
where bancos_emisores_abonos is not null
order by mes_reporte desc, nro_fila desc
limit 25;

select count(*) as incompatible_bank_rows
from public.reportes_ventas rv
cross join lateral generate_subscripts(coalesce(rv.metodos_pago_abonos, '{}'::text[]), 1) s(i)
where rv.bancos_emisores_abonos[s.i] is not null
  and coalesce(rv.metodos_pago_abonos[s.i], '') <> 'cheque';

select count(*) as incompatible_check_rows
from public.reportes_ventas rv
cross join lateral generate_subscripts(coalesce(rv.metodos_pago_abonos, '{}'::text[]), 1) s(i)
where rv.numeros_cheque_abonos[s.i] is not null
  and coalesce(rv.metodos_pago_abonos[s.i], '') <> 'cheque';

-- Read-only contract checks for 20261228210000_payment_methods_constraint_hotfix.sql.
-- Run with an authorized database role after applying the migration.

select c.conname, pg_get_constraintdef(c.oid) as definition
from pg_constraint c
join pg_class t on t.oid = c.conrelid
join pg_namespace n on n.oid = t.relnamespace
where n.nspname = 'public'
  and t.relname = 'reportes_ventas'
  and c.conname = 'reportes_ventas_payment_methods_check';

select p.oid::regprocedure as signature,
       p.prosecdef,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_can_execute,
       pg_get_functiondef(p.oid) as definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('enterprise_upsert_report_payment',
                    'enterprise_delete_report_payment',
                    'enterprise_save_report_row',
                    'record_calendar_payment',
                    'get_invoice_detail')
order by p.proname, p.oid::regprocedure::text;

-- These expressions are the exact metadata contract and are safe to run on
-- any database because they do not access application rows or modify state.
select
  array_remove(array[null::text, 'efectivo'::text], null::text) <@
    array['transferencia', 'efectivo', 'cheque']::text[] as mixed_nulls_allowed,
  array_remove(array[null::text, null::text], null::text) <@
    array['transferencia', 'efectivo', 'cheque']::text[] as all_nulls_allowed,
  not (array['bitcoin'::text] <@
    array['transferencia', 'efectivo', 'cheque']::text[]) as invalid_method_rejected;

select
  count(*) filter (where metodos_pago_abonos is null
                        or (cardinality(metodos_pago_abonos) > 0
                            and cardinality(metodos_pago_abonos) =
                                jsonb_array_length(coalesce(abonos, '[]'::jsonb))
                            and cardinality(array_remove(metodos_pago_abonos, null::text)) = 0))
    as a_historical_global_null_method_rows,
  count(*) filter (where metodos_pago_abonos is not null
                        and cardinality(metodos_pago_abonos) =
                            jsonb_array_length(coalesce(abonos, '[]'::jsonb))
                        and array_position(metodos_pago_abonos, null::text) is not null
                        and cardinality(array_remove(metodos_pago_abonos, null::text)) > 0)
    as b_aligned_rows_with_some_null_methods,
  count(*) filter (where metodos_pago_abonos is not null
                        and cardinality(metodos_pago_abonos) <>
                            jsonb_array_length(coalesce(abonos, '[]'::jsonb)))
    as c_incompatible_method_cardinality_rows,
  count(*) filter (where metodos_pago_abonos is not null
                        and exists (select 1 from unnest(metodos_pago_abonos) method
                                    where method is not null
                                      and method not in ('transferencia','efectivo','cheque')))
    as d_rows_with_invalid_non_null_methods,
  count(*) filter (where jsonb_array_length(coalesce(comentarios_abonos, '[]'::jsonb)) > jsonb_array_length(coalesce(abonos, '[]'::jsonb))
                        or jsonb_array_length(coalesce(fechas_abonos, '[]'::jsonb)) > jsonb_array_length(coalesce(abonos, '[]'::jsonb))
                        or cardinality(coalesce(numeros_recibo, '{}'::bigint[])) > jsonb_array_length(coalesce(abonos, '[]'::jsonb))
                        or cardinality(coalesce(metodos_pago_abonos, '{}'::text[])) > jsonb_array_length(coalesce(abonos, '[]'::jsonb))
                        or cardinality(coalesce(numeros_cheque_abonos, '{}'::text[])) > jsonb_array_length(coalesce(abonos, '[]'::jsonb)))
    as e_rows_with_surplus_metadata
from public.reportes_ventas;

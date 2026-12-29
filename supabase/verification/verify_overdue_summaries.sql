-- Read-only overdue reconciliation diagnostic.
select p.proname,
       pg_get_function_identity_arguments(p.oid) as arguments,
       pg_get_function_result(p.oid) as result_type,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_can_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('list_enterprise_customer_summaries', 'list_customer_invoice_history')
order by p.proname;

select c.table_name, c.column_name, c.data_type, c.udt_name
from information_schema.columns c
where c.table_schema = 'public'
  and c.table_name in ('billing_customers', 'facturas_maestras', 'payment_reminders')
  and c.column_name in ('overdue_debt', 'overdue_balance', 'overdue_invoice_count',
                        'payment_date', 'active', 'operational_status')
order by c.table_name, c.ordinal_position;

-- Independent reference calculation: overdue means an active reminder date
-- before Ecuador today, a non-cancelled invoice, and a positive residual.
with invoice_balances as (
  select f.organization_id, f.ref_fact, f.venta,
    f.operational_status,
    greatest(f.venta - coalesce((
      select sum(value::numeric)
      from public.reportes_ventas rv
      cross join lateral jsonb_array_elements_text(coalesce(rv.abonos, '[]'::jsonb)) values(value)
      where rv.organization_id=f.organization_id and rv.ref_fact=f.ref_fact
    ), 0), 0) as balance,
    (select pr.payment_date
     from public.payment_reminders pr
     where pr.organization_id=f.organization_id and pr.factura_id=f.ref_fact and pr.active
     order by pr.updated_at desc, pr.id desc limit 1) as due_date
  from public.facturas_maestras f
), overdue as (
  select * from invoice_balances
  where operational_status <> 'cancelled'
    and balance > .005
    and due_date < timezone('America/Guayaquil', now())::date
)
select organization_id,
       count(*) as calculated_overdue_invoice_count,
       coalesce(sum(balance), 0) as calculated_overdue_balance
from overdue
group by organization_id
order by organization_id;

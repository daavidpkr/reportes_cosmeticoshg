begin;

-- Periods for the calendar selector. The CTE intentionally mirrors the
-- financial universe of list_pending_payment_calendar: current organization,
-- active reminders, non-cancelled invoices and a positive remaining balance.
create function public.list_pending_payment_calendar_months()
returns table(year integer, month integer)
language sql stable security definer set search_path = '' as $$
  with invoice_rows as (
    select rv.organization_id, rv.ref_fact,
      max(f.operational_status) = 'cancelled' as cancelled,
      coalesce(sum((select coalesce(sum(value::numeric), 0)
                    from jsonb_array_elements_text(
                      coalesce(rv.abonos, '[]'::jsonb)))), 0) as paid
    from public.reportes_ventas rv
    join public.facturas_maestras f
      on f.organization_id = rv.organization_id and f.ref_fact = rv.ref_fact
    where rv.organization_id = public.require_current_organization_id()
      and nullif(trim(rv.ref_fact), '') is not null
    group by rv.organization_id, rv.ref_fact
  )
  select extract(year from r.payment_date)::integer,
         extract(month from r.payment_date)::integer
  from public.payment_reminders r
  join public.facturas_maestras f
    on f.organization_id = r.organization_id and f.ref_fact = r.factura_id
  join invoice_rows ir
    on ir.organization_id = f.organization_id and ir.ref_fact = f.ref_fact
  where r.organization_id = public.require_current_organization_id()
    and r.active and not ir.cancelled
    and f.venta - ir.paid > 0.005
  group by extract(year from r.payment_date), extract(month from r.payment_date)
  order by 1 desc, 2 desc;
$$;

revoke all on function public.list_pending_payment_calendar_months() from public, anon;
grant execute on function public.list_pending_payment_calendar_months() to authenticated;

commit;

begin;

-- One invoice snapshot is shared by the historical aggregate and the monthly
-- report.  The invoice master owns the sale, date and operational status;
-- the latest operational row owns the payment array.  This deliberately does
-- not repair or write historical data.
create or replace function public.enterprise_invoice_financial_snapshot()
returns table (
  ref_fact text,
  invoice_date date,
  sale numeric,
  paid numeric,
  nail_polish integer,
  cancelled boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_organization_id uuid := public.require_current_organization_id();
begin
  return query
  select
    invoice.ref_fact,
    invoice.fecha::date,
    round(coalesce(invoice.venta, 0)::numeric, 2),
    round(coalesce((
      select sum(value::numeric)
      from jsonb_array_elements_text(coalesce(report.abonos, '[]'::jsonb)) value
    ), 0)::numeric, 2),
    coalesce(report.esmaltes, 0)::integer,
    invoice.operational_status = 'cancelled'
  from public.facturas_maestras invoice
  left join lateral (
    select rv.abonos, rv.esmaltes
    from public.reportes_ventas rv
    where rv.organization_id = v_organization_id
      and rv.ref_fact = invoice.ref_fact
    order by rv.mes_reporte desc, rv.nro_fila desc, rv.id desc
    limit 1
  ) report on true
  where invoice.organization_id = v_organization_id
    and trim(invoice.ref_fact) <> '';
end;
$$;

revoke all on function public.enterprise_invoice_financial_snapshot()
  from public, anon;
grant execute on function public.enterprise_invoice_financial_snapshot()
  to authenticated;

create or replace function public.enterprise_report_aggregates()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'historical_nail_polish',
      coalesce(sum(nail_polish) filter (where not cancelled), 0),
    'historical_sales',
      coalesce(round(sum(sale) filter (where not cancelled), 2), 0),
    'total_receivable',
      coalesce(round(sum(greatest(sale - paid, 0::numeric)) filter (
        where not cancelled and sale - paid > .005
      ), 2), 0)
  )
  from public.enterprise_invoice_financial_snapshot();
$$;

revoke all on function public.enterprise_report_aggregates() from public, anon;
grant execute on function public.enterprise_report_aggregates()
  to authenticated, service_role;

create or replace function public.enterprise_monthly_report_aggregates()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with snapshot as (
    select * from public.enterprise_invoice_financial_snapshot()
  ),
  month_keys as (
    select rm.anio::integer as year, rm.mes::integer as month
    from public.reportes_mensuales rm
    where rm.organization_id = public.require_current_organization_id()
    union
    select extract(year from invoice_date)::integer,
           extract(month from invoice_date)::integer
    from snapshot
    where invoice_date is not null
  ),
  monthly as (
    select
      extract(year from invoice_date)::integer as year,
      extract(month from invoice_date)::integer as month,
      round(sum(sale) filter (where not cancelled), 2) as sales,
      round(sum(greatest(sale - paid, 0::numeric)) filter (
        where not cancelled and sale - paid > .005
      ), 2) as receivable
    from snapshot
    where invoice_date is not null
    group by 1, 2
  )
  select jsonb_build_object(
    'total_sales', coalesce(round(sum(sale) filter (where not cancelled), 2), 0),
    'total_receivable', coalesce(round(sum(greatest(sale - paid, 0::numeric))
      filter (where not cancelled and sale - paid > .005), 2), 0),
    'invoice_count', count(*) filter (where not cancelled),
    'months', coalesce((
      select jsonb_agg(jsonb_build_object(
        'year', keys.year,
        'month', keys.month,
        'sales', coalesce(monthly.sales, 0),
        'receivable', coalesce(monthly.receivable, 0)
      ) order by keys.year, keys.month)
      from month_keys keys
      left join monthly using (year, month)
    ), '[]'::jsonb)
  )
  from snapshot;
$$;

revoke all on function public.enterprise_monthly_report_aggregates()
  from public, anon;
grant execute on function public.enterprise_monthly_report_aggregates()
  to authenticated;

notify pgrst, 'reload schema';
commit;

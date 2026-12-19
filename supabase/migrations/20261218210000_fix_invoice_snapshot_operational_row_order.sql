begin;

-- mes_reporte is a display label (for example, "Enero 2026"), not a
-- chronological key.  Use the canonical monthly report when available and
-- retain a parsed-label fallback for legacy rows that have no matching
-- reportes_mensuales row.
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
    cross join lateral (
      select
        nullif(substring(trim(rv.mes_reporte) from '[0-9]{4}$'), '')::integer
          as fallback_year,
        case lower(split_part(trim(rv.mes_reporte), ' ', 1))
          when 'enero' then 1
          when 'febrero' then 2
          when 'marzo' then 3
          when 'abril' then 4
          when 'mayo' then 5
          when 'junio' then 6
          when 'julio' then 7
          when 'agosto' then 8
          when 'septiembre' then 9
          when 'octubre' then 10
          when 'noviembre' then 11
          when 'diciembre' then 12
        end as fallback_month
    ) period
    left join public.reportes_mensuales rm
      on rm.organization_id = rv.organization_id
      and rm.anio::integer = period.fallback_year
      and rm.mes::integer = period.fallback_month
    where rv.organization_id = v_organization_id
      and rv.ref_fact = invoice.ref_fact
    order by
      case
        when rm.anio is not null then rm.anio::integer
        when period.fallback_year >= 2000
          and period.fallback_month is not null then period.fallback_year
      end desc nulls last,
      case
        when rm.mes is not null then rm.mes::integer
        when period.fallback_year >= 2000
          and period.fallback_month is not null then period.fallback_month
      end desc nulls last,
      rv.nro_fila desc,
      rv.id desc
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

notify pgrst, 'reload schema';
commit;

-- Read-only audit: legacy monthly rows versus the canonical invoice snapshot.
begin;

create temp table financial_reconciliation_audit on commit drop as
with
masters as (
  select ref_fact, fecha::date as invoice_date,
         round(coalesce(venta, 0)::numeric, 2) as sale,
         operational_status
  from public.facturas_maestras
  where trim(ref_fact) <> ''
),
rows as (
  select rv.ref_fact, trim(rv.mes_reporte) as report_label, rv.nro_fila, rv.id,
         round(coalesce((select sum(value::numeric)
           from jsonb_array_elements_text(coalesce(rv.abonos, '[]'::jsonb)) value
         ), 0)::numeric, 2) as paid
  from public.reportes_ventas rv
  where trim(rv.ref_fact) <> ''
),
legacy as (
  select r.ref_fact,
         nullif(substring(r.report_label from '[0-9]{4}$'), '')::int as year,
         case lower(split_part(r.report_label, ' ', 1))
           when 'enero' then 1 when 'febrero' then 2 when 'marzo' then 3
           when 'abril' then 4 when 'mayo' then 5 when 'junio' then 6
           when 'julio' then 7 when 'agosto' then 8 when 'septiembre' then 9
           when 'octubre' then 10 when 'noviembre' then 11 when 'diciembre' then 12
         end as month,
         count(*) as legacy_rows, round(sum(m.sale), 2) as legacy_sales,
         round(sum(r.paid), 2) as legacy_paid,
         bool_or(m.operational_status = 'cancelled') as legacy_cancelled
  from rows r join masters m using (ref_fact)
  group by r.ref_fact, r.report_label
),
canonical as (
  select ref_fact, extract(year from invoice_date)::int as year,
         extract(month from invoice_date)::int as month, sale, paid,
         operational_status = 'cancelled' as cancelled
  from (
    select m.ref_fact, m.invoice_date, m.sale, m.operational_status,
           r.paid,
           row_number() over (
             partition by m.ref_fact
             order by r.year desc nulls last, r.month desc nulls last,
                      r.nro_fila desc nulls last, r.id desc nulls last
           ) as selected_rank
    from (
      select ref_fact, fecha::date as invoice_date,
             round(coalesce(venta, 0)::numeric, 2) as sale,
             operational_status
      from public.facturas_maestras
      where trim(ref_fact) <> ''
    ) m
    left join (
      select r.ref_fact, r.nro_fila, r.id, r.paid,
             nullif(substring(r.report_label from '[0-9]{4}$'), '')::int as year,
             case lower(split_part(r.report_label, ' ', 1))
               when 'enero' then 1 when 'febrero' then 2 when 'marzo' then 3
               when 'abril' then 4 when 'mayo' then 5 when 'junio' then 6
               when 'julio' then 7 when 'agosto' then 8 when 'septiembre' then 9
               when 'octubre' then 10 when 'noviembre' then 11 when 'diciembre' then 12
             end as month
      from rows r
    ) r using (ref_fact)
  ) selected
  where selected_rank = 1
),
comparison as (
  select coalesce(l.ref_fact, c.ref_fact) as ref_fact,
         coalesce(l.year, c.year) as year, coalesce(l.month, c.month) as month,
         coalesce(l.legacy_rows, 0) as legacy_rows,
         coalesce(l.legacy_sales, 0) as legacy_sales,
         coalesce(l.legacy_paid, 0) as legacy_paid,
         coalesce(c.sale, 0) as canonical_sales,
         coalesce(c.paid, 0) as canonical_paid,
         coalesce(l.legacy_cancelled, false) as legacy_cancelled,
         coalesce(c.cancelled, false) as canonical_cancelled,
         round(coalesce(l.legacy_sales, 0)
           - case when coalesce(c.cancelled, false) then 0
                  else coalesce(c.sale, 0) end, 2) as delta
  from legacy l full join canonical c using (ref_fact, year, month)
)
select * from comparison;

select * from financial_reconciliation_audit
where delta <> 0 or legacy_rows <> 1 or legacy_cancelled or canonical_cancelled
order by year, month, ref_fact;

select round(sum(canonical_sales) filter (where not canonical_cancelled), 2)
    as canonical_sales,
  round(sum(legacy_sales) filter (where not legacy_cancelled), 2) as legacy_sales,
  round(sum(delta) filter (where not canonical_cancelled), 2) as delta,
  count(*) filter (where canonical_cancelled) as cancelled_invoices,
  sum(legacy_rows) filter (where legacy_cancelled) as cancelled_rows
from financial_reconciliation_audit;

select year, month,
  round(sum(canonical_sales) filter (where not canonical_cancelled), 2)
    as canonical_sales,
  round(sum(legacy_sales) filter (where not legacy_cancelled), 2)
    as legacy_sales,
  round(sum(delta) filter (where not canonical_cancelled), 2) as delta
from financial_reconciliation_audit
group by year, month
order by year, month;

rollback;

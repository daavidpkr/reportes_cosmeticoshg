begin;

-- Transactional regression coverage for the period ordering used by
-- enterprise_invoice_financial_snapshot().  This is intentionally data-free:
-- it exercises the canonical-month join and the legacy-label fallback without
-- changing production tables.
create temp table snapshot_order_cases (
  invoice_ref text not null,
  row_id integer not null,
  mes_reporte text not null,
  nro_fila integer not null,
  id bigint not null
) on commit drop;

create temp table canonical_months (
  mes_reporte text primary key,
  anio integer not null,
  mes integer not null
) on commit drop;

insert into canonical_months values ('Septiembre 2026', 2026, 9);

insert into snapshot_order_cases values
  ('sep-oct', 1, ' septiembre   2026 ', 1, 1),
  ('sep-oct', 2, 'OCTUBRE 2026', 1, 2),
  ('dec-jan', 3, 'Diciembre 2025', 1, 3),
  ('dec-jan', 4, '  ENERO    2026  ', 1, 4),
  ('nov-dec', 5, 'Noviembre 2026', 1, 5),
  ('nov-dec', 6, 'Diciembre 2026', 1, 6),
  ('canonical-invalid', 7, 'Septiembre 2026', 1, 7),
  ('canonical-invalid', 8, 'Foo 9999', 999, 8),
  ('same-period', 9, 'Octubre 2026', 5, 10),
  ('same-period', 10, 'Octubre 2026', 6, 9),
  ('same-period', 11, 'Octubre 2026', 6, 11),
  ('invalid-valid', 12, 'NoEsMes 9999', 999, 12),
  ('invalid-valid', 13, 'Octubre 2026', 1, 13);

create temp table ranked_snapshot_order on commit drop as
with parsed as (
  select c.*,
    nullif(substring(trim(c.mes_reporte) from '[0-9]{4}$'), '')::integer
      as fallback_year,
    case lower(split_part(trim(c.mes_reporte), ' ', 1))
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
  from snapshot_order_cases c
), keyed as (
  select p.*,
    case when cm.anio is not null then cm.anio
      when p.fallback_year >= 2000 and p.fallback_month is not null
        then p.fallback_year end as period_year,
    case when cm.mes is not null then cm.mes
      when p.fallback_year >= 2000 and p.fallback_month is not null
        then p.fallback_month end as period_month
  from parsed p
  left join canonical_months cm on cm.mes_reporte = trim(p.mes_reporte)
)
select *, row_number() over (
  partition by invoice_ref
  order by period_year desc nulls last, period_month desc nulls last,
    nro_fila desc, id desc
) as selected_rank
from keyed;

do $$
declare
  month_count integer;
begin
  select count(*) into month_count
  from (values
    ('ENERO   2026'), (' febrero  2026 '), ('MARZO 2026'),
    ('abril    2026'), ('MAYO 2026'), ('junio 2026'),
    ('JULIO 2026'), ('agosto 2026'), ('SEPTIEMBRE 2026'),
    ('octubre 2026'), ('NOVIEMBRE 2026'), ('diciembre 2026')
  ) months(label)
  where case lower(split_part(trim(label), ' ', 1))
    when 'enero' then 1 when 'febrero' then 2 when 'marzo' then 3
    when 'abril' then 4 when 'mayo' then 5 when 'junio' then 6
    when 'julio' then 7 when 'agosto' then 8 when 'septiembre' then 9
    when 'octubre' then 10 when 'noviembre' then 11 when 'diciembre' then 12
  end is not null;
  if month_count <> 12 then
    raise exception 'Spanish month fallback recognized % of 12 months', month_count;
  end if;
end $$;

do $$
declare
  expected integer[] := array[7, 4, 13, 6, 11, 2];
  actual integer[];
begin
  select array_agg(row_id order by invoice_ref)
    into actual
  from ranked_snapshot_order
  where selected_rank = 1;
  if actual <> expected then
    raise exception 'unexpected latest operational rows: expected %, got %', expected, actual;
  end if;
end $$;

do $$
begin
  if exists (
    select 1 from ranked_snapshot_order
    where invoice_ref = 'invalid-valid' and row_id = 12 and selected_rank = 1
  ) then
    raise exception 'invalid fallback period outranked a valid period';
  end if;
  if not exists (
    select 1 from ranked_snapshot_order
    where invoice_ref = 'canonical-invalid' and row_id = 7 and selected_rank = 1
  ) then
    raise exception 'canonical period did not outrank invalid fallback';
  end if;
end $$;

rollback;

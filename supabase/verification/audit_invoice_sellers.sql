-- Read-only production audit. Do not run an UPDATE from this file.
-- Rows with no import evidence must be reported for manual correction.
with seller_catalog as (
  select organization_id, upper(trim(codigo)) as codigo
  from public.vendedores
  where nullif(trim(codigo), '') is not null
), suspicious as (
  select r.organization_id, r.mes_reporte, r.nro_fila, r.ref_fact,
         r.vendedor,
         case
           when nullif(trim(r.vendedor), '') is null then 'empty'
           when upper(trim(r.vendedor)) in
             ('ESCOG', 'ESCOGER', 'SELECCIONAR', 'VENDEDOR OBLIGATORIO')
             then 'placeholder'
           when c.codigo is null then 'invalid_code_or_legacy_label'
           else 'valid'
         end as finding
  from public.reportes_ventas r
  left join seller_catalog c
    on c.organization_id = r.organization_id
   and c.codigo = upper(trim(r.vendedor))
  where nullif(trim(r.vendedor), '') is null
     or upper(trim(r.vendedor)) in
       ('ESCOG', 'ESCOGER', 'SELECCIONAR', 'VENDEDOR OBLIGATORIO')
     or c.codigo is null
)
select * from suspicious order by organization_id, mes_reporte, nro_fila;

-- Required spot check. It must be reviewed even if it is not suspicious.
select organization_id, mes_reporte, nro_fila, ref_fact, vendedor
from public.reportes_ventas
where trim(ref_fact) = '903';

-- Import requests keep aggregate results, not a seller per-reference proof.
-- This explicitly documents whether safe automatic repair evidence exists.
select r.organization_id, r.request_id, r.action, r.result, r.created_at
from public.enterprise_requests r
where r.action = 'import_monthly_invoices'
order by r.created_at desc;

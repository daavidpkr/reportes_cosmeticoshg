begin;

-- Rebuild the two search contracts so payment metadata is returned by the
-- canonical query and pagination is globally newest-invoice-first.
drop function if exists public.enterprise_search_invoice_rows(text, integer, integer);
drop function if exists public.enterprise_search_calendar_invoice_rows(text, integer, integer);

create function public.enterprise_search_invoice_rows(
  p_search text default '', p_offset integer default 0, p_limit integer default 50
) returns table (
  mes_reporte text, nro_fila integer, ref_fact text, cliente text,
  nombre_comercial text, fecha date, nro_fact text, vendedor text,
  esmaltes integer, venta numeric, abonos jsonb, numeros_recibo bigint[],
  comentarios_abonos jsonb, metodos_pago_abonos text[],
  numeros_cheque_abonos text[], bancos_emisores_abonos text[],
  plazo_pago_dias integer, fecha_programada date, estado text
) language sql stable security definer set search_path = '' as $$
  select row.mes_reporte, row.nro_fila, invoice.ref_fact, invoice.cliente,
    invoice.nombre_comercial, invoice.fecha, invoice.nro_fact, row.vendedor,
    row.esmaltes, invoice.venta, coalesce(row.abonos, '[]'::jsonb),
    coalesce(row.numeros_recibo, '{}'::bigint[]),
    coalesce(row.comentarios_abonos, '[]'::jsonb),
    coalesce(row.metodos_pago_abonos, '{}'::text[]),
    coalesce(row.numeros_cheque_abonos, '{}'::text[]),
    coalesce(row.bancos_emisores_abonos, '{}'::text[]),
    terms.payment_term_days, reminder.payment_date,
    case when invoice.operational_status = 'cancelled' then 'anulada'
         when invoice.venta - payments.total <= .005 then 'pagada'
         else 'pendiente' end
  from public.reportes_ventas row
  join public.facturas_maestras invoice on invoice.organization_id = row.organization_id
    and invoice.ref_fact = row.ref_fact
  left join lateral (
    select customer.payment_term_days from public.invoice_payment_terms term
    join public.billing_customers customer on customer.id = term.customer_id
      and customer.organization_id = term.organization_id
    where term.organization_id = row.organization_id and term.factura_id = row.ref_fact and term.active
    order by term.updated_at desc limit 1
  ) terms on true
  left join lateral (
    select item.payment_date from public.payment_reminders item
    where item.organization_id = row.organization_id and item.factura_id = row.ref_fact and item.active
    order by item.updated_at desc, item.id desc limit 1
  ) reminder on true
  cross join lateral (select coalesce(sum(value::numeric), 0) as total
    from jsonb_array_elements_text(coalesce(row.abonos, '[]'::jsonb))) payments
  where row.organization_id = public.require_current_organization_id()
    and (trim(coalesce(p_search, '')) = '' or invoice.ref_fact ilike '%'||trim(p_search)||'%'
      or invoice.nro_fact ilike '%'||trim(p_search)||'%' or invoice.cliente ilike '%'||trim(p_search)||'%'
      or invoice.nombre_comercial ilike '%'||trim(p_search)||'%')
  order by invoice.fecha desc nulls last,
    length(nullif(regexp_replace(coalesce(invoice.nro_fact,''), '[^0-9]', '', 'g'), '')) desc nulls last,
    lpad(nullif(regexp_replace(coalesce(invoice.nro_fact,''), '[^0-9]', '', 'g'), ''), 30, '0') desc nulls last,
    length(nullif(regexp_replace(coalesce(invoice.nro_fact,''), '[^0-9]', '', 'g'), '')) desc nulls last,
    lpad(nullif(regexp_replace(coalesce(invoice.nro_fact,''), '[^0-9]', '', 'g'), ''), 30, '0') desc nulls last,
    invoice.ref_fact desc, row.mes_reporte desc, row.nro_fila desc
  offset greatest(coalesce(p_offset,0),0) limit least(greatest(coalesce(p_limit,50),1),50);
$$;

create function public.enterprise_search_calendar_invoice_rows(
  p_search text default '', p_offset integer default 0, p_limit integer default 50
) returns table (
  mes_reporte text, nro_fila integer, ref_fact text, cliente text,
  nombre_comercial text, fecha date, nro_fact text, vendedor text,
  esmaltes integer, venta numeric, abonos jsonb, numeros_recibo bigint[],
  comentarios_abonos jsonb, metodos_pago_abonos text[],
  numeros_cheque_abonos text[], bancos_emisores_abonos text[],
  plazo_pago_dias integer, fecha_programada date, estado text
)
language sql stable security definer set search_path = '' as $$
  select row.mes_reporte, row.nro_fila, invoice.ref_fact, invoice.cliente,
    invoice.nombre_comercial, invoice.fecha, invoice.nro_fact, row.vendedor,
    row.esmaltes, invoice.venta, coalesce(row.abonos, '[]'::jsonb),
    coalesce(row.numeros_recibo, '{}'::bigint[]),
    coalesce(row.comentarios_abonos, '[]'::jsonb),
    coalesce(row.metodos_pago_abonos, '{}'::text[]),
    coalesce(row.numeros_cheque_abonos, '{}'::text[]),
    coalesce(row.bancos_emisores_abonos, '{}'::text[]),
    terms.payment_term_days, reminder.payment_date, 'pendiente'
  from public.reportes_ventas row
  join public.facturas_maestras invoice on invoice.organization_id = row.organization_id
    and invoice.ref_fact = row.ref_fact
  left join lateral (
    select customer.payment_term_days from public.invoice_payment_terms term
    join public.billing_customers customer on customer.id = term.customer_id
      and customer.organization_id = term.organization_id
    where term.organization_id = row.organization_id and term.factura_id = row.ref_fact and term.active
    order by term.updated_at desc limit 1
  ) terms on true
  left join lateral (
    select item.payment_date from public.payment_reminders item
    where item.organization_id = row.organization_id and item.factura_id = row.ref_fact and item.active
    order by item.updated_at desc, item.id desc limit 1
  ) reminder on true
  cross join lateral (select coalesce(sum(value::numeric), 0) as total
    from jsonb_array_elements_text(coalesce(row.abonos, '[]'::jsonb))) payments
  where row.organization_id = public.require_current_organization_id()
    and invoice.operational_status <> 'cancelled'
    and invoice.venta - payments.total > .005
    and reminder.payment_date is not null
    and (trim(coalesce(p_search, '')) = '' or invoice.ref_fact ilike '%'||trim(p_search)||'%'
      or invoice.nro_fact ilike '%'||trim(p_search)||'%' or invoice.cliente ilike '%'||trim(p_search)||'%'
      or invoice.nombre_comercial ilike '%'||trim(p_search)||'%')
  order by reminder.payment_date, invoice.fecha desc nulls last,
    invoice.ref_fact desc, row.mes_reporte desc, row.nro_fila desc
  offset greatest(coalesce(p_offset,0),0) limit least(greatest(coalesce(p_limit,50),1),50)
$$;

revoke all on function public.enterprise_search_invoice_rows(text,integer,integer),
  public.enterprise_search_calendar_invoice_rows(text,integer,integer) from public, anon;
grant execute on function public.enterprise_search_invoice_rows(text,integer,integer),
  public.enterprise_search_calendar_invoice_rows(text,integer,integer) to authenticated;
notify pgrst, 'reload schema';

commit;

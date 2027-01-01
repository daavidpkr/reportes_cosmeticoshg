begin;

-- Expose the persisted cheque dates through the same canonical invoice-detail
-- contract used by PNG hydration. Dates are civil PostgreSQL dates; no UTC
-- conversion is performed here.
create or replace function public.get_invoice_detail(p_ref_fact text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare org uuid := public.require_current_organization_id(); result jsonb;
begin
  if nullif(trim(p_ref_fact), '') is null then raise exception 'invalid invoice reference'; end if;
  select jsonb_build_object(
    'reference', invoice.ref_fact,
    'invoice_number', coalesce(nullif(invoice.nro_fact, ''), invoice.ref_fact),
    'invoice_date', invoice.fecha, 'cliente', coalesce(invoice.cliente, ''),
    'commercial_name', coalesce(invoice.nombre_comercial, ''), 'sale', invoice.venta,
    'report_month', coalesce(report.mes_reporte, ''), 'row_number', coalesce(report.nro_fila, 0),
    'seller', coalesce(report.vendedor, ''), 'operational_status', invoice.operational_status,
    'original_xml_status', invoice.original_xml_status,
    'cancellation_method', invoice.cancellation_method,
    'cancellation_confirmed_at', invoice.cancellation_confirmed_at,
    'credit_note_number', invoice.credit_note_number,
    'cancellation_comment', invoice.cancellation_comment,
    'nail_polish', coalesce(report.esmaltes, 0), 'abonos', coalesce(report.abonos, '[]'::jsonb),
    'payment_receipts', coalesce(to_jsonb(report.numeros_recibo), '[]'::jsonb),
    'payment_comments', coalesce(report.comentarios_abonos, '[]'::jsonb),
    'payment_dates', coalesce(report.fechas_abonos, '[]'::jsonb),
    'payment_methods', coalesce(to_jsonb(report.metodos_pago_abonos), 'null'::jsonb),
    'check_numbers', coalesce(to_jsonb(report.numeros_cheque_abonos), 'null'::jsonb),
    'payment_banks', coalesce(to_jsonb(report.bancos_emisores_abonos), 'null'::jsonb),
    'check_dates', coalesce(report.fechas_cheque_abonos, '[]'::jsonb),
    'payment_term_days', customer.payment_term_days,
    'scheduled_date', case when invoice.operational_status = 'cancelled' then null else reminder.payment_date end,
    'next_collection_date', case when invoice.operational_status = 'cancelled' or invoice.venta - payment.total <= .005 then null else reminder.payment_date end,
    'schedule_source', case when invoice.operational_status = 'cancelled' then null else reminder.date_source end,
    'overdue', coalesce(invoice.operational_status <> 'cancelled' and invoice.venta - payment.total > .005
      and reminder.payment_date < timezone('America/Guayaquil', now())::date, false)
  ) into result
  from public.facturas_maestras invoice
  left join lateral (select rv.* from public.reportes_ventas rv
    where rv.organization_id=org and rv.ref_fact=invoice.ref_fact
    order by rv.mes_reporte desc, rv.nro_fila desc, rv.id desc limit 1) report on true
  left join lateral (select bc.payment_term_days from public.invoice_payment_terms term
    join public.billing_customers bc on bc.organization_id=term.organization_id and bc.id=term.customer_id
    where term.organization_id=org and term.factura_id=invoice.ref_fact and term.active
    order by term.updated_at desc limit 1) customer on true
  left join lateral (select pr.payment_date, pr.date_source from public.payment_reminders pr
    where pr.organization_id=org and pr.factura_id=invoice.ref_fact and pr.active
    order by pr.updated_at desc, pr.id desc limit 1) reminder on true
  cross join lateral (select coalesce(sum(value::numeric),0) total
    from jsonb_array_elements_text(coalesce(report.abonos,'[]'::jsonb)) value) payment
  where invoice.organization_id=org and invoice.ref_fact=trim(p_ref_fact);
  return result;
end; $$;

revoke all on function public.get_invoice_detail(text) from public, anon;
grant execute on function public.get_invoice_detail(text) to authenticated;
notify pgrst, 'reload schema';
commit;

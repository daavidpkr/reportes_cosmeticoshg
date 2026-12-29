begin;

-- Incremental follow-up to 20261228200000. The historical migration remains
-- immutable because it is already applied in production.
create or replace function public.list_customer_invoice_history(
  p_customer_id uuid,
  p_offset integer default 0,
  p_limit integer default 25,
  p_status text default 'all',
  p_search text default '',
  p_sort text default 'recent'
) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  customer public.billing_customers%rowtype;
  result jsonb;
begin
  if p_offset < 0 or p_limit < 1 or p_limit > 50 then
    raise exception 'invalid pagination';
  end if;
  if p_status not in ('all','pending','paid','overdue','cancelled')
     or p_sort not in ('recent','oldest','sale','balance') then
    raise exception 'invalid filter';
  end if;

  select * into customer
  from public.billing_customers c
  where c.id = p_customer_id and c.organization_id = org;
  if not found then raise exception 'enterprise customer not found'; end if;

  with invoice_base as (
    select f.ref_fact as reference,
      coalesce(nullif(f.nro_fact, ''), f.ref_fact) as invoice_number,
      f.fecha as invoice_date, f.venta as sale,
      coalesce(report.seller, '') as seller,
      coalesce(report.report_month, '') as report_month,
      coalesce(report.paid, 0) as paid,
      f.operational_status as operational_status,
      f.operational_status = 'cancelled' as cancelled,
      case when f.operational_status = 'cancelled' then 0
        else greatest(f.venta - coalesce(report.paid, 0), 0) end as balance,
      reminder.payment_date as reminder_date,
      coalesce(reminder.calendar_comment, '') as calendar_comment,
      reminder.date_source as schedule_source,
      coalesce(payment.payments, '[]'::jsonb) as payments
    from public.invoice_payment_terms terms
    join public.facturas_maestras f
      on f.organization_id = terms.organization_id
     and f.ref_fact = terms.factura_id
    left join lateral (
      select max(rv.vendedor) as seller, max(rv.mes_reporte) as report_month,
        coalesce(sum((select coalesce(sum(value::numeric), 0)
          from jsonb_array_elements_text(case when jsonb_typeof(rv.abonos) = 'array'
            then rv.abonos else '[]'::jsonb end) value)), 0) as paid
      from public.reportes_ventas rv
      where rv.organization_id = org and rv.ref_fact = f.ref_fact
    ) report on true
    left join lateral (
      select jsonb_agg(jsonb_build_object(
        'amount', payment_item.value::numeric,
        'receipt', rv.numeros_recibo[payment_item.ordinality::integer],
        'comment', case when jsonb_typeof(rv.comentarios_abonos) = 'array'
          then rv.comentarios_abonos ->> (payment_item.ordinality - 1)::integer else null end,
        'date', case when jsonb_typeof(rv.fechas_abonos) = 'array'
          then rv.fechas_abonos -> (payment_item.ordinality - 1)::integer else null end,
        'method', rv.metodos_pago_abonos[payment_item.ordinality::integer],
        'check_number', rv.numeros_cheque_abonos[payment_item.ordinality::integer],
        'bank_id', rv.bancos_emisores_abonos[payment_item.ordinality::integer]
      ) order by rv.id, payment_item.ordinality) as payments
      from public.reportes_ventas rv
      cross join lateral jsonb_array_elements_text(
        case when jsonb_typeof(rv.abonos) = 'array'
          then rv.abonos else '[]'::jsonb end
      ) with ordinality payment_item(value, ordinality)
      where rv.organization_id = org and rv.ref_fact = f.ref_fact
    ) payment on true
    left join lateral (
      select pr.payment_date, pr.calendar_comment, pr.date_source
      from public.payment_reminders pr
      where pr.organization_id = org and pr.factura_id = f.ref_fact and pr.active
      order by pr.updated_at desc, pr.id desc limit 1
    ) reminder on true
    where terms.organization_id = org and terms.customer_id = customer.id and terms.active
  ), invoice_data as (
    select invoice_base.*,
      coalesce(not cancelled and balance > .005 and reminder_date is not null
        and reminder_date < timezone('America/Guayaquil', now())::date, false) as overdue
    from invoice_base
  ), filtered as (
    select * from invoice_data
    where (trim(coalesce(p_search, '')) = ''
      or reference ilike '%' || trim(p_search) || '%'
      or invoice_number ilike '%' || trim(p_search) || '%'
      or seller ilike '%' || trim(p_search) || '%')
      and case p_status
        when 'pending' then not cancelled and balance > .005
        when 'paid' then not cancelled and balance <= .005
        when 'overdue' then overdue
        when 'cancelled' then cancelled
        else true end
  ), page as (
    select ordered.*, row_number() over () as page_order
    from (
      select * from filtered
      order by case when p_sort = 'oldest' then invoice_date end asc,
        case when p_sort = 'sale' then sale end desc,
        case when p_sort = 'balance' then balance end desc,
        case when p_sort = 'recent' then invoice_date end desc,
        length(nullif(regexp_replace(coalesce(invoice_number, ''), '[^0-9]', '', 'g'), '')) desc nulls last,
        lpad(nullif(regexp_replace(coalesce(invoice_number, ''), '[^0-9]', '', 'g'), ''), 30, '0') desc nulls last,
        reference desc
      offset p_offset limit p_limit
    ) ordered
  )
  select jsonb_build_object(
    'summary', (select jsonb_build_object(
      'total_sales', coalesce(sum(sale) filter (where not cancelled), 0),
      'total_paid', coalesce(sum(paid) filter (where not cancelled), 0),
      'balance', coalesce(sum(balance) filter (where not cancelled), 0),
      'total_invoices', count(*),
      'paid_invoices', count(*) filter (where not cancelled and balance <= .005),
      'pending_invoices', count(*) filter (where not cancelled and balance > .005),
      'partial_invoices', count(*) filter (where not cancelled and paid > .005 and balance > .005),
      'overdue_invoices', count(*) filter (where overdue),
      'overdue_balance', coalesce(sum(balance) filter (where overdue), 0),
      'cancelled_invoices', count(*) filter (where cancelled),
      'last_purchase', max(invoice_date) filter (where not cancelled),
      'next_payment', min(reminder_date) filter (where not cancelled and balance > .005)
    ) from invoice_data),
    'filtered_count', (select count(*) from filtered),
    'invoices', coalesce((select jsonb_agg(jsonb_build_object(
      'reference', reference, 'invoice_number', invoice_number,
      'invoice_date', invoice_date, 'seller', seller, 'report_month', report_month,
      'sale', sale, 'paid', paid, 'balance', balance,
      'operational_status', operational_status, 'cancelled', cancelled,
      'overdue', overdue, 'reminder_date', reminder_date,
      'calendar_comment', calendar_comment, 'schedule_source', schedule_source,
      'payments', payments) order by page_order) from page), '[]'::jsonb)
  ) into result;
  return result;
end $$;

revoke all on function public.list_customer_invoice_history(uuid,integer,integer,text,text,text)
  from public, anon;
grant execute on function public.list_customer_invoice_history(uuid,integer,integer,text,text,text)
  to authenticated;

notify pgrst, 'reload schema';

commit;

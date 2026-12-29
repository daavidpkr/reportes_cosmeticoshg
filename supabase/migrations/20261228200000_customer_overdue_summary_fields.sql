begin;

-- Add grouped overdue balances to the existing customer summary contract.
-- This migration changes only two SECURITY DEFINER read RPCs. It does not
-- alter tables, rows, RLS, roles, authentication, or payment rules.
--
-- Rollback: restore the definitions from
-- 20261209120000_separate_invoice_cancellation_state.sql and
-- 20260906120000_restore_customer_history_and_merge_gety.sql, preserving the
-- operational_status cancellation predicate from the latest scheduling fix.
--
-- Calendar contract: only the latest active reminder is effective. Historical
-- or inactive reminders must never make an invoice overdue or supply its next
-- collection date. Both RPCs below deliberately use the same lookup rule and
-- overdue predicate.

create or replace function public.list_enterprise_customer_summaries()
returns setof jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', c.id,
    'name', c.name,
    'commercial_name', c.commercial_name,
    'payment_term_days', c.payment_term_days,
    'configuration_active', c.configuration_active,
    'invoice_count', coalesce(x.invoice_count, 0),
    'debt', coalesce(x.debt, 0),
    'overdue_debt', coalesce(x.overdue_debt, 0),
    'overdue_invoice_count', coalesce(x.overdue_invoice_count, 0),
    'pending_invoice_count', coalesce(x.pending_invoice_count, 0),
    'next_collection_date', x.next_collection_date,
    'overdue', coalesce(x.overdue, false)
  )
  from public.billing_customers c
  left join lateral (
    select
      count(*)::integer as invoice_count,
      coalesce(sum(
        case
          when f.operational_status = 'cancelled' then 0
          else greatest(f.venta - coalesce(p.paid, 0), 0)
        end
      ), 0) as debt,
      coalesce(sum(
        case
          when f.operational_status <> 'cancelled'
            and f.venta - coalesce(p.paid, 0) > .005
            and r.payment_date is not null
            and r.payment_date < timezone('America/Guayaquil', now())::date
          then greatest(f.venta - coalesce(p.paid, 0), 0)
          else 0
        end
      ), 0) as overdue_debt,
      count(*) filter (
        where f.operational_status <> 'cancelled'
          and f.venta - coalesce(p.paid, 0) > .005
          and r.payment_date is not null
          and r.payment_date < timezone('America/Guayaquil', now())::date
      )::integer as overdue_invoice_count,
      count(*) filter (
        where f.operational_status <> 'cancelled'
          and f.venta - coalesce(p.paid, 0) > .005
      )::integer as pending_invoice_count,
      min(
        case
          when f.operational_status <> 'cancelled'
            and f.venta - coalesce(p.paid, 0) > .005
          then r.payment_date
        end
      ) as next_collection_date,
      bool_or(
        f.operational_status <> 'cancelled'
        and f.venta - coalesce(p.paid, 0) > .005
        and r.payment_date is not null
        and r.payment_date < timezone('America/Guayaquil', now())::date
      ) as overdue
    from public.invoice_payment_terms t
    join public.facturas_maestras f
      on f.organization_id = t.organization_id
     and f.ref_fact = t.factura_id
    left join lateral (
      select coalesce(sum(value::numeric), 0) as paid
      from public.reportes_ventas rv,
        jsonb_array_elements_text(
          case when jsonb_typeof(rv.abonos) = 'array'
            then rv.abonos else '[]'::jsonb end
        ) value
      where rv.organization_id = f.organization_id
        and rv.ref_fact = f.ref_fact
    ) p on true
    left join lateral (
      select pr.payment_date
      from public.payment_reminders pr
      where pr.organization_id = f.organization_id
        and pr.factura_id = f.ref_fact
        and pr.active
      order by pr.updated_at desc, pr.id desc
      limit 1
    ) r on true
    where t.organization_id = c.organization_id
      and t.customer_id = c.id
      and t.active
  ) x on true
  where c.organization_id = public.require_current_organization_id()
    and c.configuration_active
  order by c.name;
$$;

revoke all on function public.list_enterprise_customer_summaries()
  from public, anon;
grant execute on function public.list_enterprise_customer_summaries()
  to authenticated;

create or replace function public.list_customer_invoice_history(
  p_customer_id uuid,
  p_offset integer default 0,
  p_limit integer default 25,
  p_status text default 'all',
  p_search text default '',
  p_sort text default 'recent'
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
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
  if not found then
    raise exception 'enterprise customer not found';
  end if;

  with invoice_base as (
    select
      f.ref_fact as reference,
      coalesce(nullif(f.nro_fact, ''), f.ref_fact) as invoice_number,
      f.fecha as invoice_date,
      f.venta as sale,
      coalesce(report.seller, '') as seller,
      coalesce(report.report_month, '') as report_month,
      coalesce(report.paid, 0) as paid,
      f.operational_status as operational_status,
      f.operational_status = 'cancelled' as cancelled,
      case
        when f.operational_status = 'cancelled' then 0
        else greatest(f.venta - coalesce(report.paid, 0), 0)
      end as balance,
      reminder.payment_date as reminder_date,
      coalesce(reminder.calendar_comment, '') as calendar_comment,
      reminder.date_source as schedule_source,
      coalesce(payment.payments, '[]'::jsonb) as payments
    from public.invoice_payment_terms terms
    join public.facturas_maestras f
      on f.organization_id = terms.organization_id
     and f.ref_fact = terms.factura_id
    left join lateral (
      select
        max(rv.vendedor) as seller,
        max(rv.mes_reporte) as report_month,
        coalesce(sum((
          select coalesce(sum(value::numeric), 0)
          from jsonb_array_elements_text(
            case when jsonb_typeof(rv.abonos) = 'array'
              then rv.abonos else '[]'::jsonb end
          ) value
        )), 0) as paid
      from public.reportes_ventas rv
      where rv.organization_id = org and rv.ref_fact = f.ref_fact
    ) report on true
    left join lateral (
      select jsonb_agg(
        jsonb_build_object(
          'amount', payment_item.value::numeric,
          'receipt', rv.numeros_recibo[payment_item.ordinality::integer],
          'comment', case
            when jsonb_typeof(rv.comentarios_abonos) = 'array'
              then rv.comentarios_abonos ->> (payment_item.ordinality - 1)::integer
            else null
          end
        ) order by rv.id, payment_item.ordinality
      ) as payments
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
      where pr.organization_id = org
        and pr.factura_id = f.ref_fact
        and pr.active
      order by pr.updated_at desc, pr.id desc
      limit 1
    ) reminder on true
    where terms.organization_id = org
      and terms.customer_id = customer.id
      and terms.active
  ), invoice_data as (
    select invoice_base.*,
      coalesce(
        not cancelled and balance > .005
          and reminder_date is not null
          and reminder_date < timezone('America/Guayaquil', now())::date,
        false
      ) as overdue
    from invoice_base
  ), filtered as (
    select * from invoice_data
    where (
      trim(coalesce(p_search, '')) = ''
      or reference ilike '%' || trim(p_search) || '%'
      or invoice_number ilike '%' || trim(p_search) || '%'
      or seller ilike '%' || trim(p_search) || '%'
    ) and case p_status
      when 'pending' then not cancelled and balance > .005
      when 'paid' then not cancelled and balance <= .005
      when 'overdue' then overdue
      when 'cancelled' then cancelled
      else true
    end
  ), page as (
    select ordered.*, row_number() over () as page_order
    from (
      select * from filtered
      order by
        case when p_sort = 'oldest' then invoice_date end asc,
        case when p_sort = 'sale' then sale end desc,
        case when p_sort = 'balance' then balance end desc,
        case when p_sort = 'recent' then invoice_date end desc,
        reference desc
      offset p_offset limit p_limit
    ) ordered
  )
  select jsonb_build_object(
    'summary', (
      select jsonb_build_object(
        'total_sales', coalesce(sum(sale) filter (where not cancelled), 0),
        'total_paid', coalesce(sum(paid) filter (where not cancelled), 0),
        'balance', coalesce(sum(balance) filter (where not cancelled), 0),
        'total_invoices', count(*),
        'paid_invoices', count(*) filter (where not cancelled and balance <= .005),
        'pending_invoices', count(*) filter (where not cancelled and balance > .005),
        'partial_invoices', count(*) filter (
          where not cancelled and paid > .005 and balance > .005
        ),
        'overdue_invoices', count(*) filter (where overdue),
        'overdue_balance', coalesce(sum(balance) filter (where overdue), 0),
        'cancelled_invoices', count(*) filter (where cancelled),
        'last_purchase', max(invoice_date) filter (where not cancelled),
        'next_payment', min(reminder_date) filter (
          where not cancelled and balance > .005
        )
      ) from invoice_data
    ),
    'filtered_count', (select count(*) from filtered),
    'invoices', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', reference,
        'invoice_number', invoice_number,
        'invoice_date', invoice_date,
        'seller', seller,
        'report_month', report_month,
        'sale', sale,
        'paid', paid,
        'balance', balance,
        'operational_status', operational_status,
        'cancelled', cancelled,
        'overdue', overdue,
        'reminder_date', reminder_date,
        'calendar_comment', calendar_comment,
        'schedule_source', schedule_source,
        'payments', payments
      ) order by page_order) from page
    ), '[]'::jsonb)
  ) into result;

  return result;
end $$;

revoke all on function public.list_customer_invoice_history(uuid,integer,integer,text,text,text)
  from public, anon;
grant execute on function public.list_customer_invoice_history(uuid,integer,integer,text,text,text)
  to authenticated;

notify pgrst, 'reload schema';

commit;

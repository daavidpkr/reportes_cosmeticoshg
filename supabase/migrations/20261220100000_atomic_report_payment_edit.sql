begin;

create table if not exists public.report_payment_audit (
  id bigint generated always as identity primary key,
  organization_id uuid not null,
  report_name text not null,
  row_number integer not null,
  factura_id text not null,
  payment_index integer not null,
  operation text not null check (operation in ('upsert', 'delete')),
  previous_value numeric,
  new_value numeric,
  previous_date date,
  new_date date,
  previous_receipt bigint,
  new_receipt bigint,
  previous_comment text,
  new_comment text,
  changed_by uuid default auth.uid(),
  changed_at timestamptz not null default clock_timestamp(),
  details jsonb not null default '{}'::jsonb
);
alter table public.report_payment_audit enable row level security;
alter table public.report_payment_audit force row level security;
drop policy if exists report_payment_audit_same_org_read on public.report_payment_audit;
create policy report_payment_audit_same_org_read on public.report_payment_audit
  for select to authenticated using (organization_id = public.require_current_organization_id());
revoke all on table public.report_payment_audit from public, anon, authenticated;
grant select on table public.report_payment_audit to authenticated;

create or replace function public.enterprise_upsert_report_payment(
  p_request_id uuid, p_row_number integer, p_report_name text,
  p_payment_index integer, p_is_new boolean,
  p_expected_amount numeric, p_expected_receipt bigint,
  p_expected_comment text, p_expected_date date,
  p_new_amount numeric, p_new_receipt bigint, p_new_comment text, p_new_date date
) returns void language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  row_data public.reportes_ventas%rowtype;
  count_payments integer;
  actual_receipt bigint;
  actual_date date;
  actual_comment text;
  payments jsonb := coalesce(row_data.abonos, '[]'::jsonb);
  comments jsonb := coalesce(row_data.comentarios_abonos, '[]'::jsonb);
  dates jsonb := coalesce(row_data.fechas_abonos, '[]'::jsonb);
  receipts bigint[] := coalesce(row_data.numeros_recibo, '{}'::bigint[]);
begin
  if p_request_id is null or p_payment_index is null or p_payment_index < 0
     or p_row_number < 1 or nullif(trim(coalesce(p_report_name, '')), '') is null
     or p_new_amount is null or p_new_amount <= 0 then
    raise exception 'invalid payment payload';
  end if;
  if exists (select 1 from public.enterprise_requests where organization_id = org
             and request_id = p_request_id) then return; end if;
  select * into row_data from public.reportes_ventas rv
    where rv.organization_id = org and rv.nro_fila = p_row_number
      and rv.mes_reporte = trim(p_report_name) for update;
  if not found then raise exception 'enterprise report row not found'; end if;
  if exists (select 1 from public.facturas_maestras f where f.organization_id = org
             and f.ref_fact = row_data.ref_fact and f.operational_status = 'cancelled') then
    raise exception 'cancelled invoice cannot change payments';
  end if;
  count_payments := jsonb_array_length(payments);
  if p_is_new then
    if p_payment_index <> count_payments then raise exception 'payment changed'; end if;
    payments := payments || jsonb_build_array(p_new_amount);
    comments := comments || jsonb_build_array(nullif(trim(coalesce(p_new_comment, '')), ''));
    dates := dates || jsonb_build_array(p_new_date);
    receipts := array_append(receipts, p_new_receipt);
  else
    if p_payment_index >= count_payments then raise exception 'payment changed'; end if;
    actual_receipt := receipts[p_payment_index + 1];
    actual_comment := coalesce(comments->>p_payment_index, '');
    actual_date := nullif(dates->>p_payment_index, '')::date;
    if (payments->>p_payment_index)::numeric is distinct from p_expected_amount
       or actual_receipt is distinct from p_expected_receipt
       or actual_comment is distinct from trim(coalesce(p_expected_comment, ''))
       or actual_date is distinct from p_expected_date then
      raise exception 'payment already changed';
    end if;
    payments := jsonb_set(payments, array[p_payment_index::text], to_jsonb(p_new_amount));
    comments := jsonb_set(comments, array[p_payment_index::text], coalesce(to_jsonb(nullif(trim(coalesce(p_new_comment, '')), '')), 'null'::jsonb));
    dates := jsonb_set(dates, array[p_payment_index::text], coalesce(to_jsonb(p_new_date), 'null'::jsonb));
    receipts[p_payment_index + 1] := p_new_receipt;
  end if;
  if (select coalesce(sum((value::text)::numeric), 0) from jsonb_array_elements_text(payments))
       > row_data.venta + .005 then raise exception 'payment total exceeds invoice'; end if;
  update public.reportes_ventas set abonos = payments, comentarios_abonos = comments,
    fechas_abonos = dates, numeros_recibo = receipts
    where organization_id = org and nro_fila = p_row_number and mes_reporte = trim(p_report_name);
  insert into public.report_payment_audit(organization_id, report_name, row_number, factura_id,
    payment_index, operation, previous_value, new_value, previous_date, new_date,
    previous_receipt, new_receipt, previous_comment, new_comment, details)
  values (org, trim(p_report_name), p_row_number, row_data.ref_fact, p_payment_index,
    'upsert', case when p_is_new then null else p_expected_amount end, p_new_amount,
    p_expected_date, p_new_date, p_expected_receipt, p_new_receipt,
    nullif(trim(coalesce(p_expected_comment, '')), ''), nullif(trim(coalesce(p_new_comment, '')), ''),
    jsonb_build_object('request_id', p_request_id, 'is_new', p_is_new));
  insert into public.enterprise_requests(organization_id, request_id, action, result)
    values (org, p_request_id, 'upsert_report_payment', jsonb_build_object('row_number', p_row_number));
end; $$;
revoke all on function public.enterprise_upsert_report_payment(uuid,integer,text,integer,boolean,numeric,bigint,text,date,numeric,bigint,text,date) from public, anon;
grant execute on function public.enterprise_upsert_report_payment(uuid,integer,text,integer,boolean,numeric,bigint,text,date,numeric,bigint,text,date) to authenticated;

commit;

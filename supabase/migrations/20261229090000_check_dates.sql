begin;

alter table public.reportes_ventas
  add column if not exists fechas_cheque_abonos jsonb;

alter table public.reportes_ventas
  drop constraint if exists reportes_ventas_check_dates_alignment;
alter table public.reportes_ventas
  add constraint reportes_ventas_check_dates_alignment check (
    fechas_cheque_abonos is null or (
      jsonb_typeof(fechas_cheque_abonos) = 'array'
      and jsonb_array_length(fechas_cheque_abonos) =
          jsonb_array_length(coalesce(abonos, '[]'::jsonb))
    )
  );

create or replace function public.enterprise_set_report_payment_check_date(
  p_request_id uuid,
  p_ref_fact text,
  p_row_number integer,
  p_report_name text,
  p_payment_index integer,
  p_expected_amount numeric,
  p_expected_method text,
  p_check_date date
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  row_data public.reportes_ventas%rowtype;
  n integer;
  dates jsonb;
begin
  if p_request_id is null or p_payment_index < 0 then
    raise exception 'invalid_payment_metadata';
  end if;
  if exists (select 1 from public.enterprise_requests
             where organization_id = org and request_id = p_request_id) then
    return;
  end if;
  select * into row_data from public.reportes_ventas
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name)
  for update;
  if not found then raise exception 'report_row_not_found'; end if;
  n := jsonb_array_length(coalesce(row_data.abonos, '[]'::jsonb));
  if p_payment_index >= n
     or (row_data.abonos ->> p_payment_index)::numeric is distinct from round(p_expected_amount, 2)
     or coalesce(row_data.metodos_pago_abonos[p_payment_index + 1], '') is distinct from coalesce(p_expected_method, '') then
    raise exception 'payment_conflict' using hint = 'reload_and_confirm';
  end if;
  if p_expected_method <> 'cheque' and p_check_date is not null then
    raise exception 'invalid_check_date';
  end if;
  dates := coalesce(row_data.fechas_cheque_abonos, '[]'::jsonb);
  if jsonb_array_length(dates) < n then
    dates := (select coalesce(jsonb_agg(coalesce(dates -> (i - 1), 'null'::jsonb) order by i), '[]'::jsonb)
              from generate_series(1, n) positions(i));
  end if;
  dates := jsonb_set(dates, array[p_payment_index::text], coalesce(to_jsonb(p_check_date), 'null'::jsonb));
  update public.reportes_ventas set fechas_cheque_abonos = dates
  where organization_id = org and ref_fact = row_data.ref_fact
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);
  insert into public.enterprise_requests(organization_id, request_id, action, result)
  values (org, p_request_id, 'set_report_payment_check_date', jsonb_build_object('payment_index', p_payment_index));
end; $$;

revoke all on function public.enterprise_set_report_payment_check_date(
  uuid,text,integer,text,integer,numeric,text,date) from public, anon;
grant execute on function public.enterprise_set_report_payment_check_date(
  uuid,text,integer,text,integer,numeric,text,date) to authenticated;

notify pgrst, 'reload schema';
commit;

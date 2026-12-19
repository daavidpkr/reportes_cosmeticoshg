begin;

-- Payment dates already live in reportes_ventas.fechas_abonos (jsonb). This
-- RPC only replaces that parallel date array; it never changes payment values,
-- receipts, comments, invoice totals, or statuses.
create or replace function public.enterprise_set_report_payment_dates(
  p_request_id uuid,
  p_report_name text,
  p_row_number integer,
  p_payment_dates jsonb
) returns jsonb
language plpgsql
security definer
set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  payment_count integer;
  dates_count integer;
  normalized jsonb := '[]'::jsonb;
  i integer;
  parsed date;
begin
  if p_request_id is null or p_row_number < 1
     or nullif(trim(coalesce(p_report_name, '')), '') is null
     or p_payment_dates is null
     or jsonb_typeof(p_payment_dates) <> 'array' then
    raise exception 'invalid payment dates payload';
  end if;

  if exists(
    select 1 from public.enterprise_requests er
    where er.organization_id = org and er.request_id = p_request_id
  ) then
    return jsonb_build_object('saved', true, 'idempotent', true);
  end if;

  select jsonb_array_length(coalesce(rv.abonos, '[]'::jsonb))
    into payment_count
  from public.reportes_ventas rv
  where rv.organization_id = org
    and rv.nro_fila = p_row_number
    and rv.mes_reporte = trim(p_report_name)
  for update;
  if not found then raise exception 'report row not found'; end if;

  dates_count := jsonb_array_length(p_payment_dates);
  if dates_count <> payment_count then
    raise exception 'payment dates must align with payments';
  end if;

  if dates_count > 0 then
    for i in 0..dates_count - 1 loop
      if jsonb_typeof(p_payment_dates->i) = 'null' then
        normalized := normalized || 'null'::jsonb;
      elsif jsonb_typeof(p_payment_dates->i) = 'string' then
        begin
          parsed := (p_payment_dates->>i)::date;
        exception when invalid_text_representation then
          raise exception 'invalid payment date';
        end;
        normalized := normalized || jsonb_build_array(
          to_char(parsed, 'YYYY-MM-DD'));
      else
        raise exception 'invalid payment date';
      end if;
    end loop;
  end if;

  update public.reportes_ventas
  set fechas_abonos = normalized
  where organization_id = org
    and nro_fila = p_row_number
    and mes_reporte = trim(p_report_name);

  insert into public.enterprise_requests(organization_id, request_id, action,
                                        result, created_at)
  values (org, p_request_id, 'set_report_payment_dates',
          jsonb_build_object('saved', true), clock_timestamp());
  return jsonb_build_object('saved', true, 'idempotent', false);
end;
$$;

revoke all on function public.enterprise_set_report_payment_dates(
  uuid, text, integer, jsonb) from public, anon;
grant execute on function public.enterprise_set_report_payment_dates(
  uuid, text, integer, jsonb) to authenticated;

commit;

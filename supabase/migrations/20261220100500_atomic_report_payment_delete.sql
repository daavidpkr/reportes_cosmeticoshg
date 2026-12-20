begin;
create or replace function public.enterprise_delete_report_payment(
  p_request_id uuid, p_row_number integer, p_report_name text, p_payment_index integer,
  p_expected_amount numeric, p_expected_receipt bigint default null,
  p_expected_comment text default '', p_expected_date date default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  row_data public.reportes_ventas%rowtype;
  count_payments integer;
  actual_date date;
  actual_receipt bigint;
  actual_comment text;
  payments jsonb := '[]'::jsonb; comments jsonb := '[]'::jsonb; dates jsonb := '[]'::jsonb;
  receipts bigint[] := '{}'::bigint[]; i integer;
begin
  if p_request_id is null or p_payment_index is null or p_payment_index < 0
     or p_expected_amount is null or p_expected_amount <= 0 then raise exception 'invalid payment'; end if;
  if exists (select 1 from public.enterprise_requests where organization_id=org and request_id=p_request_id) then return; end if;
  select * into row_data from public.reportes_ventas rv where rv.organization_id=org
    and rv.nro_fila=p_row_number and rv.mes_reporte=trim(p_report_name) for update;
  if not found then raise exception 'enterprise report row not found'; end if;
  if exists (select 1 from public.facturas_maestras f where f.organization_id=org
    and f.ref_fact=row_data.ref_fact and f.operational_status='cancelled') then raise exception 'cancelled invoice cannot change payments'; end if;
  count_payments := jsonb_array_length(coalesce(row_data.abonos,'[]'::jsonb));
  if p_payment_index >= count_payments then raise exception 'payment already deleted or changed'; end if;
  actual_receipt := row_data.numeros_recibo[p_payment_index+1];
  actual_comment := coalesce(row_data.comentarios_abonos->>p_payment_index,'');
  actual_date := nullif(row_data.fechas_abonos->>p_payment_index,'')::date;
  if (row_data.abonos->>p_payment_index)::numeric is distinct from p_expected_amount
    or actual_receipt is distinct from p_expected_receipt
    or actual_comment is distinct from trim(coalesce(p_expected_comment,''))
    or actual_date is distinct from p_expected_date then raise exception 'payment already changed'; end if;
  if count_payments > 0 then for i in 0..count_payments-1 loop if i <> p_payment_index then
    payments := payments || jsonb_build_array(row_data.abonos->i);
    comments := comments || jsonb_build_array(nullif(coalesce(row_data.comentarios_abonos->>i,''),''));
    dates := dates || jsonb_build_array(nullif(row_data.fechas_abonos->>i,''));
    receipts := array_append(receipts,row_data.numeros_recibo[i+1]);
  end if; end loop; end if;
  update public.reportes_ventas set abonos=payments, comentarios_abonos=comments,
    fechas_abonos=dates, numeros_recibo=receipts where organization_id=org
    and nro_fila=p_row_number and mes_reporte=trim(p_report_name);
  insert into public.report_payment_audit(organization_id,report_name,row_number,factura_id,payment_index,operation,
    previous_value,previous_date,previous_receipt,previous_comment,details)
    values(org,trim(p_report_name),p_row_number,row_data.ref_fact,p_payment_index,'delete',p_expected_amount,p_expected_date,
      p_expected_receipt,nullif(trim(coalesce(p_expected_comment,'')),''),jsonb_build_object('request_id',p_request_id));
  insert into public.enterprise_requests(organization_id,request_id,action,result)
    values(org,p_request_id,'delete_report_payment',jsonb_build_object('row_number',p_row_number,'payment_index',p_payment_index));
end; $$;
revoke all on function public.enterprise_delete_report_payment(uuid,integer,text,integer,numeric,bigint,text,date) from public,anon;
grant execute on function public.enterprise_delete_report_payment(uuid,integer,text,integer,numeric,bigint,text,date) to authenticated;
commit;

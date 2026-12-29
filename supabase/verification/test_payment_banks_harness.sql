-- Functional harness for the real payment RPCs.
-- Run in Supabase SQL Editor with an authenticated user belonging to an
-- organization. It is intentionally transactional and ends with ROLLBACK.
-- It must run after all seven 20261228 migrations.
begin;

do $$
declare
  org uuid := public.require_current_organization_id();
  ref text := '___PAYMENT_BANK_HARNESS___';
  report_name text := '2099-12';
  row_data record;
  caught boolean;
  first_request uuid := '00000000-0000-0000-0000-000000000101';
  edit_request uuid := '00000000-0000-0000-0000-000000000102';
  convert_request uuid := '00000000-0000-0000-0000-000000000103';
  delete_request uuid := '00000000-0000-0000-0000-000000000104';
begin
  if org is null then raise exception 'authenticated organization is required'; end if;

  perform public.enterprise_save_report_row(
    first_request, 1, report_name, ref, 'SQL HARNESS', 'SQL HARNESS',
    date '2099-12-01', 40, 'HARNESS', 0,
    '[10,20]'::jsonb, '[1001,1002]'::jsonb, '[null,"initial"]'::jsonb,
    ref, '["efectivo","cheque"]'::jsonb, '[null,"CHK-1"]'::jsonb,
    '[null,"austro"]'::jsonb
  );

  select * into row_data from public.reportes_ventas
  where organization_id = org and ref_fact = ref and nro_fila = 1
    and mes_reporte = report_name;
  if row_data.bancos_emisores_abonos is distinct from array[null::text,'austro'] then
    raise exception 'save RPC did not persist aligned banks';
  end if;

  caught := false;
  begin
    perform public.enterprise_upsert_report_payment(
      '00000000-0000-0000-0000-000000000105', ref, 1, report_name, 0,
      false, 10, 1001, '', null, 'efectivo', null, 10, 1001, '',
      date '2099-12-01', 'cheque', 'CHK-NO-BANK', null, null);
  exception when others then
    caught := sqlerrm like '%invalid_payment_bank%';
  end;
  if not caught then raise exception 'cheque without bank was accepted'; end if;

  caught := false;
  begin
    perform public.enterprise_upsert_report_payment(
      '00000000-0000-0000-0000-000000000106', ref, 1, report_name, 0,
      false, 10, 1001, '', null, 'efectivo', null, 10, 1001, '',
      date '2099-12-01', 'cheque', 'CHK-BAD-BANK', null, 'invalid');
  exception when others then
    caught := sqlerrm like '%invalid_payment_bank%';
  end;
  if not caught then raise exception 'invalid bank was accepted'; end if;

  perform public.enterprise_upsert_report_payment(
    edit_request, ref, 1, report_name, 1, false, 20, 1002, 'initial',
    date '2099-12-01', 'cheque', 'CHK-1', 20, 1002, 'edited',
    date '2099-12-02', 'cheque', 'CHK-2', 'austro', 'pichincha'
  );
  caught := false;
  begin
    perform public.enterprise_upsert_report_payment(
      edit_request, ref, 1, report_name, 1, false, 20, 1002, 'initial',
      date '2099-12-01', 'cheque', 'CHK-1', 19, 1002, 'different-content',
      date '2099-12-02', 'cheque', 'CHK-2', 'austro', 'pichincha'
    );
  exception when others then
    caught := sqlerrm like '%request_id_reused%';
  end;
  if not caught then raise exception 'same request with different content was accepted'; end if;
  perform public.enterprise_upsert_report_payment(
    edit_request, ref, 1, report_name, 1, false, 20, 1002, 'initial',
    date '2099-12-01', 'cheque', 'CHK-1', 20, 1002, 'edited',
    date '2099-12-02', 'cheque', 'CHK-2', 'austro', 'pichincha'
  );

  select * into row_data from public.reportes_ventas
  where organization_id = org and ref_fact = ref and nro_fila = 1
    and mes_reporte = report_name;
  if row_data.bancos_emisores_abonos is distinct from array[null::text,'pichincha'] then
    raise exception 'upsert bank edit or idempotency failed';
  end if;

  perform public.enterprise_upsert_report_payment(
    convert_request, ref, 1, report_name, 1, false, 20, 1002, 'edited',
    date '2099-12-02', 'cheque', 'CHK-2', 20, 1002, 'cash',
    date '2099-12-03', 'efectivo', null, 'pichincha', null
  );
  select * into row_data from public.reportes_ventas
  where organization_id = org and ref_fact = ref and nro_fila = 1
    and mes_reporte = report_name;
  if row_data.bancos_emisores_abonos is distinct from array[null::text,null] then
    raise exception 'cheque to cash conversion left a bank';
  end if;

  perform public.enterprise_upsert_report_payment(
    '00000000-0000-0000-0000-000000000107', ref, 1, report_name, 0, false,
    10, 1001, '', date '2099-12-01', 'efectivo', null, 10, 1001,
    'cash to cheque', date '2099-12-03', 'cheque', 'CHK-3', null,
    'pacifico');
  perform public.enterprise_upsert_report_payment(
    '00000000-0000-0000-0000-000000000108', ref, 1, report_name, 2, true,
    null, null, null, null, null, null, 5, 1003, 'third',
    date '2099-12-04', 'cheque', 'CHK-4', null, 'austro');
  perform public.enterprise_delete_report_payment(
    '00000000-0000-0000-0000-000000000109', ref, 1, report_name, 1, 20,
    1002, 'cash', date '2099-12-03', 'efectivo', null, null);
  select * into row_data from public.reportes_ventas
  where organization_id = org and ref_fact = ref and nro_fila = 1
    and mes_reporte = report_name;
  if row_data.bancos_emisores_abonos is distinct from array['pacifico','austro'] then
    raise exception 'middle delete did not preserve bank identity';
  end if;

  caught := false;
  begin
    perform public.enterprise_delete_report_payment(
      edit_request, ref, 1, report_name, 0, 10, 1001, '',
      date '2099-12-01', 'cheque', 'CHK-3', 'pacifico');
  exception when others then
    caught := sqlerrm like '%request_id_reused%';
  end;
  if not caught then raise exception 'request id was reused across operations'; end if;

  perform public.enterprise_delete_report_payment(
    delete_request, ref, 1, report_name, 0, 10, 1001, 'cash to cheque',
    date '2099-12-03', 'cheque', 'CHK-3', 'pacifico'
  );
  select * into row_data from public.reportes_ventas
  where organization_id = org and ref_fact = ref and nro_fila = 1
    and mes_reporte = report_name;
  if jsonb_array_length(row_data.abonos) <> 1
     or cardinality(row_data.bancos_emisores_abonos) <> 1
     or row_data.bancos_emisores_abonos[1] is distinct from 'austro' then
    raise exception 'delete RPC did not preserve positional alignment';
  end if;
end $$;

select ref_fact, nro_fila, mes_reporte, abonos, metodos_pago_abonos,
       numeros_cheque_abonos, bancos_emisores_abonos
from public.reportes_ventas
where ref_fact = '___PAYMENT_BANK_HARNESS___';

rollback;

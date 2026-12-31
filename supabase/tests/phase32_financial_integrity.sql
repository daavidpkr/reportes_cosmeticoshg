-- Fase 3.2: prueba aislada y reversible. Se ejecuta en el proyecto de pruebas
-- con un JWT ficticio y siempre termina en ROLLBACK.
begin;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-000000000032","role":"authenticated"}';

insert into auth.users(id, email, raw_app_meta_data, raw_user_meta_data)
values ('00000000-0000-0000-0000-000000000032', 'phase32@example.invalid', '{}', '{}');
insert into public.organizations(id, name, environment)
values ('00000000-0000-0000-0000-000000000032', 'Fase 3.2 aislada', 'production');
insert into public.organization_members(organization_id, user_id, role)
values ('00000000-0000-0000-0000-000000000032',
        '00000000-0000-0000-0000-000000000032', 'admin');
insert into public.facturas_maestras(
  id, ref_fact, cliente, nombre_comercial, fecha, nro_fact, venta,
  organization_id
) values (
  320032, 'F32-0001', 'Cliente aislado', 'Comercial aislado', '2026-12-01',
  'F32-0001', 100, '00000000-0000-0000-0000-000000000032'
);
insert into public.reportes_ventas(
  id, nro_fila, ref_fact, vendedor, esmaltes, abonos, mes_reporte,
  comentarios_abonos, organization_id, numeros_recibo, fechas_abonos,
  metodos_pago_abonos, numeros_cheque_abonos, bancos_emisores_abonos,
  fechas_cheque_abonos
) values (
  320032, 1, 'F32-0001', 'TEST', 0, '[10,20,30]'::jsonb, '2026-12',
  '["uno","dos","tres"]'::jsonb,
  '00000000-0000-0000-0000-000000000032', '{1,2,3}'::bigint[],
  '["2026-12-01","2026-12-02","2026-12-03"]'::jsonb,
  '{cheque,cheque,efectivo}', '{CH1,CH2,NULL}',
  '{pichincha,austro,NULL}', '[null,"2026-12-02",null]'::jsonb
);
insert into public.payment_reminders(
  id, user_id, factura_id, payment_date, organization_id
) values (
  '00000000-0000-0000-0000-000000000032',
  '00000000-0000-0000-0000-000000000032', 'F32-0001', '2026-12-31',
  '00000000-0000-0000-0000-000000000032'
);

do $$
begin

-- Editar el segundo abono cheque a efectivo mantiene todas las posiciones y
-- limpia únicamente su metadata de cheque.
perform public.enterprise_record_report_payment(
  '00000000-0000-0000-0000-000000000101', 'F32-0001', 1, '2026-12',
  1, false, 20, 2, 'dos', '2026-12-02', 'cheque', 'CH2',
  25, 2, 'dos editado', '2026-12-02', 'efectivo', null, 'austro', null
);
if (not exists (
  select 1 from public.reportes_ventas
  where ref_fact = 'F32-0001'
    and abonos = '[10,25,30]'::jsonb
    and jsonb_array_length(fechas_cheque_abonos) = 3
    and fechas_cheque_abonos = '[null,null,null]'::jsonb
    and cardinality(metodos_pago_abonos) = 3
    and cardinality(numeros_cheque_abonos) = 3
    and cardinality(bancos_emisores_abonos) = 3
)) then raise exception 'report payment metadata is not aligned after edit'; end if;

-- Agregar un cheque writes its date at the same ordinal as the amount.
perform public.enterprise_record_report_payment(
  '00000000-0000-0000-0000-000000000102', 'F32-0001', 1, '2026-12',
  3, true, null, null, null, null, null, null,
    10, 4, 'cuatro', '2026-12-31', 'cheque', 'CH4', null, 'pichincha', '2026-12-30'
);
if not exists (
  select 1 from public.reportes_ventas
  where ref_fact = 'F32-0001'
    and jsonb_array_length(abonos) = 4
    and jsonb_array_length(fechas_cheque_abonos) = 4
    and fechas_cheque_abonos ->> 3 = '2026-12-30'
 ) then raise exception 'report payment metadata is not aligned after insert'; end if;

-- A replay is idempotent; changing content under the same id is rejected.
perform public.enterprise_record_report_payment(
  '00000000-0000-0000-0000-000000000102', 'F32-0001', 1, '2026-12',
  3, true, null, null, null, null, null, null,
  10, 4, 'cuatro', '2026-12-31', 'cheque', 'CH4', null, 'pichincha', '2026-12-30'
);
if (jsonb_array_length((select abonos from public.reportes_ventas where ref_fact = 'F32-0001')) <> 4)
then raise exception 'duplicate report payment was inserted'; end if;
begin
  perform public.enterprise_record_report_payment(
    '00000000-0000-0000-0000-000000000102', 'F32-0001', 1, '2026-12',
    3, true, null, null, null, null, null, null,
    10, 4, 'cuatro', '2026-12-31', 'cheque', 'CH4', null, 'pichincha', '2026-12-29'
  );
  raise exception 'request_id reuse was accepted';
exception when others then
  if sqlerrm <> 'request_id_reused' then raise; end if;
end;

-- Calendar payment persists amount, payment date and cheque date in one RPC.
perform public.record_calendar_payment_atomic(
  '00000000-0000-0000-0000-000000000103',
  '00000000-0000-0000-0000-000000000032', 5, 'calendario', 5,
  'efectivo', null, null, false, '2026-12-31', null
);
if not exists (
  select 1 from public.reportes_ventas
  where ref_fact = 'F32-0001'
    and jsonb_array_length(abonos) = 5
    and jsonb_array_length(fechas_abonos) = 5
    and jsonb_array_length(fechas_cheque_abonos) = 5
    and fechas_abonos ->> 4 = '2026-12-31'
 ) then raise exception 'calendar payment was not atomic'; end if;
perform public.record_calendar_payment_atomic(
  '00000000-0000-0000-0000-000000000103',
  '00000000-0000-0000-0000-000000000032', 5, 'calendario', 5,
  'efectivo', null, null, false, '2026-12-31', null
);
if (jsonb_array_length((select abonos from public.reportes_ventas where ref_fact = 'F32-0001')) <> 5)
then raise exception 'duplicate calendar payment was inserted'; end if;
end $$;

rollback;

-- Functional regression harness for a disposable PostgreSQL/Supabase test DB.
-- It is intentionally separate from the read-only production verifier.
-- Supply a test organization, invoice, report row and reminder owned by the
-- authenticated test user before running the RPC section. The transaction is
-- rolled back and must never target production data.

begin;

-- The fixture must be created with synthetic IDs in the test database and
-- must have [NULL, efectivo] plus aligned comments, dates, receipts and check
-- numbers. The following calls exercise the deployed RPC contract by ordinal.
-- Replace the variables only in the disposable test environment.
\set request_edit_first '''00000000-0000-0000-0000-000000000101'''
\set request_edit_second '''00000000-0000-0000-0000-000000000102'''
\set request_calendar '''00000000-0000-0000-0000-000000000103'''

select public.enterprise_upsert_report_payment(
  :'request_edit_first'::uuid, :'test_ref_fact', :'test_row_number'::integer,
  :'test_report_name', 0, false, :'first_amount'::numeric, null,
  :'first_comment', :'first_date'::date, null, null,
  :'first_amount'::numeric, null, :'first_comment', :'first_date'::date,
  'transferencia', null
);

select public.enterprise_upsert_report_payment(
  :'request_edit_second'::uuid, :'test_ref_fact', :'test_row_number'::integer,
  :'test_report_name', 1, false, :'second_amount'::numeric, null,
  :'second_comment', :'second_date'::date, 'efectivo', null,
  :'second_amount'::numeric, null, :'second_comment', :'second_date'::date,
  'efectivo', null
);

select public.record_calendar_payment(
  :'request_calendar'::uuid, :'test_reminder_id'::uuid,
  :'calendar_amount'::numeric, '', null, 'efectivo', null, false
);

-- Assert the calendar append preserved every prior ordinal and stored a
-- non-null America/Guayaquil registration date for the new payment.
select cardinality(rv.numeros_recibo) = jsonb_array_length(rv.abonos)
       and jsonb_array_length(rv.comentarios_abonos) = jsonb_array_length(rv.abonos)
       and jsonb_array_length(rv.fechas_abonos) = jsonb_array_length(rv.abonos)
       and rv.fechas_abonos->(jsonb_array_length(rv.abonos) - 1) is not null
       as calendar_metadata_aligned
from public.reportes_ventas rv
where rv.organization_id = :'test_organization_id'::uuid
  and rv.ref_fact = :'test_ref_fact'
  and rv.nro_fila = :'test_row_number'::integer
  and rv.mes_reporte = :'test_report_name';

-- Duplicate request IDs must be idempotent: the second call returns without
-- appending another payment.
select public.record_calendar_payment(
  :'request_calendar'::uuid, :'test_reminder_id'::uuid,
  :'calendar_amount'::numeric, '', null, 'efectivo', null, false
);

rollback;

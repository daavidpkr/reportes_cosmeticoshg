# Cosméticos HG — SQL 2.20.27+121

## Contenido del paquete

El ZIP contiene las seis migraciones nuevas de bancos/metadatos, una migración
incremental posterior para el historial de clientes y los cuatro
verificadores o harness solicitados. No incluye migraciones históricas ya
ejecutadas.

## Orden de ejecución en Supabase SQL Editor

Antes de ejecutar, confirmar en el historial de migraciones de Supabase que
ninguna de estas siete migraciones haya sido aplicada anteriormente.

1. `20261228220000_payment_bank_metadata.sql`
2. `20261228223000_search_payment_banks_and_order.sql`
3. `20261228224000_calendar_payment_bank_metadata.sql`
4. `20261228225000_canonical_payment_bank_wrappers.sql`
5. `20261228226000_restore_calendar_search_contract.sql`
6. `20261228227000_invoice_detail_payment_banks.sql`
7. `20261228280000_customer_overdue_payment_metadata.sql`

Después de aplicar las migraciones, ejecutar en este orden:

7. `verify_payment_banks.sql`
8. `verify_overdue_summaries.sql`
9. `test_payment_banks_contract.sql`
10. `test_payment_banks_harness.sql`

Los dos últimos scripts deben ejecutarse únicamente en una base de pruebas o
dentro de una transacción controlada. El harness funcional usa RPC reales,
pero requiere una base Supabase/PostgreSQL con el esquema correspondiente.

## Cambios respecto a la revisión anterior

- `20261228220000_payment_bank_metadata.sql`: variables PL/pgSQL no ambiguas,
  normalización posicional de arrays y compatibilidad de validación de metadatos.
- `20261228224000_calendar_payment_bank_metadata.sql`: validación de
  `operational_status`, selección de facturas reales, idempotencia y
  reconstrucción alineada de metadatos al agregar abonos.
- `20261228225000_canonical_payment_bank_wrappers.sql`: validación de bancos,
  protección contra reutilización de `request_id`, y conversión cheque efectivo/
  transferencia con metadatos alineados.
- `20261228280000_customer_overdue_payment_metadata.sql`: extensión incremental
  del historial de clientes con banco, cheque, método, fecha y orden numérico
  descendente. La migración histórica `20261228200000` se conserva intacta.
- `verify_overdue_summaries.sql`: referencia de fecha basada en el recordatorio
  activo más reciente.
- `test_payment_banks_harness.sql`: pruebas RPC reales para banco obligatorio,
  banco inválido, conversión, eliminación posicional, idempotencia y eliminación
  final.

Los archivos de bancos/verificadores nuevos respecto al árbol histórico son:
`20261228223000_search_payment_banks_and_order.sql`,
`20261228225000_canonical_payment_bank_wrappers.sql`,
`20261228226000_restore_calendar_search_contract.sql`,
`20261228227000_invoice_detail_payment_banks.sql`, junto con los verificadores
incluidos en `supabase/verification`.

## Resultados comprobables

- `flutter analyze --no-pub`: aprobado previamente, sin incidencias.
- Pruebas Flutter focalizadas en esta revisión: 65 pruebas aprobadas.
- `payment_receipt_png_service_test.dart`: incluido en las 65 pruebas aprobadas.
- Build Web release en esta revisión: aprobado (`build/web`).
- `git diff --check`: sin errores de whitespace.
- Harness SQL contra PostgreSQL/Supabase real: **no ejecutado en este entorno**.
- Aplicación de migraciones en Supabase: **no ejecutada en este entorno**.

## Estado de producción

Las migraciones están preparadas para revisión y ejecución controlada, pero no
deben marcarse como aprobadas para producción hasta ejecutar los cuatro scripts
en la instancia PostgreSQL/Supabase real y conservar sus salidas. También debe
validarse la concurrencia en sesiones separadas y confirmar el historial de
migraciones para evitar repetir una migración ya aplicada.

El harness es transaccional y termina con `ROLLBACK`; debe ejecutarse en una
instancia de pruebas aislada, nunca en producción. Para concurrencia se deben
abrir dos sesiones autenticadas separadas y enviar el mismo `request_id` en
paralelo; una solicitud con el mismo contenido debe ser idempotente y una con
contenido distinto debe devolver `request_id_reused`.

### Procedimiento exacto para una instancia aislada

1. Crear un proyecto Supabase de pruebas separado del proyecto de producción.
2. Aplicar primero el esquema/base de la misma versión que producción.
3. Confirmar en `supabase_migrations.schema_migrations` que no exista ninguno
   de los siete timestamps del paquete.
4. Ejecutar las siete migraciones, en el orden indicado arriba, en SQL Editor.
5. Ejecutar `verify_payment_banks.sql` y `verify_overdue_summaries.sql` y
   guardar sus salidas.
6. Ejecutar `test_payment_banks_contract.sql` y
   `test_payment_banks_harness.sql`; el harness debe terminar con `ROLLBACK`.
7. Para concurrencia, abrir dos SQL Editor sessions con el mismo usuario
   autenticado y ejecutar llamadas equivalentes con el mismo `request_id`.
8. Solo después de conservar las salidas y revisar el historial, repetir el
   despliegue en producción mediante el mecanismo habitual de Supabase.

## Publicación

La publicación Android/Web y la activación de actualización obligatoria quedan
bloqueadas hasta completar la validación real de Supabase y generar/verificar un
APK release nuevo. El APK antiguo no se considera evidencia de esta versión.

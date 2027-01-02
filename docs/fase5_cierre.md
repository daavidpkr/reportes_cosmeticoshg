# Cierre de la Fase 5 — modo offline y sincronización financiera

## Alcance confirmado

La aplicación puede abrirse sin conexión después de preparar la información,
consultar proyecciones confirmadas por usuario y organización, realizar
búsquedas locales y conservar operaciones financieras pendientes en el outbox.
La sincronización automática se ejecuta en primer plano y vuelve a intentarse
cuando la aplicación se abre o regresa al primer plano.

Los datos confirmados por el servidor permanecen separados de las mutaciones
pendientes. En operaciones financieras, el saldo confirmado representa el
último estado aceptado por Supabase; el saldo estimado agrega localmente las
operaciones pendientes y se identifica como estimado hasta su confirmación.

El outbox persiste antes del primer intento de red, conserva `request_id`,
fingerprint, usuario, organización y proyecto, y mantiene conflictos,
autenticación pendiente y errores recuperables para revisión. La limpieza de
caché no elimina operaciones financieras no confirmadas.

La autorización local offline tiene una vigencia máxima de 14 días. No guarda
tokens, no crea sesiones Supabase y solo se renueva después de una autorización
remota válida. El cierre de sesión elimina la autorización del perfil. Todas
las lecturas locales requieren el ámbito de proyecto, usuario y organización;
no se mezclan cachés ni operaciones entre organizaciones.

## Operaciones

- Crear, editar, eliminar abonos y registrar pagos completos: se conservan en
  el outbox y requieren conexión para confirmarse.
- Fechas, datos de cheques y comentarios asociados a abonos: se conservan con
  la mutación financiera y se sincronizan con conexión.
- Reprogramación de cobros, edición de clientes e importación de facturas:
  requieren conexión.
- Vendedores y catálogos: pueden consultarse desde caché confirmada; las
  modificaciones requieren conexión.
- Comprobantes PNG, reportes y estadísticas: pueden generarse o consultarse
  con información descargada; los datos nuevos requieren conexión.
- La prioridad de campos editados manualmente por usuarios autorizados se
  conserva frente a importaciones posteriores.

## Web e IndexedDB

La aplicación usa Sembast Web sobre IndexedDB. El Service Worker propio,
versionado y limitado al mismo origen, conserva la app shell y permite abrir la
aplicación Web sin red después de una carga inicial.

La validación real se ejecutó con Playwright y Chrome: un harness Web temporal
usó `OfflineLocalDatabase` para escribir un registro en IndexedDB; la primera
apertura informó `before_present:false` y una segunda apertura del navegador
informó `before_present:true`, conservando el registro.

El despliegue de GitHub Pages usa el subdirectorio `/reportes_cosmeticoshg/`.
El Service Worker resuelve ahora todas sus rutas desde `self.registration.scope`,
precachea los bundles versionados por CI y tolera recursos opcionales ausentes.
La regresión está cubierta por
`test/web_offline_service_worker_scope_test.dart`.

## Limitación aceptada

WorkManager no está implementado. La aplicación no afirma sincronizar cuando
está completamente cerrada, suspendida o después de reiniciar el dispositivo.
El outbox se conserva y se reanuda al volver a abrir la aplicación. La
auditoría, alternativas y consecuencias están en
[`fase5_workmanager_auditoria.md`](fase5_workmanager_auditoria.md); queda como
mejora futura no bloqueante por autorización expresa del propietario.

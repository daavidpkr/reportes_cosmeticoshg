# Auditoría de sincronización Android en segundo plano — Fase 5

## Decisión técnica

WorkManager no se habilita en esta versión porque no existe todavía un
callback seguro que pueda reutilizar el motor canónico de sincronización sin
duplicar reglas financieras ni abrir una segunda instancia de Sembast.

El motor actual (`OfflineSyncEngine`) exige una sesión remota válida del
cliente Supabase en memoria y ejecuta los adaptadores Dart de cada operación.
Un `Worker` Kotlin no puede reproducir esos adaptadores sin duplicar la lógica
financiera. Un isolate Flutter separado tampoco puede compartir de forma
segura la instancia abierta de Sembast con el proceso/UI actual; la variable
`_globalRunning` solo coordina dentro de un isolate y no es una exclusión
persistente entre procesos.

La autorización local de 14 días no resuelve este requisito: no contiene un
token, no crea sesiones Supabase y solo permite consultar proyecciones locales.
Por eso un trabajo sin sesión remota conserva el outbox y no intenta enviarlo.

## Garantías que sí existen

- Reintento foreground con conectividad, backoff y jitter en
  `OfflineSyncScheduler`.
- Exclusión dentro del proceso para sincronización manual y automática.
- Outbox durable, con `request_id`, fingerprint, ámbito de proyecto/usuario/
  organización y estados de revisión/conflicto/autenticación.
- La sesión remota es validada antes de reproducir cualquier operación.
- El cierre de sesión elimina la autorización local del perfil y no convierte
  la autorización offline en credenciales remotas.

## Alternativas evaluadas

1. **Worker Kotlin que llama RPC directamente:** descartado; duplicaría las
   reglas financieras y no respetaría el adaptador canónico Dart.
2. **WorkManager con FlutterEngine/isolate de fondo:** viable solo después de
   extraer el replay a un servicio Dart independiente, definir una exclusión
   persistente compatible con Sembast multi-proceso y restaurar una sesión
   remota validada. No debe usar el grant offline de 14 días como autenticación.
3. **Scheduler foreground actual:** es la alternativa segura disponible; no
   garantiza ejecución con la aplicación terminada, suspendida o tras reinicio.

## Consecuencia de publicación

La sincronización Android de segundo plano garantizada por WorkManager no se
declara implementada y bloquea una publicación que exija ese criterio. No se
usó ADB, emulador ni dispositivo físico para intentar ocultar esta limitación.

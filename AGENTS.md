# Cosméticos HG — instrucciones permanentes

## Entorno

- Trabajar localmente en Windows usando PowerShell.
- Usar la instalación existente de GitHub CLI (`gh`) y Supabase CLI mediante `npx supabase`.
- No reinstalar ni actualizar npm, Flutter, GitHub CLI o Supabase CLI sin necesidad justificada.
- Conservar las sesiones administrativas; no ejecutar `logout` ni `unlink` innecesariamente.
- Nunca guardar tokens o contraseñas en este repositorio, archivos versionados, `AGENTS.md` ni comandos visibles.
- No solicitar SQL manual si existe acceso administrativo por CLI.

Si `gh` no aparece en PATH, recuperar la sesión con:

```powershell
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
```

Comprobar con `gh --version`, `gh auth status`, `npx supabase --version`, `npx supabase projects list` y `npx supabase migration list --linked`.

## Supabase y aislamiento

- Producción: `bwtybktztmlucgtpczzg`.
- Pruebas: `vyhxxigbezefwhnxfhpk`.
- Proyecto excluido: `tznuhxdangbxhdwwvbrg`; no modificarlo.
- Antes de migrar, confirmar siempre el proyecto vinculado y su identidad.
- Validar primero en pruebas y restaurar luego el vínculo de producción, verificándolo.
- No usar `db push` indiscriminadamente ni `migration repair` para fingir que un esquema está instalado.
- Preservar datos reales, revisar historial, RPC, permisos, RLS, constraints, índices y conteos antes/después.
- Mantener las funcionalidades financieras aprobadas y no mezclar vendedores, cachés o datos entre organizaciones.

## Publicación oficial

- No cambiar el paquete Android, firma, certificado, autenticación, outbox, PNG ni actualizador fuera del mecanismo oficial.
- No usar ADB ni emuladores.
- Para una publicación patch consolidada, actualizar la versión una sola vez, crear commit y hacer push a `origin/main` con trailers:
  `Release-Type: patch`, `Release-Correction: true`, `Android-Mandatory: false`, `Android-Minimum-Version: 2.20.28`.
- Verificar el workflow oficial: versionado, web, deploy y Android ejecutados y exitosos; además release público, APK firmado, SHA-256, tamaño, paquete, certificado, `versionName`, `versionCode`, manifiesto válido, `mandatory: false` y `minimumSupportedVersion: 2.20.28`.
- Un APK local o un workflow sin Android no es una publicación oficial.

## Evidencia

No declarar una tarea completada sin evidencia suficiente. Ejecutar las pruebas aplicables, `flutter analyze --no-pub`, `git diff --check`, builds requeridos y revisar regresiones visuales/responsive. No eliminar pruebas ni alterar expectativas solo para obtener una suite verde.

## Determinismo temporal en pruebas

- Las pruebas automatizadas deben ser independientes del día, mes, año y zona horaria del equipo ejecutor.
- No combinar `DateTime.now()` con resultados esperados pertenecientes a un mes o año fijo.
- Utilizar relojes controlados, fechas inyectables o fixtures temporales deterministas cuando corresponda.
- Mantener la fecha civil de Ecuador continental como referencia para cobros, abonos y vencimientos.
- Probar transiciones de mes, año y medianoche, incluidos último día de mes y años bisiestos.
- Las pruebas de fechas históricas deben conservar las fechas realmente registradas.
- No alterar la lógica de producción únicamente para satisfacer una prueba mal construida.
- No eliminar ni desactivar pruebas para conseguir resultados exitosos.

## Codificación UTF-8, ortografía y calidad lingüística

- Utilizar UTF-8 sin BOM en todos los archivos de texto del proyecto cuando el formato lo permita: Dart, Kotlin, HTML, CSS, JavaScript, TypeScript, JSON, YAML, SQL, XML, Markdown y scripts.
- No realizar conversiones implícitas entre UTF-8, Windows-1252, ISO-8859-1 y ASCII ni conversiones dobles de UTF-8. En PowerShell, especificar siempre la codificación al leer y escribir archivos y verificarla después de cualquier automatización.
- Conservar tildes, ñ, ü, signos y demás Unicode en la aplicación, Supabase, PostgreSQL, JSON, almacenamiento local, sincronización offline, comprobantes PNG/PDF y exportaciones. No eliminar caracteres especiales para ocultar errores de codificación.
- Todo texto visible debe estar correctamente escrito en español de Ecuador: ortografía, tildes, mayúsculas, puntuación, concordancia y terminología financiera/comercial consistente. Esta regla aplica también a futuros módulos, incluyendo offline, compras, proveedores, cuentas por pagar y teclado inteligente.
- No renombrar identificadores, columnas, claves, rutas ni contratos internos únicamente para corregir textos visibles.
- Ejecutar localmente `dart run tool/validate_text_quality.dart` antes de validar o publicar cambios. El validador debe informar archivo, línea y problema, devolver un código distinto de cero ante infracciones reales y no modificar los archivos analizados.
- No cambiar masivamente datos históricos ni nombres propios. Preservar texto original y permitir búsquedas insensibles a tildes cuando corresponda; documentar cualquier dato histórico corrupto antes de repararlo.
- Los datos comerciales y de contacto de un perfil que hayan sido editados explícitamente por un usuario autorizado desde la aplicación prevalecerán sobre los valores importados posteriormente desde facturas. Esta prioridad se aplica individualmente por campo y no modifica los documentos originales.

## Arquitectura offline

- Toda funcionalidad nueva con datos persistentes debe evaluar su funcionamiento sin conexión.
- Las mutaciones financieras deben tener identidad estable, fingerprint e idempotencia.
- La operación pendiente debe persistirse antes del primer intento de comunicación.
- No confundir datos locales pendientes con datos confirmados por el servidor.
- No eliminar operaciones no confirmadas ni reproducirlas bajo otro perfil.
- No usar preferencias simples ni localStorage como base principal de información financiera.
- La conectividad nominal no demuestra disponibilidad de Supabase.
- Los conflictos financieros requieren reconciliación explícita.
- Toda nueva entidad debe considerar aislamiento por proyecto, usuario y organización, además del versionado local.
- Las migraciones locales deben conservar operaciones pendientes y ser recuperables.
- Los diagnósticos no deben contener tokens, payloads sensibles ni información confidencial innecesaria.

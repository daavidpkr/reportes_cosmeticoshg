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

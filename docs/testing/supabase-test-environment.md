# Validación aislada de Supabase para la fase 4

## Estado auditado

- Producción: `bwtybktztmlucgtpczzg`.
- Pruebas: `vyhxxigbezefwhnxfhpk`.
- El proyecto de pruebas comenzó sin tablas públicas ni migraciones remotas instaladas; por eso `npx supabase db push --dry-run` propuso reproducir todo el historial del repositorio.
- Producción se auditó sin cambios. En pruebas se instaló únicamente un baseline de esquema de las cuatro tablas heredadas que no tienen migración histórica en el repositorio; no se copiaron filas reales.

## Procedimiento reproducible y seguro

1. Confirmar identidad y vínculo antes de cada operación:

   ```powershell
   npx supabase projects list
   npx supabase migration list --linked
   ```

2. Auditar ambos proyectos con consultas de catálogo únicamente de esquema. En esta máquina `pg_dump` no está disponible; se usaron consultas administrativas para verificar tablas, vistas, rutinas, triggers, constraints, índices, políticas y extensiones, sin exportar datos, usuarios, secretos ni archivos de configuración.

3. Para pruebas, usar una instancia aislada o un proyecto de pruebas recién preparado y aplicar el historial completo solo después de revisar el `dry-run` y resolver las dependencias históricas, incluida `facturas_maestras`. El replay requirió datos sintéticos temporales para las migraciones históricas que validan facturas concretas; se cargaron desde `supabase/tests/prepare_test_legacy_repair.sql`, nunca desde producción, y se eliminaron después con `cleanup_test_legacy_repair.sql`. No se usó `db reset`, `migration repair` ni se mezclaron organizaciones reales.

4. Aplicar las migraciones de fase 4 en ese entorno aislado y ejecutar:

   ```powershell
   supabase/tests/phase4_manual_profile_priority.sql
   npx supabase db lint --linked
   ```

   El SQL de prueba usa una transacción reversible, IDs sintéticos y comprueba que un teléfono editado manualmente sobreviva a una importación posterior, mientras que `restore_customer_field('phone')` recupera el último valor de factura y elimina solo la prioridad de ese campo.

5. Comparar antes y después los objetos, RPC, permisos, RLS, constraints, índices y conteos de las tablas afectadas. El replay completo terminó con las dos migraciones de fase instaladas (`20261231170000` y `20261231171000`), y el conteo posterior confirmó cero organizaciones, facturas y clientes sintéticos. La migración histórica `20261219200000` contiene una sustitución defectuosa al reproducirse desde un esquema vacío; el script de preparación aplicó en pruebas la definición corregida que ya existe en producción, sin cambiar datos ni reparar el historial.

6. Restaurar siempre el vínculo local a producción y comprobarlo con `npx supabase migration list --linked`. La publicación oficial solo puede continuar cuando la validación aislada y el plan de migración sean reproducibles.

## Resultado de esta ejecución

La validación aislada terminó correctamente en pruebas. `phase4_manual_profile_priority.sql` pasó de forma reversible: un teléfono y correo editados manualmente sobreviven una importación posterior, y `restore_customer_field('phone')` recupera el valor de factura y elimina únicamente la prioridad telefónica. La prueba adicional de fechas de detalle también se ejecutó durante la suite local. El vínculo local debe restaurarse a producción y verificarse antes de cualquier publicación.

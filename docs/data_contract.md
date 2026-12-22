# Contrato canónico de datos

Este contrato evita que una consulta mezcle la factura maestra con la fila
operativa del reporte. La fuente de cada dato financiero es única:

| Dato | Fuente canónica |
|---|---|
| Venta | `facturas_maestras.venta` |
| Estado operativo | `facturas_maestras.operational_status` |
| Abonos | `reportes_ventas.abonos` |
| Fechas | `reportes_ventas.fechas_abonos` |
| Recibos | `reportes_ventas.recibos_abonos` (persistido actualmente como `numeros_recibo`) |
| Comentarios | `reportes_ventas.comentarios_abonos` |
| Auditoría | `report_payment_audit` |

`reportes_ventas` no contiene `venta` ni `operational_status`. Flutter no puede
consultar `venta` ni `operational_status` desde `reportes_ventas`; debe cargar
la venta y el estado desde `facturas_maestras`, y los arreglos de abonos desde
`reportes_ventas`. Las escrituras de abonos se realizan exclusivamente por las
RPC canónicas y se reconcilian leyendo nuevamente ambas fuentes.

Las migraciones históricas que contienen una referencia obsoleta quedan
inmutables por estar aplicadas. La barrera `tool/verify_data_contract.dart`
inspecciona el código activo y las migraciones posteriores a la corrección
canónica, y falla si una referencia funcional vuelve a introducirse.

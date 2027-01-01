import 'package:shared_preferences/shared_preferences.dart';

import '../models/factura.dart';
import '../models/fila_venta.dart';
import 'offline_confirmed_cache.dart';

class ReporteMensual {
  ReporteMensual({
    required this.anio,
    required this.mes,
    List<FilaVenta>? filas,
    List<Factura>? facturas,
  })  : filas = filas ?? [FilaVenta(numero: 1)],
        facturas = facturas ?? [];

  final int anio;
  final int mes;
  List<FilaVenta> filas;
  List<Factura> facturas;
  String get id => '$anio-${mes.toString().padLeft(2, '0')}';
  String get nombre => '${const [
        'Enero',
        'Febrero',
        'Marzo',
        'Abril',
        'Mayo',
        'Junio',
        'Julio',
        'Agosto',
        'Septiembre',
        'Octubre',
        'Noviembre',
        'Diciembre'
      ][mes - 1]} $anio';

  Map<String, dynamic> toJson() => {
        'anio': anio,
        'mes': mes,
        'filas': filas.map((e) => e.toJson()).toList(),
        'facturas': facturas.map((e) => e.toJson()).toList(),
      };
  factory ReporteMensual.fromJson(Map<String, dynamic> json) => ReporteMensual(
        anio: json['anio'] as int,
        mes: json['mes'] as int,
        filas: (json['filas'] as List)
            .map((e) => FilaVenta.fromJson(e as Map<String, dynamic>))
            .toList(),
        facturas: (json['facturas'] as List? ?? const [])
            .map((e) => Factura.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class ReportesStore {
  ReportesStore({this.cacheScope});

  static const _claveActivo = 'reporte_mensual_activo';
  static const _cacheEntity = 'monthly_reports';
  final OfflineCacheScope? cacheScope;

  OfflineCacheScope? get offlineScope => cacheScope;
  final List<ReporteMensual> reportes = [];
  late ReporteMensual activo;

  Future<void> cargarDesdeNube(List<Map<String, dynamic>> datos) async {
    final prefs = await SharedPreferences.getInstance();

    reportes.clear();

    for (final dato in datos) {
      final anio = (dato['anio'] as num?)?.toInt();
      final mes = (dato['mes'] as num?)?.toInt();

      if (anio == null || mes == null) continue;

      reportes.add(ReporteMensual(anio: anio, mes: mes));
    }

    final scope = cacheScope;
    if (scope != null && scope.isValid) {
      await OfflineConfirmedCache.instance.replace(
        entity: _cacheEntity,
        scope: scope,
        items: datos,
        complete: true,
      );
    }

    reportes.sort((a, b) => a.id.compareTo(b.id));

    if (reportes.isEmpty) {
      final ahora = DateTime.now();

      reportes.add(ReporteMensual(anio: ahora.year, mes: ahora.month));
    }

    final idActivo = prefs.getString(_claveActivo);

    activo =
        reportes.where((e) => e.id == idActivo).firstOrNull ?? reportes.last;
  }

  Future<bool> cargarDesdeCache() async {
    final scope = cacheScope;
    if (scope == null || !scope.isValid) return false;
    final cached = await OfflineConfirmedCache.instance.read(
      entity: _cacheEntity,
      scope: scope,
    );
    if (cached == null || !cached.complete || cached.items.isEmpty) {
      return false;
    }
    await cargarDesdeNube(cached.items);
    return true;
  }

  bool crear(int anio, int mes) {
    if (reportes.any((e) => e.anio == anio && e.mes == mes)) return false;
    activo = ReporteMensual(anio: anio, mes: mes);
    reportes.add(activo);
    reportes.sort((a, b) => a.id.compareTo(b.id));
    return true;
  }

  ReporteMensual eliminarActivo() {
    final eliminado = activo;
    reportes.remove(eliminado);
    if (reportes.isEmpty) {
      final siguiente = DateTime(eliminado.anio, eliminado.mes + 1);
      reportes.add(ReporteMensual(anio: siguiente.year, mes: siguiente.month));
    }
    activo = reportes.last;
    return eliminado;
  }

  Future<void> guardar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_claveActivo, activo.id);
  }
}

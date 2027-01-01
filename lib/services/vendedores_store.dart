import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'request_id.dart';
import 'offline_confirmed_cache.dart';

class Vendedor {
  const Vendedor({required this.codigo, required this.nombre});

  final String codigo;
  final String nombre;

  String get etiqueta => codigo.isEmpty ? nombre : '$codigo - $nombre';

  /// Compact visual label. Persistence and payloads continue to use only the
  /// seller code; the full label remains available through [etiqueta].
  String get etiquetaCompacta => codigo.isEmpty
      ? inicialesVendedor(nombre)
      : '$codigo - ${inicialesVendedor(nombre)}';

  Map<String, String> toJson() => {'codigo': codigo, 'nombre': nombre};
}

String inicialesVendedor(String nombre) {
  final partes = nombre
      .trim()
      .split(RegExp(r'\s+'))
      .where((parte) => parte.isNotEmpty)
      .toList(growable: false);
  if (partes.isEmpty) return '';
  String inicial(String parte) =>
      String.fromCharCode(parte.runes.first).toUpperCase();
  if (partes.length == 1) return inicial(partes.first);
  return '${inicial(partes.first)}${inicial(partes.last)}';
}

/// Resolves canonical codes and exact legacy labels. Operational cancellation
/// markers are never accepted as seller codes.
String? canonicalSellerCode(String? value, Iterable<Vendedor> catalog) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty || _esVendedorAnulado(raw)) return null;
  final normalized = raw.toUpperCase();
  for (final seller in catalog) {
    if (seller.codigo.trim().toUpperCase() == normalized) {
      return seller.codigo.trim().toUpperCase();
    }
  }
  for (final seller in catalog) {
    if (seller.etiqueta.trim().toUpperCase() == normalized) {
      return seller.codigo.trim().toUpperCase();
    }
  }
  return null;
}

bool _esVendedorAnulado(String value) {
  final normalized = value.trim().toUpperCase();
  return normalized == 'ANUL' || normalized == 'ANULADA';
}

class VendedoresStore {
  static const _clave = 'vendedores_con_codigo';

  // Indica que esta PC ya migró sus vendedores locales.
  static const _claveMigracion = 'vendedores_migrados_a_supabase_v2';

  VendedoresStore({SupabaseClient? client, this.organizationId})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final String? organizationId;

  final List<Vendedor> vendedores = [];
  VendedoresStoreError? lastError;
  String? _resolvedOrganizationId;

  String? get activeOrganizationId => _resolvedOrganizationId;

  Future<void> cargar() async {
    lastError = null;
    vendedores.clear();
    final preferencias = await SharedPreferences.getInstance();
    _resolvedOrganizationId = await _resolveOrganizationId();
    final org = _resolvedOrganizationId;
    if (org == null || org.isEmpty) {
      lastError = VendedoresStoreError.permission;
      return;
    }

    final migrationKey = '$_claveMigracion:$org';
    final migracionRealizada = preferencias.getBool(migrationKey) ?? false;

    // Primera ejecución después de la migración:
    // recupera vendedores existentes de SharedPreferences
    // y los envía a Supabase.
    if (!migracionRealizada) {
      await _migrarVendedoresLocales(preferencias);

      await preferencias.setBool(migrationKey, true);
    }

    // Desde este punto Supabase es la fuente principal.
    try {
      await _cargarDesdeSupabase();
    } catch (_) {
      if (!await _cargarDesdeCache(org)) rethrow;
    }
  }

  Future<void> _migrarVendedoresLocales(SharedPreferences preferencias) async {
    final locales = <Vendedor>[];

    // The old global key has no organization provenance and is intentionally
    // ignored to prevent production data entering a test organization.
    final guardados =
        preferencias.getStringList('$_clave:$_resolvedOrganizationId');

    if (guardados != null) {
      for (final dato in guardados) {
        try {
          final mapa = jsonDecode(dato) as Map<String, dynamic>;

          final codigo =
              (mapa['codigo']?.toString() ?? '').trim().toUpperCase();

          final nombre = (mapa['nombre']?.toString() ?? '').trim();

          if (codigo.isEmpty || nombre.isEmpty) continue;

          locales.add(Vendedor(codigo: codigo, nombre: nombre));
        } catch (_) {
          // Ignora registros locales dañados.
        }
      }
    }

    // Compatibilidad con la versión antigua que solamente
    // almacenaba nombres. Estos registros no tienen código,
    // por lo que no se suben automáticamente.
    //
    // Permanecen intactos en SharedPreferences.
    if (locales.isEmpty) return;

    for (final vendedor in locales) {
      await _client.rpc('enterprise_save_seller', params: {
        'p_request_id': newRequestId(),
        'p_old_code': null,
        'p_code': vendedor.codigo,
        'p_name': vendedor.nombre,
      });
    }
  }

  Future<void> _cargarDesdeSupabase() async {
    final org = _resolvedOrganizationId;
    if (org == null || org.isEmpty) {
      lastError = VendedoresStoreError.permission;
      return;
    }
    final respuesta = await _client
        .from('vendedores')
        .select('codigo, nombre, organization_id')
        .eq('organization_id', org)
        .order('codigo', ascending: true);

    vendedores
      ..clear()
      ..addAll(
        List<Map<String, dynamic>>.from(respuesta).map(
          (dato) => Vendedor(
            codigo: dato['codigo']?.toString().trim().toUpperCase() ?? '',
            nombre: dato['nombre']?.toString().trim() ?? '',
          ),
        ),
      );

    _ordenar();
    final scope = _cacheScope(org);
    if (scope != null) {
      await OfflineConfirmedCache.instance.replace(
        entity: 'sellers',
        scope: scope,
        items: vendedores.map((item) => item.toJson()),
        complete: true,
      );
    }
  }

  OfflineCacheScope? _cacheScope(String? org) {
    final user = _client.auth.currentUser;
    if (user == null || org == null || org.isEmpty) return null;
    final project = Uri.tryParse(_client.rest.url)?.host ?? '';
    final scope = OfflineCacheScope(
      projectId: project,
      userId: user.id,
      organizationId: org,
    );
    return scope.isValid ? scope : null;
  }

  Future<bool> _cargarDesdeCache(String? org) async {
    final scope = _cacheScope(org);
    if (scope == null) return false;
    final cached = await OfflineConfirmedCache.instance.read(
      entity: 'sellers',
      scope: scope,
    );
    if (cached == null || !cached.complete) return false;
    vendedores
      ..clear()
      ..addAll(cached.items.map((item) => Vendedor(
            codigo: item['codigo']?.toString().trim().toUpperCase() ?? '',
            nombre: item['nombre']?.toString().trim() ?? '',
          )));
    _ordenar();
    return true;
  }

  Future<bool> agregar(String codigo, String nombre) async {
    lastError = null;
    final codigoLimpio = codigo.trim().toUpperCase();
    final nombreLimpio = nombre.trim();

    if (codigoLimpio.isEmpty || nombreLimpio.isEmpty) {
      lastError = VendedoresStoreError.invalid;
      return false;
    }

    if (vendedores.any(
      (item) =>
          item.codigo.toLowerCase() == codigoLimpio.toLowerCase() ||
          item.nombre.toLowerCase() == nombreLimpio.toLowerCase(),
    )) {
      lastError = VendedoresStoreError.duplicate;
      return false;
    }

    try {
      final saved = await _client.rpc('enterprise_save_seller', params: {
        'p_request_id': newRequestId(),
        'p_old_code': null,
        'p_code': codigoLimpio,
        'p_name': nombreLimpio,
      });
      if (saved != true) {
        lastError = VendedoresStoreError.duplicate;
        return false;
      }

      vendedores.add(Vendedor(codigo: codigoLimpio, nombre: nombreLimpio));

      _ordenar();

      return true;
    } on PostgrestException catch (error) {
      lastError = _classify(error);
      return false;
    }
  }

  Future<void> eliminar(Vendedor vendedor) async {
    lastError = null;
    try {
      await _client.rpc('enterprise_delete_seller', params: {
        'p_request_id': newRequestId(),
        'p_code': vendedor.codigo.trim().toUpperCase(),
      });

      vendedores.remove(vendedor);
    } on PostgrestException catch (error) {
      lastError = _classify(error);
      rethrow;
    }
  }

  Future<bool> editar(Vendedor anterior, String codigo, String nombre) async {
    lastError = null;
    final codigoLimpio = codigo.trim().toUpperCase();
    final nombreLimpio = nombre.trim();
    if (codigoLimpio.isEmpty || nombreLimpio.isEmpty) {
      lastError = VendedoresStoreError.invalid;
      return false;
    }
    if (vendedores.any(
      (item) =>
          !identical(item, anterior) &&
          (item.codigo.toLowerCase() == codigoLimpio.toLowerCase() ||
              item.nombre.toLowerCase() == nombreLimpio.toLowerCase()),
    )) {
      lastError = VendedoresStoreError.duplicate;
      return false;
    }
    try {
      final saved = await _client.rpc('enterprise_save_seller', params: {
        'p_request_id': newRequestId(),
        'p_old_code': anterior.codigo,
        'p_code': codigoLimpio,
        'p_name': nombreLimpio,
      });
      if (saved != true) {
        lastError = VendedoresStoreError.duplicate;
        return false;
      }
      final indice = vendedores.indexOf(anterior);
      if (indice >= 0) {
        vendedores[indice] = Vendedor(
          codigo: codigoLimpio,
          nombre: nombreLimpio,
        );
      }
      _ordenar();
      return true;
    } on PostgrestException catch (error) {
      lastError = _classify(error);
      return false;
    }
  }

  Future<String?> _resolveOrganizationId() async {
    final explicit = organizationId?.trim();
    if (explicit?.isNotEmpty == true) return explicit;
    final user = _client.auth.currentUser;
    final metadata = {...?user?.appMetadata, ...?user?.userMetadata};
    final fromMetadata = metadata['organization_id']?.toString().trim();
    if (fromMetadata?.isNotEmpty == true) return fromMetadata;
    try {
      final value = await _client.rpc('current_organization_id');
      final resolved = value?.toString().trim();
      return resolved?.isNotEmpty == true ? resolved : null;
    } catch (_) {
      return null;
    }
  }

  VendedoresStoreError _classify(PostgrestException error) {
    final message = error.message.toLowerCase();
    if (error.code == '23505' ||
        message.contains('duplicate') ||
        message.contains('unique')) {
      return VendedoresStoreError.duplicate;
    }
    if (error.code == '42501' ||
        message.contains('permission') ||
        message.contains('row-level security')) {
      return VendedoresStoreError.permission;
    }
    return VendedoresStoreError.connection;
  }

  void _ordenar() {
    vendedores.sort(
      (a, b) => a.codigo.toLowerCase().compareTo(b.codigo.toLowerCase()),
    );
  }
}

enum VendedoresStoreError { invalid, duplicate, permission, connection }

extension VendedoresStoreErrorMessage on VendedoresStoreError? {
  String get userMessage => switch (this) {
        VendedoresStoreError.invalid => 'Ingresa un código y nombre válidos.',
        VendedoresStoreError.duplicate =>
          'El código o nombre ya existe en esta organización.',
        VendedoresStoreError.permission =>
          'No tienes permisos para administrar vendedores en esta organización.',
        VendedoresStoreError.connection =>
          'No se pudo conectar con el catálogo de vendedores.',
        null => 'No se pudo guardar el vendedor.',
      };
}

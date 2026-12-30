// ignore_for_file: curly_braces_in_flow_control_structures

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DiagnosticSeverity { info, warning, error, critical }

extension DiagnosticSeverityText on DiagnosticSeverity {
  String get label => switch (this) {
        DiagnosticSeverity.info => 'Información',
        DiagnosticSeverity.warning => 'Advertencia',
        DiagnosticSeverity.error => 'Error',
        DiagnosticSeverity.critical => 'Crítico',
      };
}

class DiagnosticLogEntry {
  const DiagnosticLogEntry({
    required this.id,
    required this.timestamp,
    required this.severity,
    required this.module,
    required this.message,
    required this.solution,
    required this.platform,
    required this.appVersion,
    required this.build,
    required this.repetitions,
    required this.firstSeen,
    required this.lastSeen,
    this.code,
    this.context = const <String, dynamic>{},
    this.stackTrace,
  });

  final String id;
  final DateTime timestamp;
  final DiagnosticSeverity severity;
  final String module;
  final String? code;
  final String message;
  final Map<String, dynamic> context;
  final String solution;
  final String appVersion;
  final int build;
  final String platform;
  final int repetitions;
  final DateTime firstSeen;
  final DateTime lastSeen;
  final String? stackTrace;

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toUtc().toIso8601String(),
        'severity': severity.name,
        'module': module,
        'code': code,
        'message': message,
        'context': context,
        'solution': solution,
        'appVersion': appVersion,
        'build': build,
        'platform': platform,
        'repetitions': repetitions,
        'firstSeen': firstSeen.toUtc().toIso8601String(),
        'lastSeen': lastSeen.toUtc().toIso8601String(),
        'stackTrace': stackTrace,
      };

  factory DiagnosticLogEntry.fromJson(Map<String, dynamic> json) {
    final severity = DiagnosticSeverity.values.firstWhere(
      (value) => value.name == json['severity'],
      orElse: () => DiagnosticSeverity.error,
    );
    DateTime date(String key) =>
        DateTime.tryParse('${json[key]}')?.toLocal() ?? DateTime.now();
    return DiagnosticLogEntry(
      id: '${json['id'] ?? ''}',
      timestamp: date('timestamp'),
      severity: severity,
      module: '${json['module'] ?? 'General'}',
      code: json['code']?.toString(),
      message: DiagnosticLogger.sanitize('${json['message'] ?? ''}'),
      context: json['context'] is Map
          ? DiagnosticLogger._sanitizeMap(
              Map<String, dynamic>.from(json['context'] as Map))
          : const <String, dynamic>{},
      solution: '${json['solution'] ?? ''}',
      appVersion: '${json['appVersion'] ?? DiagnosticLogger.appVersion}',
      build: int.tryParse('${json['build'] ?? DiagnosticLogger.build}') ??
          DiagnosticLogger.build,
      platform: '${json['platform'] ?? 'unknown'}',
      repetitions:
          math.max(1, int.tryParse('${json['repetitions'] ?? 1}') ?? 1),
      firstSeen: date('firstSeen'),
      lastSeen: date('lastSeen'),
      stackTrace: json['stackTrace'] == null
          ? null
          : DiagnosticLogger.sanitize(json['stackTrace'].toString()),
    );
  }

  DiagnosticLogEntry copyWith({int? repetitions, DateTime? lastSeen}) =>
      DiagnosticLogEntry(
        id: id,
        timestamp: timestamp,
        severity: severity,
        module: module,
        code: code,
        message: message,
        context: context,
        solution: solution,
        appVersion: appVersion,
        build: build,
        platform: platform,
        repetitions: repetitions ?? this.repetitions,
        firstSeen: firstSeen,
        lastSeen: lastSeen ?? this.lastSeen,
        stackTrace: stackTrace,
      );
}

class DiagnosticLogger {
  DiagnosticLogger._();
  static final instance = DiagnosticLogger._();
  static const _injectedVersion = String.fromEnvironment('APP_VERSION');
  static const _injectedBuildNumber =
      String.fromEnvironment('APP_BUILD_NUMBER');
  static String appVersion = 'desconocida';
  static int build = 0;
  static const maxEntries = 500;
  static const retention = Duration(days: 30);

  SharedPreferences? _preferences;
  String _scope = 'anonymous';
  bool _ready = false;
  bool _writing = false;
  bool _writeAgain = false;
  List<DiagnosticLogEntry> _entries = <DiagnosticLogEntry>[];
  final _changes = StreamController<void>.broadcast();

  Stream<void> get changes => _changes.stream;
  List<DiagnosticLogEntry> get entries => List.unmodifiable(_entries);
  bool get ready => _ready;

  Future<void> initialize({
    Future<PackageInfo> Function()? packageInfoLoader,
  }) async {
    if (_ready && packageInfoLoader == null) return;
    try {
      final info = await (packageInfoLoader ?? PackageInfo.fromPlatform)();
      final packageVersion = info.version.trim();
      final injectedVersion = _injectedVersion.trim();
      appVersion = packageVersion.isNotEmpty
          ? packageVersion
          : injectedVersion.isNotEmpty
              ? injectedVersion
              : 'desconocida';
      final packageBuild = int.tryParse(info.buildNumber.trim());
      final injectedBuild = int.tryParse(_injectedBuildNumber.trim());
      build = packageBuild != null && packageBuild > 0
          ? packageBuild
          : injectedBuild != null && injectedBuild > 0
              ? injectedBuild
              : 0;
    } catch (_) {
      // Metadata is diagnostic-only. Never prevent the application from
      // starting and never pretend that an old hard-coded version is current.
      appVersion = _injectedVersion.trim().isEmpty
          ? 'desconocida'
          : _injectedVersion.trim();
      final injectedBuild = int.tryParse(_injectedBuildNumber.trim());
      build = injectedBuild != null && injectedBuild > 0 ? injectedBuild : 0;
    }
    try {
      _preferences = await SharedPreferences.getInstance();
      await _load();
      _ready = true;
      _installGlobalHandlers();
    } catch (_) {
      // El diagnóstico es auxiliar: nunca impide arrancar la aplicación.
      _ready = true;
    }
  }

  Future<void> setScope({String? userId, String? organizationId}) async {
    final safeUser = _maskId(userId) ?? 'anonymous';
    final safeOrg = _maskId(organizationId) ?? 'none';
    final next = '$safeUser|$safeOrg';
    if (next == _scope) return;
    _scope = next;
    _entries = <DiagnosticLogEntry>[];
    await _load();
    _changes.add(null);
  }

  Future<void> info(String module, String message,
          {String? code, Map<String, dynamic>? context}) =>
      _record(DiagnosticSeverity.info, module, message,
          code: code, context: context);
  Future<void> warning(String module, String message,
          {String? code,
          Map<String, dynamic>? context,
          Object? error,
          StackTrace? stackTrace}) =>
      _record(DiagnosticSeverity.warning, module, message,
          code: code, context: context, error: error, stackTrace: stackTrace);
  Future<void> error(String module, String message,
          {String? code,
          Map<String, dynamic>? context,
          Object? error,
          StackTrace? stackTrace}) =>
      _record(DiagnosticSeverity.error, module, message,
          code: code, context: context, error: error, stackTrace: stackTrace);
  Future<void> critical(String module, String message,
          {String? code,
          Map<String, dynamic>? context,
          Object? error,
          StackTrace? stackTrace}) =>
      _record(DiagnosticSeverity.critical, module, message,
          code: code, context: context, error: error, stackTrace: stackTrace);

  Future<T?> runGuarded<T>(String module, Future<T> Function() action,
      {String? message, T? fallback}) async {
    try {
      return await action();
    } catch (error, stackTrace) {
      await this.error(module, message ?? 'Operación fallida',
          error: error, stackTrace: stackTrace);
      return fallback;
    }
  }

  Future<void> clear() async {
    _entries = <DiagnosticLogEntry>[];
    await _persist();
    _changes.add(null);
  }

  String exportText([Iterable<DiagnosticLogEntry>? source]) {
    final rows = source ?? _entries;
    final buffer = StringBuffer()
      ..writeln('Diagnóstico Cosméticos HG')
      ..writeln(
          'Versión: $appVersion | Build: $build | Plataforma: ${_platform()}')
      ..writeln('Fecha: ${DateTime.now().toIso8601String()}')
      ..writeln('Registros: ${rows.length}')
      ..writeln();
    for (final entry in rows) {
      buffer
        ..writeln(
            '[${entry.timestamp.toLocal().toIso8601String()}] ${entry.severity.label} | ${entry.module} | repeticiones: ${entry.repetitions}')
        ..writeln('Mensaje: ${entry.message}')
        ..writeln('Código: ${entry.code ?? '—'}')
        ..writeln('Solución: ${entry.solution}')
        ..writeln('Contexto: ${jsonEncode(entry.context)}')
        ..writeln('Técnico: ${entry.stackTrace ?? '—'}')
        ..writeln();
    }
    return buffer.toString();
  }

  Future<void> _record(
      DiagnosticSeverity severity, String module, String rawMessage,
      {String? code,
      Map<String, dynamic>? context,
      Object? error,
      StackTrace? stackTrace}) async {
    try {
      final message = sanitize('$rawMessage${error == null ? '' : ': $error'}');
      final safeModule =
          sanitize(module).substring(0, math.min(80, sanitize(module).length));
      if (_isNormalRealtimeClose(message, code)) return;
      final now = DateTime.now();
      final safeContext = _sanitizeMap(context ?? const {});
      final fingerprint =
          _fingerprint(severity, safeModule, code, message, safeContext);
      final index = _entries.indexWhere((entry) => entry.id == fingerprint);
      final solution = DiagnosticSolutions.forEvent(
          code: code, module: safeModule, message: message);
      if (index >= 0) {
        final old = _entries[index];
        _entries[index] =
            old.copyWith(repetitions: old.repetitions + 1, lastSeen: now);
      } else {
        _entries.add(DiagnosticLogEntry(
          id: fingerprint,
          timestamp: now,
          severity: severity,
          module: safeModule,
          code: code == null ? null : sanitize(code),
          message: message,
          context: safeContext,
          solution: solution,
          appVersion: appVersion,
          build: build,
          platform: _platform(),
          repetitions: 1,
          firstSeen: now,
          lastSeen: now,
          stackTrace:
              stackTrace == null ? null : _limit(sanitize('$stackTrace'), 4000),
        ));
      }
      final cutoff = now.subtract(retention);
      _entries.removeWhere((entry) => entry.lastSeen.isBefore(cutoff));
      if (_entries.length > maxEntries)
        _entries = _entries.sublist(_entries.length - maxEntries);
      _changes.add(null);
      await _persist();
    } catch (_) {
      // El logger nunca puede generar una excepción recursiva.
    }
  }

  Future<void> _load() async {
    try {
      final values = _preferences?.getStringList(_key) ?? const <String>[];
      _entries = values
          .map((value) => DiagnosticLogEntry.fromJson(
              Map<String, dynamic>.from(jsonDecode(value) as Map)))
          .toList();
      _entries.sort((a, b) => b.lastSeen.compareTo(a.lastSeen));
    } catch (_) {
      _entries = <DiagnosticLogEntry>[];
    }
  }

  Future<void> _persist() async {
    if (_preferences == null) return;
    if (_writing) {
      _writeAgain = true;
      return;
    }
    _writing = true;
    try {
      do {
        _writeAgain = false;
        await _preferences!.setStringList(
            _key, _entries.map((e) => jsonEncode(e.toJson())).toList());
      } while (_writeAgain);
    } catch (_) {/* almacenamiento no disponible */}
    _writing = false;
  }

  String get _key =>
      'diagnostic_logs_v1_${base64Url.encode(utf8.encode(_scope))}';
  String _fingerprint(DiagnosticSeverity s, String module, String? code,
      String message, Map<String, dynamic> context) {
    final encoded = base64Url.encode(utf8.encode(
        '${s.name}|$module|${code ?? ''}|$message|${jsonEncode(context)}'));
    return encoded.substring(0, math.min(64, encoded.length));
  }

  String _platform() => kIsWeb ? 'web' : defaultTargetPlatform.name;
  static String _limit(String value, int max) =>
      value.length <= max ? value : '${value.substring(0, max)}…';
  static String? _maskId(String? value) => value == null || value.trim().isEmpty
      ? null
      : '${value.trim().substring(0, math.min(8, value.trim().length))}…';
  static bool _isNormalRealtimeClose(String message, String? code) =>
      (code == '1000' || message.contains('RealtimeCloseEvent(code: 1000'));

  static String sanitize(String input) {
    var value = input.replaceAllMapped(
        RegExp(r'bearer\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false),
        (_) => '[REDACTED]');
    value = value.replaceAllMapped(
        RegExp(
            r'(password|token|secret|api[_-]?key|anon[_-]?key)\s*[:=]\s*[^,;\s]+',
            caseSensitive: false),
        (match) => '${match.group(1)}=[REDACTED]');
    value = value.replaceAllMapped(
        RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
        (_) => '[JWT REDACTED]');
    value = value.replaceAllMapped(
        RegExp(r'Failing row contains \([^\r\n]*\)', caseSensitive: false),
        (_) => 'Failing row contains ([DATABASE ROW REDACTED])');
    value = value.replaceAllMapped(
        RegExp(r'(sig|signature|jwt|access_token|refresh_token)=[^&\s,]+',
            caseSensitive: false),
        (match) => '${match.group(1)}=[REDACTED]');
    value = value.replaceAll(
        RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}', caseSensitive: false),
        '[correo oculto]');
    value = value.replaceAll(
        RegExp(r'\b(?:\d[ -]?){10,13}\b'), '[identificación oculta]');
    value = value.replaceAll(
        RegExp(r'(supabase\.co/storage/v1/object/sign/[^\s?]+\?[^\s]+)',
            caseSensitive: false),
        '[url firmada oculta]');
    value = value.replaceAll(
        RegExp(r'(https?://[^\s]+)', caseSensitive: false), '[url oculta]');
    return _limit(value, 1000);
  }

  static dynamic _sanitizeValue(dynamic value) => value is String
      ? sanitize(value)
      : value is Map
          ? _sanitizeMap(Map<String, dynamic>.from(value))
          : value is Iterable
              ? value.map(_sanitizeValue).toList()
              : value;
  static Map<String, dynamic> _sanitizeMap(Map<String, dynamic> value) => {
        for (final e in value.entries)
          e.key.toString(): RegExp(
            r'password|token|secret|key|cookie|jwt|bearer',
            caseSensitive: false,
          ).hasMatch(e.key.toString())
              ? '[REDACTED]'
              : _sanitizeValue(e.value)
      };

  void _installGlobalHandlers() {
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      unawaited(error('Flutter', details.exceptionAsString(),
          stackTrace: details.stack));
    };
    PlatformDispatcher.instance.onError = (errorValue, stackTrace) {
      unawaited(error('Async', 'Error asíncrono no controlado',
          error: errorValue, stackTrace: stackTrace));
      return true;
    };
  }
}

class DiagnosticSolutions {
  static String forEvent(
      {String? code, required String module, required String message}) {
    final text = '$code $module $message'.toLowerCase();
    if (text.contains('timeout') ||
        text.contains('connection') ||
        text.contains('network') ||
        text.contains('conexión'))
      return 'Verifica la conexión a Internet y vuelve a intentar.';
    if (text.contains('jwt') ||
        text.contains('session') ||
        text.contains('sesión') ||
        text.contains('401'))
      return 'Inicia sesión nuevamente y repite la operación.';
    if (text.contains('sqlstate') ||
        text.contains('postgrest') ||
        text.contains('postgres'))
      return 'Revisa los datos y permisos; si persiste, copia el diagnóstico para soporte.';
    if (text.contains('realtime'))
      return 'Vuelve al primer plano o actualiza los datos para reconectar.';
    if (text.contains('xml') || text.contains('zip'))
      return 'Usa un XML/ZIP válido y menor al límite permitido.';
    if (text.contains('permission') ||
        text.contains('permiso') ||
        text.contains('space') ||
        text.contains('almacenamiento'))
      return 'Concede el permiso solicitado y libera espacio de almacenamiento.';
    if (text.contains('pdf'))
      return 'Regenera el PDF y verifica que existan datos antes de exportar.';
    if (text.contains('hash') ||
        text.contains('firma') ||
        text.contains('apk') ||
        text.contains('update'))
      return 'Descarga nuevamente la actualización desde la fuente oficial.';
    return 'Copia o exporta el diagnóstico completo y envíalo a soporte.';
  }
}

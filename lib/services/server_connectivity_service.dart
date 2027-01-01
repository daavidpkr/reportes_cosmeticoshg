import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

enum ServerConnectivityStatus {
  checking,
  offline,
  wifiWithoutInternet,
  dnsUnavailable,
  supabaseUnavailable,
  timeout,
  sessionExpired,
  recoverableError,
  available,
}

class ServerConnectivityResult {
  const ServerConnectivityResult(this.status, {this.checkedAt});
  final ServerConnectivityStatus status;
  final DateTime? checkedAt;
  bool get canSync => status == ServerConnectivityStatus.available;
}

/// Checks the configured Supabase endpoint itself. A device network flag is
/// intentionally not used as proof of server availability.
class ServerConnectivityService {
  ServerConnectivityService({http.Client? httpClient, SupabaseClient? client})
      : _http = httpClient ?? http.Client(),
        _client = client ?? Supabase.instance.client;

  final http.Client _http;
  final SupabaseClient _client;

  Future<ServerConnectivityResult> check(
      {Duration timeout = const Duration(seconds: 5)}) async {
    final uri = Uri.tryParse(_client.rest.url);
    if (uri == null || uri.host.isEmpty) {
      return ServerConnectivityResult(ServerConnectivityStatus.dnsUnavailable,
          checkedAt: DateTime.now());
    }
    try {
      final response = await _http
          .get(uri.replace(path: '/auth/v1/health'))
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 500) {
        final session = _safeSession();
        return ServerConnectivityResult(
          session == null
              ? ServerConnectivityStatus.sessionExpired
              : ServerConnectivityStatus.available,
          checkedAt: DateTime.now(),
        );
      }
      return ServerConnectivityResult(
          ServerConnectivityStatus.supabaseUnavailable,
          checkedAt: DateTime.now());
    } on TimeoutException {
      return ServerConnectivityResult(ServerConnectivityStatus.timeout,
          checkedAt: DateTime.now());
    } on Object {
      return ServerConnectivityResult(ServerConnectivityStatus.recoverableError,
          checkedAt: DateTime.now());
    }
  }

  Session? _safeSession() {
    try {
      return _client.auth.currentSession;
    } catch (_) {
      return null;
    }
  }

  void dispose() => _http.close();
}

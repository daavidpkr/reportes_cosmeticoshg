import 'profile_session_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_confirmed_cache.dart';

/// Contexto local de lectura para una sesión offline autorizada. No contiene
/// tokens ni habilita llamadas remotas; solo permite seleccionar la caché del
/// perfil que fue autorizado previamente.
class OfflineSessionContext {
  OfflineSessionContext._();
  static final instance = OfflineSessionContext._();

  StoredProfile? _profile;

  StoredProfile? get profile => _profile;
  bool get active => _profile != null;

  void activate(StoredProfile profile) => _profile = profile;
  void clear() => _profile = null;
}

OfflineCacheScope? offlineScopeFor(
  SupabaseClient client, {
  String? organizationId,
}) {
  User? user;
  try {
    user = client.auth.currentUser;
  } catch (_) {
    user = null;
  }
  final profile = OfflineSessionContext.instance.profile;
  final userId = user?.id ?? profile?.uid ?? '';
  final organization = organizationId ??
      user?.userMetadata?['organization_id']?.toString() ??
      user?.appMetadata['organization_id']?.toString() ??
      profile?.organizationId ??
      '';
  final project = Uri.tryParse(client.rest.url)?.host ?? '';
  final scope = OfflineCacheScope(
    projectId: project,
    userId: userId,
    organizationId: organization,
  );
  return scope.isValid ? scope : null;
}

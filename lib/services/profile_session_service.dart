import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Secure, per-UID storage for remembered Supabase sessions.
///
/// The active Supabase client still has one session in memory. This service
/// keeps the other sessions separate and only replaces that in-memory session
/// after the selected refresh token has been validated by Supabase.
class ProfileSessionStorage extends LocalStorage {
  static const _activeUidKey = 'hg_profiles_active_uid';
  static const _rememberKey = 'hg_profiles_remember_current';
  static const _sessionPrefix = 'hg_profile_session_';
  static const _metadataKey = 'hg_profiles_metadata';
  static const _offlineGrantPrefix = 'hg_offline_grant_';
  static const _offlineGrantDuration = Duration(days: 14);

  // Keep the legacy storage mode used by the published app. Changing this
  // option on an update creates a mixed encrypted-preferences layout and can
  // make old values unreadable after Android restores the app data.
  final FlutterSecureStorage _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );

  static String _sessionKey(String uid) => '$_sessionPrefix$uid';
  static String _offlineGrantKey(String uid) => '$_offlineGrantPrefix$uid';

  Future<bool> rememberCurrent() async {
    try {
      return (await _secure.read(key: _rememberKey)) == 'true';
    } on PlatformException catch (error) {
      _reportStorageFailure('remember flag', error);
      return false;
    }
  }

  Future<void> setRememberCurrent(bool value) async {
    try {
      await _secure.write(key: _rememberKey, value: value.toString());
    } on PlatformException catch (error) {
      _reportStorageFailure('remember flag write', error);
      return;
    }
    if (!value) {
      final uid = await _readKey(_activeUidKey);
      if (uid != null) await _deleteKey(_sessionKey(uid));
    }
  }

  Future<void> saveSession(
    Session session, {
    required bool remember,
    bool makeActive = true,
  }) async {
    await setRememberCurrent(remember);
    if (!remember) return;
    try {
      await _secure.write(
        key: _sessionKey(session.user.id),
        value: jsonEncode(session.toJson()),
      );
    } on PlatformException catch (error) {
      _reportStorageFailure('session write', error);
      return;
    }
    if (makeActive) {
      try {
        await _secure.write(key: _activeUidKey, value: session.user.id);
      } on PlatformException catch (error) {
        _reportStorageFailure('active profile write', error);
      }
    }
  }

  Future<void> removeProfile(String uid) async {
    await _deleteKey(_sessionKey(uid));
    await _deleteKey(_offlineGrantKey(uid));
    final active = await _readKey(_activeUidKey);
    if (active == uid) await _deleteKey(_activeUidKey);
    final metadata = await profiles();
    metadata.removeWhere((item) => item.uid == uid);
    await _writeProfiles(metadata);
  }

  Future<Session?> readSession(String uid) async {
    final raw = await _readKey(_sessionKey(uid));
    if (raw == null) return null;
    try {
      return Session.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (error) {
      _reportStorageFailure('session format', error);
      // Only the malformed profile entry is invalidated. Other profiles and
      // metadata remain untouched.
      await _deleteKey(_sessionKey(uid));
      return null;
    }
  }

  Future<List<StoredProfile>> profiles() async {
    final raw = await _readKey(_metadataKey);
    if (raw == null || raw.isEmpty) return <StoredProfile>[];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(StoredProfile.fromJson)
          .toList(growable: true);
    } catch (error) {
      _reportStorageFailure('profile metadata format', error);
      return <StoredProfile>[];
    }
  }

  Future<void> saveMetadata(StoredProfile profile) async {
    final items = await profiles();
    items.removeWhere((item) => item.uid == profile.uid);
    items.add(profile);
    await _writeProfiles(items);
    await saveOfflineAuthorization(profile);
  }

  /// Persists only a bounded local authorization grant. It contains no token
  /// and is never accepted by Supabase as authentication.
  Future<void> saveOfflineAuthorization(StoredProfile profile) async {
    final expiresAt = DateTime.now().toUtc().add(_offlineGrantDuration);
    await _secure.write(
      key: _offlineGrantKey(profile.uid),
      value: jsonEncode({
        'uid': profile.uid,
        'organization_id': profile.organizationId,
        'issued_at': DateTime.now().toUtc().toIso8601String(),
        'expires_at': expiresAt.toIso8601String(),
      }),
    );
  }

  Future<StoredProfile?> activeOfflineAuthorization() async {
    final uid = await _readKey(_activeUidKey);
    if (uid == null || uid.isEmpty) return null;
    final profile =
        (await profiles()).where((item) => item.uid == uid).firstOrNull;
    if (profile == null || profile.organizationId.isEmpty) return null;
    final raw = await _readKey(_offlineGrantKey(uid));
    if (raw == null) return null;
    try {
      final grant = jsonDecode(raw) as Map<String, dynamic>;
      if (grant['uid']?.toString() != uid ||
          grant['organization_id']?.toString() != profile.organizationId) {
        return null;
      }
      final expires = DateTime.tryParse(grant['expires_at']?.toString() ?? '');
      if (expires == null || !expires.isAfter(DateTime.now().toUtc())) {
        await _deleteKey(_offlineGrantKey(uid));
        return null;
      }
      return profile;
    } catch (_) {
      await _deleteKey(_offlineGrantKey(uid));
      return null;
    }
  }

  Future<void> _writeProfiles(List<StoredProfile> items) async {
    try {
      await _secure.write(
        key: _metadataKey,
        value: jsonEncode(items.map((item) => item.toJson()).toList()),
      );
    } on PlatformException catch (error) {
      _reportStorageFailure('profile metadata write', error);
    }
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    final uid = await _readKey(_activeUidKey);
    if (uid == null) return false;
    try {
      return await _secure.containsKey(key: _sessionKey(uid));
    } on PlatformException catch (error) {
      _reportStorageFailure('session availability', error);
      await _deleteKey(_activeUidKey);
      return false;
    }
  }

  @override
  Future<String?> accessToken() async {
    final uid = await _readKey(_activeUidKey);
    return uid == null ? null : _readKey(_sessionKey(uid));
  }

  @override
  Future<void> removePersistedSession() async {
    final uid = await _readKey(_activeUidKey);
    if (uid != null) await _deleteKey(_sessionKey(uid));
    await _deleteKey(_activeUidKey);
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    try {
      if (!(await rememberCurrent())) return;
      final json = jsonDecode(persistSessionString) as Map<String, dynamic>;
      final uid = (json['user'] as Map<String, dynamic>?)?['id']?.toString();
      if (uid == null || uid.isEmpty) return;
      await _secure.write(key: _sessionKey(uid), value: persistSessionString);
      await _secure.write(key: _activeUidKey, value: uid);
    } on PlatformException catch (error) {
      _reportStorageFailure('auth session write', error);
    } on FormatException catch (error) {
      _reportStorageFailure('auth session format', error);
    }
  }

  Future<String?> _readKey(String key) async {
    try {
      return await _secure.read(key: key);
    } on PlatformException catch (error) {
      _reportStorageFailure(key, error);
      return null;
    }
  }

  Future<void> _deleteKey(String key) async {
    try {
      await _secure.delete(key: key);
    } on PlatformException catch (error) {
      _reportStorageFailure('$key delete', error);
    }
  }

  void _reportStorageFailure(String operation, Object error) {
    if (kDebugMode) {
      debugPrint('Secure storage recovery ($operation): ${error.runtimeType}');
    }
  }
}

class StoredProfile {
  const StoredProfile({
    required this.uid,
    required this.email,
    required this.organizationId,
    required this.organizationName,
    required this.environment,
    required this.lastUsedAt,
  });

  final String uid;
  final String email;
  final String organizationId;
  final String organizationName;
  final String environment;
  final DateTime lastUsedAt;

  factory StoredProfile.fromJson(Map<String, dynamic> json) => StoredProfile(
        uid: json['uid']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        organizationId: json['organization_id']?.toString() ?? '',
        organizationName:
            json['organization_name']?.toString() ?? 'No disponible',
        environment: json['environment']?.toString() ?? 'No definido',
        lastUsedAt: DateTime.tryParse(json['last_used_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'email': email,
        'organization_id': organizationId,
        'organization_name': organizationName,
        'environment': environment,
        'last_used_at': lastUsedAt.toIso8601String(),
      };
}

class ProfileSessionService {
  ProfileSessionService._();
  static final instance = ProfileSessionService._();

  final storage = ProfileSessionStorage();
  String? _url;
  String? _publishableKey;

  void configure({required String url, required String publishableKey}) {
    _url = url;
    _publishableKey = publishableKey;
  }

  Future<String?> signInAdditional({
    required String email,
    required String password,
    required bool remember,
  }) async {
    final url = _url;
    final key = _publishableKey;
    if (url == null || key == null) return 'No se pudo configurar el acceso.';
    final candidate = SupabaseClient(
      url,
      key,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    try {
      final response = await candidate.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final session = response.session;
      final user = response.user;
      if (session == null || user == null) {
        return 'No se recibió una sesión válida.';
      }
      // Resolve the membership through the candidate session. Using the
      // global client here accidentally checked the currently active profile
      // instead of the credentials being added.
      final profile = await resolveProfile(user, client: candidate);
      if (profile == null || profile.organizationId.isEmpty) {
        return 'El usuario no tiene una organización autorizada.';
      }
      if (remember) {
        await storage.saveSession(
          session,
          remember: true,
          makeActive: false,
        );
        await storage.saveMetadata(profile);
      }
      return null;
    } on AuthException catch (error) {
      return error.statusCode == '400' || error.statusCode == '401'
          ? 'Correo o contraseña incorrectos.'
          : 'No se pudo agregar el perfil.';
    } catch (_) {
      return 'No se pudo agregar el perfil. Revisa tu conexión.';
    } finally {
      await candidate.dispose();
    }
  }

  StoredProfile? profileFor(User user) {
    final metadata = {...user.appMetadata, ...?user.userMetadata};
    return StoredProfile(
      uid: user.id,
      email: user.email ?? 'Sin correo',
      organizationId: metadata['organization_id']?.toString() ?? '',
      organizationName: metadata['organization_name']?.toString() ?? '',
      environment: metadata['organization_environment']?.toString() ??
          metadata['environment']?.toString() ??
          '',
      lastUsedAt: DateTime.now(),
    );
  }

  Future<void> rememberCurrentSession() async {
    final session = Supabase.instance.client.auth.currentSession;
    final user = session?.user;
    if (session == null || user == null) return;
    final remember = await storage.rememberCurrent();
    await storage.saveSession(session, remember: remember);
    final profile = await resolveProfile(user);
    if (remember && profile != null) await storage.saveMetadata(profile);
  }

  Future<StoredProfile?> resolveProfile(User user,
      {SupabaseClient? client}) async {
    return _resolveProfileFromMembership(user, client: client);
  }

  Future<StoredProfile?> _resolveProfileFromMembership(User user,
      {SupabaseClient? client}) async {
    final fallback = profileFor(user)!;
    final authClient = client ?? Supabase.instance.client;
    final membership = await authClient
        .from('organization_members')
        .select('organization_id')
        .eq('user_id', user.id)
        .eq('active', true)
        .maybeSingle();
    final organizationId =
        membership?['organization_id']?.toString() ?? fallback.organizationId;
    if (organizationId.isEmpty) return fallback;
    final organization = await authClient
        .from('organizations')
        .select('name, environment')
        .eq('id', organizationId)
        .maybeSingle();
    if (organization == null) return fallback;
    final environment = organization['environment']?.toString();
    return StoredProfile(
      uid: user.id,
      email: user.email ?? fallback.email,
      organizationId: organizationId,
      organizationName: organization['name']?.toString() ?? 'No disponible',
      environment: environment == 'testing'
          ? 'Pruebas'
          : environment == 'production'
              ? 'Producción'
              : 'No definido',
      lastUsedAt: DateTime.now(),
    );
  }

  Future<void> forgetCurrentSession() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) await storage.removeProfile(uid);
    await storage.setRememberCurrent(false);
  }

  Future<StoredProfile?> activeOfflineAuthorization() =>
      storage.activeOfflineAuthorization();

  String environmentLabel(StoredProfile? profile) =>
      profile?.environment.isNotEmpty == true
          ? profile!.environment
          : 'No definido';

  bool get isWeb => kIsWeb;
}

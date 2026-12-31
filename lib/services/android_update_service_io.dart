import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/android_update.dart';

class AndroidUpdateService {
  AndroidUpdateService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  static const _channel =
      MethodChannel('com.example.reportes_cosmeticoshg/updates');
  static const _releases =
      'https://api.github.com/repos/daavidpkr/reportes_cosmeticoshg/releases';
  static const _manifestAsset = 'update_manifest.json';
  static const _cacheKey = 'android_update_manifest_v1';
  static const _etagKey = 'android_update_manifest_etag_v1';

  http.Client? _downloadClient;
  final http.Client _httpClient;
  bool _cancelled = false;

  bool get isSupported => Platform.isAndroid;

  Future<InstalledAndroidVersion> installedVersion() async {
    final data =
        await _channel.invokeMapMethod<String, dynamic>('installedVersion');
    if (data == null || data['version'] is! String || data['build'] is! int) {
      throw const FormatException('Android no devolvió la versión instalada.');
    }
    return InstalledAndroidVersion(
      version: data['version']! as String,
      build: data['build']! as int,
    );
  }

  Future<AndroidUpdateManifest> checkLatest() async {
    List<Map<String, dynamic>> releases;
    try {
      releases = await _readAllReleases();
    } catch (error, stackTrace) {
      final cached = await cachedManifest();
      if (cached != null) return cached;
      Error.throwWithStackTrace(error, stackTrace);
    }
    AndroidUpdateManifest? latest;
    for (final candidate in releases) {
      try {
        final result = await _readValidRelease(candidate);
        if (latest == null || result.compareReleaseTo(latest) > 0) {
          latest = result;
        }
      } on FormatException {
        // Las releases web u otros artefactos no son actualizaciones Android.
      }
    }
    if (latest != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, latest.encodeForCache());
      return latest;
    }
    throw const FormatException(
      'No existe una release Android con APK y manifiesto válidos.',
    );
  }

  Future<List<Map<String, dynamic>>> _readAllReleases() async {
    final releases = <Map<String, dynamic>>[];
    final prefs = await SharedPreferences.getInstance();
    final headers = <String, String>{'Accept': 'application/vnd.github+json'};
    final etag = prefs.getString(_etagKey);
    if (etag != null && etag.isNotEmpty) headers['If-None-Match'] = etag;
    {
      final uri = Uri.parse(_releases).replace(
        queryParameters: const {'per_page': '1', 'page': '1'},
      );
      var response = await _getWithRetry(uri, headers);
      if (response.statusCode == HttpStatus.notModified) {
        // A 304 has no response body. Retry once without the stale validator
        // so older installations can recover and obtain the current release.
        final unconditionalHeaders = Map<String, String>.from(headers)
          ..remove('If-None-Match')
          ..['Cache-Control'] = 'no-cache';
        response = await _getWithRetry(uri, unconditionalHeaders);
      }
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('GitHub respondió ${response.statusCode}.');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List<dynamic>) {
        throw const FormatException(
            'GitHub no devolvió una lista de releases.');
      }
      releases.addAll(decoded.whereType<Map<String, dynamic>>());
      final newEtag = response.headers['etag'];
      if (newEtag != null) await prefs.setString(_etagKey, newEtag);
      return releases;
    }
  }

  Future<http.Response> _getWithRetry(
    Uri uri,
    Map<String, String> headers,
  ) async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _httpClient
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 8));
      } catch (error) {
        lastError = error;
        if (attempt == 1) rethrow;
      }
    }
    throw lastError!;
  }

  Future<AndroidUpdateManifest> _readValidRelease(
    Map<String, dynamic> release,
  ) async {
    if (release['draft'] == true ||
        release['prerelease'] == true ||
        release['assets'] is! List<dynamic> ||
        release['html_url'] is! String) {
      throw const FormatException('La release no es una candidata Android.');
    }
    final assets = release['assets'] as List<dynamic>;
    final manifestAsset = _findAsset(assets, _manifestAsset);
    final manifestUrl = manifestAsset['browser_download_url'] as String?;
    if (!_trustedManifestUrl(manifestUrl)) {
      throw const FormatException(
          'El manifiesto no pertenece a la release esperada.');
    }
    final manifestResponse =
        await _httpClient.get(Uri.parse(manifestUrl!), headers: const {
      'Accept': 'application/json',
    }).timeout(const Duration(seconds: 15));
    if (manifestResponse.statusCode != 200 ||
        manifestResponse.bodyBytes.length > 100000) {
      throw const FormatException(
          'No se pudo leer el manifiesto de actualización.');
    }
    final manifest = jsonDecode(utf8.decode(manifestResponse.bodyBytes));
    if (manifest is! Map<String, dynamic> || manifest['apkFile'] is! String) {
      throw const FormatException(
          'El manifiesto de actualización está incompleto.');
    }
    final apkAsset = _findAsset(assets, manifest['apkFile'] as String);
    final result = AndroidUpdateManifest.fromRelease(
      manifest: manifest,
      apkUrl: apkAsset['browser_download_url'] as String? ?? '',
      releaseAssetSize: apkAsset['size'] as int? ?? 0,
      releaseUrl: release['html_url'] as String,
    );
    if (release['tag_name'] != 'android-v${result.version}-${result.build}' ||
        apkAsset['digest'] != 'sha256:${result.apkSha256}') {
      throw const FormatException(
        'La identidad o el SHA-256 de la release no coincide.',
      );
    }
    return result;
  }

  Future<AndroidUpdateManifest?> cachedManifest() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return AndroidUpdateManifest.fromCache(decoded);
    } on Object {
      return null;
    }
  }

  Future<String> download(
    AndroidUpdateManifest manifest, {
    required void Function(double progress) onProgress,
  }) async {
    cancelDownload();
    _cancelled = false;
    final client = http.Client();
    _downloadClient = client;
    final directory = await _channel.invokeMethod<String>(
      'prepareDownload',
      {'build': manifest.build},
    );
    if (directory == null) {
      throw const FileSystemException('Android no preparó la descarga.');
    }
    final partial = File(
        '$directory${Platform.pathSeparator}update-${manifest.build}.part');
    final target =
        File('$directory${Platform.pathSeparator}update-${manifest.build}.apk');
    try {
      if (await target.exists()) await target.delete();
      var received = await partial.exists() ? await partial.length() : 0;
      if (received > manifest.apkSize) {
        await partial.delete();
        received = 0;
      }
      // Android DownloadManager continues outside the Flutter process and
      // survives background suspension/restarts. Keep the HTTP path below as
      // a compatibility fallback for platforms/older hosts without it.
      try {
        final downloadId = await _channel.invokeMethod<int>(
          'enqueueBackgroundDownload',
          {'build': manifest.build, 'url': manifest.apkUrl},
        );
        if (downloadId != null) {
          while (true) {
            if (_cancelled) {
              await _channel.invokeMethod<void>(
                  'cancelBackgroundDownload', {'id': downloadId});
              throw const _DownloadCancelled();
            }
            final status = await _channel.invokeMapMethod<String, dynamic>(
              'backgroundDownloadStatus',
              {'id': downloadId},
            );
            final state = status?['status']?.toString();
            final done = (status?['downloaded'] as num?)?.toDouble() ?? 0;
            final total = (status?['total'] as num?)?.toDouble() ?? 0;
            if (total > 0) onProgress((done / total).clamp(0, 1));
            if (state == 'successful') {
              final uri = status?['uri']?.toString() ?? '';
              final path =
                  uri.startsWith('file://') ? Uri.parse(uri).toFilePath() : uri;
              final file = File(path);
              if (!await file.exists() ||
                  await file.length() != manifest.apkSize) {
                throw const FormatException(
                    'El tamaño publicado no coincide con el APK.');
              }
              final digest = await sha256.bind(file.openRead()).first;
              if (digest.toString() != manifest.apkSha256) {
                throw const FormatException('El SHA-256 del APK no coincide.');
              }
              final valid = await _channel.invokeMethod<bool>('validateApk', {
                    'path': file.path,
                    'build': manifest.build,
                    'version': manifest.version,
                  }) ??
                  false;
              if (!valid) {
                await file.delete();
                throw const FormatException(
                    'El archivo no es un APK válido para esta aplicación.');
              }
              onProgress(1);
              return file.path;
            }
            if (state == 'failed' || state == 'missing') {
              throw const HttpException(
                  'Android no pudo completar la descarga.');
            }
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
      } on MissingPluginException {
        // Native channel unavailable: use the verified foreground fallback.
      }
      var request = http.Request('GET', Uri.parse(manifest.apkUrl));
      request.headers['Accept'] = 'application/vnd.android.package-archive';
      if (received > 0) request.headers['Range'] = 'bytes=$received-';
      var response =
          await client.send(request).timeout(const Duration(seconds: 20));
      if (received > 0 && response.statusCode == 200) {
        await response.stream.drain();
        await partial.delete();
        received = 0;
        request = http.Request('GET', Uri.parse(manifest.apkUrl));
        request.headers['Accept'] = 'application/vnd.android.package-archive';
        response =
            await client.send(request).timeout(const Duration(seconds: 20));
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw HttpException('La descarga respondió ${response.statusCode}.');
      }
      final declaredLength = response.contentLength;
      if (declaredLength != null &&
          received + declaredLength != manifest.apkSize) {
        throw const FormatException(
            'El tamaño publicado no coincide con el APK.');
      }
      final sink = partial.openWrite(
          mode: received > 0 ? FileMode.append : FileMode.write);
      onProgress(received / manifest.apkSize);
      try {
        await for (final chunk in response.stream) {
          if (_cancelled) throw const _DownloadCancelled();
          received += chunk.length;
          if (received > manifest.apkSize) {
            throw const FormatException('El APK excede el tamaño declarado.');
          }
          sink.add(chunk);
          onProgress(received / manifest.apkSize);
        }
      } finally {
        await sink.close();
      }
      if (_cancelled) throw const _DownloadCancelled();
      if (received != manifest.apkSize) {
        throw const FormatException('La descarga quedó incompleta.');
      }
      final digest = await sha256.bind(partial.openRead()).first;
      if (digest.toString() != manifest.apkSha256) {
        throw const FormatException('El SHA-256 del APK no coincide.');
      }
      await partial.rename(target.path);
      final valid = await _channel.invokeMethod<bool>('validateApk', {
            'path': target.path,
            'build': manifest.build,
            'version': manifest.version,
          }) ??
          false;
      if (!valid) {
        await target.delete();
        throw const FormatException(
            'El archivo no es un APK válido para esta aplicación.');
      }
      onProgress(1);
      return target.path;
    } catch (error) {
      // Keep incomplete files so a later foreground attempt can resume them.
      // A digest mismatch is different: the partial payload is not trustworthy.
      if (error.toString().contains('SHA-256') && await partial.exists()) {
        await partial.delete();
      }
      rethrow;
    } finally {
      client.close();
      if (identical(_downloadClient, client)) _downloadClient = null;
    }
  }

  void cancelDownload() {
    _cancelled = true;
    _downloadClient?.close();
    _downloadClient = null;
  }

  Future<Map<String, dynamic>?> backgroundDownloadStatusForBuild(
      int build) async {
    try {
      return await _channel.invokeMapMethod<String, dynamic>(
        'backgroundDownloadStatusForBuild',
        {'build': build},
      );
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> canInstallPackages() async =>
      await _channel.invokeMethod<bool>('canInstallPackages') ?? false;

  Future<void> requestInstallPermission() =>
      _channel.invokeMethod<void>('requestInstallPermission');

  Future<void> install(String path) =>
      _channel.invokeMethod<void>('installApk', {'path': path});

  Map<String, dynamic> _findAsset(List<dynamic> assets, String name) {
    final matches = assets.whereType<Map<String, dynamic>>().where(
          (asset) => asset['name'] == name && asset['state'] == 'uploaded',
        );
    if (matches.length != 1) {
      throw FormatException(
          'La release debe contener exactamente un asset $name.');
    }
    return matches.single;
  }

  bool _trustedManifestUrl(String? value) {
    final uri = Uri.tryParse(value ?? '');
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == 'github.com' &&
        uri.path.startsWith(
            '/daavidpkr/reportes_cosmeticoshg/releases/download/') &&
        uri.pathSegments.last == _manifestAsset;
  }
}

class _DownloadCancelled implements Exception {
  const _DownloadCancelled();

  @override
  String toString() => 'Descarga cancelada.';
}

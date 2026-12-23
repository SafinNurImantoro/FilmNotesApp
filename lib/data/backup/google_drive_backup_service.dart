import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import 'backup_models.dart';
import 'cloud_backup_client.dart';

/// Google Drive `appDataFolder` implementation of [CloudBackupClient] using
/// `google_sign_in` v7 and `googleapis` Drive v3.
class GoogleDriveBackupService implements CloudBackupClient {
  GoogleDriveBackupService({String? serverClientId})
    : _serverClientId =
          (serverClientId != null && serverClientId.trim().isNotEmpty)
          ? serverClientId.trim()
          : null;

  static const String latestFileName = 'scenema_backup_latest.zip';
  static const String prevFileName = 'scenema_backup_prev.zip';
  static const String _appDataSpace = 'appDataFolder';
  static const String _entryCountKey = 'entry_count';
  static const String _createdAtMsKey = 'created_at_ms';
  static const List<String> _scopes = <String>[drive.DriveApi.driveAppdataScope];

  // GoogleSignIn.instance.initialize() must be invoked at most once per process.
  static Future<void>? _initFuture;

  final String? _serverClientId;
  GoogleSignInAccount? _currentAccount;

  Future<bool> _ensureInitialized() async {
    try {
      _initFuture ??= GoogleSignIn.instance.initialize(
        serverClientId: _serverClientId,
      );
      await _initFuture;
      return true;
    } on MissingPluginException {
      _initFuture = null;
      return false;
    } on PlatformException {
      _initFuture = null;
      return false;
    } catch (_) {
      _initFuture = null;
      rethrow;
    }
  }

  @override
  Future<String?> signInInteractive() async {
    if (!await _ensureInitialized()) {
      return null;
    }
    try {
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: _scopes,
      );
      await account.authorizationClient.authorizationForScopes(_scopes) ??
          await account.authorizationClient.authorizeScopes(_scopes);
      _currentAccount = account;
      return account.email;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      rethrow;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String?> signInSilently() async {
    if (!await _ensureInitialized()) {
      return null;
    }
    try {
      final attempt = GoogleSignIn.instance.attemptLightweightAuthentication();
      if (attempt == null) {
        return null;
      }
      final account = await attempt;
      if (account == null) {
        return null;
      }
      final auth = await account.authorizationClient.authorizationForScopes(
        _scopes,
      );
      if (auth == null) {
        _currentAccount = null;
        throw const AuthExpiredException(
          'Google Drive authorization is no longer active.',
        );
      }
      _currentAccount = account;
      return account.email;
    } on AuthExpiredException {
      rethrow;
    } on MissingPluginException {
      return null;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted ||
          e.code == GoogleSignInExceptionCode.uiUnavailable) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    _currentAccount = null;
    if (!await _ensureInitialized()) {
      return;
    }
    try {
      await GoogleSignIn.instance.signOut();
    } on MissingPluginException {
      // Ignore in widget tests / unsupported environments.
    } on PlatformException {
      // Best-effort sign-out.
    }
  }

  @override
  Future<BackupInfo?> getLatestBackupInfo() {
    return _withDriveApi((api) async {
      final listing = await _listBackupFiles(api);
      if (listing.latest.isEmpty) {
        return null;
      }
      final latest = listing.latest.first;
      final props = latest.appProperties;
      final entryCount = int.tryParse(props?[_entryCountKey] ?? '') ?? 0;
      final createdAtMs =
          int.tryParse(props?[_createdAtMsKey] ?? '') ?? _timestampOf(latest);
      return BackupInfo(
        fileId: latest.id,
        createdAtMs: createdAtMs,
        entryCount: entryCount,
        hasPrevBackup: listing.prev.isNotEmpty,
      );
    });
  }

  @override
  Future<void> uploadBackupWithRotation(
    File zipFile, {
    required int entryCount,
    required int createdAtMs,
  }) {
    return _withDriveApi((api) async {
      final existing = await _listBackupFiles(api);
      final length = await zipFile.length();
      final media = drive.Media(
        zipFile.openRead(),
        length,
        contentType: 'application/zip',
      );
      final metadata = drive.File(
        name: latestFileName,
        parents: const <String>[_appDataSpace],
        appProperties: <String, String>{
          _entryCountKey: '$entryCount',
          _createdAtMsKey: '$createdAtMs',
        },
      );

      // Upload the new archive first so an interrupted upload never destroys
      // the existing `latest` or `prev` backup files.
      await api.files.create(
        metadata,
        uploadMedia: media,
        $fields: 'id, name, appProperties',
      );

      if (existing.latest.isEmpty) {
        return;
      }

      final previousLatest = existing.latest.first;
      final previousLatestId = previousLatest.id;
      if (previousLatestId != null && previousLatestId.isNotEmpty) {
        await api.files.update(
          drive.File(name: prevFileName),
          previousLatestId,
          $fields: 'id, name',
        );
      }

      for (final oldPrev in existing.prev) {
        final id = oldPrev.id;
        if (id != null && id.isNotEmpty) {
          await _deleteBestEffort(api, id);
        }
      }
      for (final duplicateLatest in existing.latest.skip(1)) {
        final id = duplicateLatest.id;
        if (id != null && id.isNotEmpty) {
          await _deleteBestEffort(api, id);
        }
      }
    });
  }

  @override
  Future<File> downloadBackup(String fileId, String destinationPath) {
    return _withDriveApi((api) async {
      final result = await api.files.get(
        fileId,
        downloadOptions: drive.DownloadOptions.fullMedia,
      );
      if (result is! drive.Media) {
        throw StateError('Expected media download stream from Google Drive.');
      }

      final destinationFile = File(destinationPath);
      final tempFile = File('$destinationPath.tmp');
      await destinationFile.parent.create(recursive: true);
      try {
        final sink = tempFile.openWrite();
        try {
          await sink.addStream(result.stream);
          await sink.flush();
        } finally {
          await sink.close();
        }
        try {
          return await tempFile.rename(destinationPath);
        } on FileSystemException {
          if (await destinationFile.exists()) {
            await destinationFile.delete();
          }
          return await tempFile.rename(destinationPath);
        }
      } catch (_) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
        rethrow;
      }
    });
  }

  static bool _isAuthExpiredReason(String reason, String upperMessage) {
    if (reason == 'insufficientPermissions' ||
        reason == 'authError' ||
        reason == 'ACCESS_TOKEN_SCOPE_INSUFFICIENT') {
      return true;
    }
    if (reason == 'forbidden' &&
        (upperMessage.contains('SCOPE') ||
            upperMessage.contains('INSUFFICIENT') ||
            upperMessage.contains('AUTH'))) {
      return true;
    }
    return upperMessage.contains('ACCESS_TOKEN_SCOPE_INSUFFICIENT');
  }

  @visibleForTesting
  static bool isAuthExpiredApiError(drive.DetailedApiRequestError error) {
    if (error.status == 401) {
      return true;
    }
    if (error.status != 403) {
      return false;
    }
    final topMessage = (error.message ?? '').toUpperCase();
    if (topMessage.contains('ACCESS_TOKEN_SCOPE_INSUFFICIENT') ||
        topMessage.contains('INSUFFICIENT AUTHENTICATION SCOPES')) {
      return true;
    }
    for (final detail in error.errors) {
      if (_isAuthExpiredReason(
        (detail.reason ?? '').trim(),
        (detail.message ?? '').toUpperCase(),
      )) {
        return true;
      }
    }
    final rawError = error.jsonResponse?['error'];
    if (rawError is Map<String, dynamic>) {
      final rawErrors = rawError['errors'];
      if (rawErrors is List) {
        for (final item in rawErrors) {
          if (item is Map &&
              _isAuthExpiredReason(
                item['reason']?.toString().trim() ?? '',
                item['message']?.toString().toUpperCase() ?? '',
              )) {
            return true;
          }
        }
      }
      final details = rawError['details'];
      if (details is List) {
        for (final item in details) {
          if (item is Map &&
              item['reason']?.toString() == 'ACCESS_TOKEN_SCOPE_INSUFFICIENT') {
            return true;
          }
        }
      }
    }
    return false;
  }

  Future<T> _withDriveApi<T>(
    Future<T> Function(drive.DriveApi api) action,
  ) async {
    final account = _currentAccount;
    if (account == null) {
      throw const AuthExpiredException('Not signed in to Google Drive.');
    }

    final auth = await account.authorizationClient.authorizationForScopes(
      _scopes,
    );
    if (auth == null) {
      throw const AuthExpiredException(
        'Google Drive authorization token is unavailable.',
      );
    }

    final accessToken = auth.accessToken;
    final authClient = _BearerAuthHttpClient(accessToken);
    try {
      return await action(drive.DriveApi(authClient));
    } on drive.DetailedApiRequestError catch (e) {
      if (isAuthExpiredApiError(e)) {
        try {
          await account.authorizationClient.clearAuthorizationToken(
            accessToken: accessToken,
          );
        } catch (_) {
          // Best-effort cache eviction.
        }
        throw AuthExpiredException(
          'Google Drive rejected authorization (${e.status}): '
          '${e.message ?? ''}',
        );
      }
      rethrow;
    } finally {
      authClient.close();
    }
  }

  Future<_DriveBackupListing> _listBackupFiles(drive.DriveApi api) async {
    final latestFiles = <drive.File>[];
    final prevFiles = <drive.File>[];
    String? pageToken;

    do {
      final response = await api.files.list(
        spaces: _appDataSpace,
        q: "(name = '$latestFileName' or name = '$prevFileName') and trashed = false",
        $fields:
            'nextPageToken, files(id, name, createdTime, modifiedTime, appProperties)',
        pageSize: 50,
        pageToken: pageToken,
      );
      for (final file in response.files ?? const <drive.File>[]) {
        if (file.name == latestFileName) {
          latestFiles.add(file);
        } else if (file.name == prevFileName) {
          prevFiles.add(file);
        }
      }
      pageToken = response.nextPageToken;
    } while (pageToken != null && pageToken.isNotEmpty);

    int compareNewestFirst(drive.File a, drive.File b) =>
        _timestampOf(b).compareTo(_timestampOf(a));

    latestFiles.sort(compareNewestFirst);
    prevFiles.sort(compareNewestFirst);
    return _DriveBackupListing(latest: latestFiles, prev: prevFiles);
  }

  static int _timestampOf(drive.File file) {
    final propMs = int.tryParse(file.appProperties?[_createdAtMsKey] ?? '');
    if (propMs != null) {
      return propMs;
    }
    return file.modifiedTime?.millisecondsSinceEpoch ??
        file.createdTime?.millisecondsSinceEpoch ??
        0;
  }

  static Future<void> _deleteBestEffort(
    drive.DriveApi api,
    String fileId,
  ) async {
    try {
      await api.files.delete(fileId);
    } catch (_) {
      // Older backup cleanup is best-effort after rotation succeeds.
    }
  }
}

class _DriveBackupListing {
  const _DriveBackupListing({required this.latest, required this.prev});

  final List<drive.File> latest;
  final List<drive.File> prev;
}

class _BearerAuthHttpClient extends http.BaseClient {
  _BearerAuthHttpClient(this._accessToken);

  final String _accessToken;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_accessToken';
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
  }
}

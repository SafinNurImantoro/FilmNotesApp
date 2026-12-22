import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/repositories/media_repository.dart';
import 'backup_archive_service.dart';
import 'backup_models.dart';
import 'cloud_backup_client.dart';

enum DriveConnectOutcome {
  connectedAndUploaded,
  remoteAvailableForEmptyLocal,
  conflictNeedsChoice,
  cancelled,
  authFailed,
}

class DriveBackupState {
  const DriveBackupState({
    this.accountEmail,
    this.needsReconnect = false,
    this.autoBackupEnabled = true,
    this.wifiOnly = true,
    this.pendingBackup = false,
    this.isAutoBackupDeferred = false,
    this.isBusy = false,
    this.lastRemoteBackup,
    this.lastError,
  });

  static const Object _unset = Object();

  final String? accountEmail;
  final bool needsReconnect;
  final bool autoBackupEnabled;
  final bool wifiOnly;
  final bool pendingBackup;
  final bool isAutoBackupDeferred;
  final bool isBusy;
  final BackupInfo? lastRemoteBackup;
  final String? lastError;

  bool get isConnected => accountEmail != null && !needsReconnect;

  DriveBackupState copyWith({
    Object? accountEmail = _unset,
    bool? needsReconnect,
    bool? autoBackupEnabled,
    bool? wifiOnly,
    bool? pendingBackup,
    bool? isAutoBackupDeferred,
    bool? isBusy,
    Object? lastRemoteBackup = _unset,
    Object? lastError = _unset,
  }) {
    return DriveBackupState(
      accountEmail: identical(accountEmail, _unset)
          ? this.accountEmail
          : accountEmail as String?,
      needsReconnect: needsReconnect ?? this.needsReconnect,
      autoBackupEnabled: autoBackupEnabled ?? this.autoBackupEnabled,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      pendingBackup: pendingBackup ?? this.pendingBackup,
      isAutoBackupDeferred: isAutoBackupDeferred ?? this.isAutoBackupDeferred,
      isBusy: isBusy ?? this.isBusy,
      lastRemoteBackup: identical(lastRemoteBackup, _unset)
          ? this.lastRemoteBackup
          : lastRemoteBackup as BackupInfo?,
      lastError: identical(lastError, _unset)
          ? this.lastError
          : lastError as String?,
    );
  }
}

/// Coordinates Google Drive backup/restore, anti-overwrite conflict rules,
/// auth-expiration handling, and debounced/throttled auto-backup.
class BackupCoordinator extends StateNotifier<DriveBackupState> {
  BackupCoordinator({
    required this.cloudClient,
    required this.archiveService,
    required this.mediaRepository,
    required this.prefs,
    DateTime Function()? now,
    Future<List<ConnectivityResult>> Function()? checkConnectivity,
    this._connectivityStream,
    this.debounceDuration = const Duration(seconds: 30),
    this.minUploadInterval = const Duration(minutes: 5),
    this._onDataRestored,
    Future<Directory> Function()? getTempDir,
    Future<String> Function()? getAppVersion,
  }) : _now = now ?? DateTime.now,
       _checkConnectivity =
           checkConnectivity ?? (() => Connectivity().checkConnectivity()),
       _getTempDir = getTempDir ?? getTemporaryDirectory,
       _getAppVersion = getAppVersion ?? (() async => '1.0.0'),
       _lastUploadAt = _readInitialLastUpload(prefs),
       super(
         DriveBackupState(
           accountEmail: prefs.getString(prefAccountEmail),
           autoBackupEnabled: prefs.getBool(prefAutoBackup) ?? true,
           wifiOnly: prefs.getBool(prefWifiOnly) ?? true,
           pendingBackup: prefs.getBool(prefPendingBackup) ?? false,
           isAutoBackupDeferred:
               prefs.getBool(prefAutoBackupDeferred) ?? false,
         ),
       );

  static const String prefAccountEmail = 'drive_account_email';
  static const String prefAutoBackup = 'drive_auto_backup';
  static const String prefWifiOnly = 'drive_wifi_only';
  static const String prefPendingBackup = 'drive_pending_backup';
  static const String prefAutoBackupDeferred = 'drive_auto_backup_deferred';
  static const String prefLastUploadMs = 'drive_last_upload_ms';

  final CloudBackupClient cloudClient;
  final BackupArchiveService archiveService;
  final MediaRepository mediaRepository;
  final SharedPreferences prefs;
  final DateTime Function() _now;
  final Future<List<ConnectivityResult>> Function() _checkConnectivity;
  final Stream<List<ConnectivityResult>>? _connectivityStream;
  final Duration debounceDuration;
  final Duration minUploadInterval;
  final Future<void> Function()? _onDataRestored;
  final Future<Directory> Function() _getTempDir;
  final Future<String> Function() _getAppVersion;

  static int _tempCounter = 0;

  Future<bool>? _activeUpload;
  Future<bool>? _activeSilentSignIn;
  DateTime? _lastUploadAt;
  String? _pendingAccountEmail;
  BackupInfo? _pendingRemoteBackup;
  Timer? _debounceTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  int _mutationSeq = 0;
  int _busyDepth = 0;
  bool _needsRetryAfterBusy = false;
  bool _needsSilentSignIn = false;
  bool _initialized = false;
  bool _disposed = false;

  /// Remote metadata held in memory while waiting for the user to resolve an
  /// empty-local restore offer or a non-empty local vs. existing Drive conflict.
  BackupInfo? get pendingRemoteBackup => _pendingRemoteBackup;

  /// True after a local `.zip` import until the user explicitly triggers a
  /// manual backup or uploads to Drive.
  bool get isAutoBackupDeferred => state.isAutoBackupDeferred;

  static DateTime? _readInitialLastUpload(SharedPreferences prefs) {
    final ms = prefs.getInt(prefLastUploadMs);
    if (ms == null) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> init() async {
    if (_initialized || _disposed) {
      return;
    }
    _initialized = true;

    if (state.accountEmail == null) {
      return;
    }

    _ensureConnectivitySubscription();

    try {
      final email = await cloudClient.signInSilently();
      if (_disposed) {
        return;
      }
      if (email == null) {
        final connectivity = await _safeCheckConnectivity();
        final isOnline = connectivity.any(
          (result) => result != ConnectivityResult.none,
        );
        if (isOnline && !_disposed) {
          _needsSilentSignIn = false;
          state = state.copyWith(needsReconnect: true, lastError: null);
        } else {
          _needsSilentSignIn = true;
        }
        return;
      }
      _needsSilentSignIn = false;
      if (email != state.accountEmail) {
        await prefs.setString(prefAccountEmail, email);
      }
      if (!_disposed) {
        state = state.copyWith(
          accountEmail: email,
          needsReconnect: false,
          lastError: null,
        );
      }
      try {
        final remote = await cloudClient.getLatestBackupInfo();
        if (!_disposed) {
          state = state.copyWith(lastRemoteBackup: remote);
        }
      } on AuthExpiredException {
        if (!_disposed) {
          state = state.copyWith(needsReconnect: true, lastError: null);
        }
        return;
      } catch (_) {
        // Stay usable offline when metadata refresh fails.
      }

      if (state.pendingBackup &&
          state.autoBackupEnabled &&
          !state.isAutoBackupDeferred) {
        unawaited(_tryAutoBackupNow());
      }
    } on AuthExpiredException {
      _needsSilentSignIn = false;
      if (!_disposed) {
        state = state.copyWith(needsReconnect: true, lastError: null);
      }
    } catch (_) {
      // Never block offline startup on silent sign-in failure; retry later.
      _needsSilentSignIn = true;
    }
  }

  Future<DriveConnectOutcome> connectAccount() async {
    if (_disposed || state.isBusy) {
      return DriveConnectOutcome.cancelled;
    }
    _enterBusy();
    if (!_disposed) {
      state = state.copyWith(lastError: null);
    }

    try {
      final email = await cloudClient.signInInteractive();
      if (email == null) {
        return DriveConnectOutcome.cancelled;
      }

      final remote = await cloudClient.getLatestBackupInfo();
      final previousEmail = state.accountEmail;
      final isSameExpiredAccount =
          state.needsReconnect &&
          previousEmail != null &&
          previousEmail.toLowerCase() == email.toLowerCase();

      if (isSameExpiredAccount) {
        _pendingAccountEmail = null;
        _pendingRemoteBackup = null;
        _needsSilentSignIn = false;
        await prefs.setString(prefAccountEmail, email);
        _ensureConnectivitySubscription();
        if (!_disposed) {
          state = state.copyWith(
            accountEmail: email,
            needsReconnect: false,
            lastRemoteBackup: remote,
            lastError: null,
          );
        }
        if (state.pendingBackup &&
            state.autoBackupEnabled &&
            !state.isAutoBackupDeferred) {
          await _tryAutoBackupNow(alreadyHoldingBusy: true);
        }
        return DriveConnectOutcome.connectedAndUploaded;
      }

      final localCount = await mediaRepository.countEntries();

      if (remote != null && localCount == 0) {
        // Anti-overwrite: hold the empty-local session in memory until the
        // user explicitly accepts Restore or cancels.
        _pendingAccountEmail = email;
        _pendingRemoteBackup = remote;
        if (!_disposed) {
          state = state.copyWith(lastError: null);
        }
        return DriveConnectOutcome.remoteAvailableForEmptyLocal;
      }

      if (remote != null && localCount > 0) {
        // Anti-overwrite: hold pending session in memory without persisting
        // account or uploading until the user explicitly chooses.
        _pendingAccountEmail = email;
        _pendingRemoteBackup = remote;
        if (!_disposed) {
          state = state.copyWith(lastError: null);
        }
        return DriveConnectOutcome.conflictNeedsChoice;
      }

      // No remote backup exists yet.
      _pendingAccountEmail = null;
      _pendingRemoteBackup = null;
      _needsSilentSignIn = false;
      await _setAutoBackupDeferred(false);
      await prefs.setString(prefAccountEmail, email);
      _ensureConnectivitySubscription();
      if (!_disposed) {
        state = state.copyWith(
          accountEmail: email,
          needsReconnect: false,
          lastRemoteBackup: null,
          lastError: null,
        );
      }

      if (localCount > 0) {
        await _uploadBackup();
      }

      return DriveConnectOutcome.connectedAndUploaded;
    } on AuthExpiredException {
      if (!_disposed) {
        state = state.copyWith(
          needsReconnect: state.accountEmail != null,
          lastError: null,
        );
      }
      return DriveConnectOutcome.authFailed;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(lastError: e.toString());
      }
      return DriveConnectOutcome.authFailed;
    } finally {
      _exitBusy();
    }
  }

  Future<bool> resolveConflictUseLocal() async {
    final email = _pendingAccountEmail;
    if (_disposed || email == null) {
      return false;
    }
    final remote = _pendingRemoteBackup;
    _pendingAccountEmail = null;
    _pendingRemoteBackup = null;
    _needsSilentSignIn = false;
    await _setAutoBackupDeferred(false);

    await prefs.setString(prefAccountEmail, email);
    _ensureConnectivitySubscription();
    _enterBusy();
    if (!_disposed) {
      state = state.copyWith(
        accountEmail: email,
        needsReconnect: false,
        lastRemoteBackup: remote,
        lastError: null,
      );
    }

    try {
      return await _uploadBackup();
    } finally {
      _exitBusy();
    }
  }

  Future<bool> resolveConflictUseDrive() async {
    if (_disposed || (_pendingAccountEmail == null && !state.isConnected)) {
      return false;
    }
    StagedBackup? staged;
    try {
      staged = await downloadAndStageDriveBackup();
      if (staged == null) {
        if (_pendingAccountEmail != null) {
          await cancelPendingConnect();
        }
        return false;
      }
      await commitDriveRestore(staged);
      staged = null;
      return true;
    } on AuthExpiredException {
      if (_pendingAccountEmail != null) {
        await cancelPendingConnect();
      }
      return false;
    } catch (e) {
      if (staged != null) {
        await archiveService.cleanupStaging(staged);
      }
      if (_pendingAccountEmail != null) {
        await cancelPendingConnect();
      }
      if (!_disposed) {
        state = state.copyWith(lastError: e.toString());
      }
      return false;
    }
  }

  Future<void> cancelPendingConnect() async {
    _pendingAccountEmail = null;
    _pendingRemoteBackup = null;
    try {
      await cloudClient.signOut();
    } catch (_) {
      // Best-effort sign-out when cancelling conflict choice.
    }
  }

  Future<void> disconnect() async {
    _debounceTimer?.cancel();
    await _connectivitySub?.cancel();
    _connectivitySub = null;
    _pendingAccountEmail = null;
    _pendingRemoteBackup = null;
    _lastUploadAt = null;
    _needsSilentSignIn = false;
    _busyDepth = 0;
    _needsRetryAfterBusy = false;
    await prefs.remove(prefAccountEmail);
    await prefs.remove(prefPendingBackup);
    await prefs.remove(prefAutoBackupDeferred);
    await prefs.remove(prefLastUploadMs);
    try {
      await cloudClient.signOut();
    } catch (_) {
      // Best-effort sign-out.
    }
    if (!_disposed) {
      state = state.copyWith(
        accountEmail: null,
        needsReconnect: false,
        pendingBackup: false,
        isAutoBackupDeferred: false,
        isBusy: false,
        lastRemoteBackup: null,
        lastError: null,
      );
    }
  }

  Future<bool> backupNow() async {
    if (_disposed || !state.isConnected || state.isBusy) {
      return false;
    }
    _debounceTimer?.cancel();
    _enterBusy();
    try {
      if (_needsSilentSignIn) {
        final signedIn = await _ensureSilentSignInIfNeeded(
          requireOnline: false,
        );
        if (!signedIn || _disposed || !state.isConnected) {
          return false;
        }
      }
      await _setAutoBackupDeferred(false);
      if (!_disposed) {
        state = state.copyWith(lastError: null);
      }
      return await _uploadBackup();
    } finally {
      _exitBusy();
    }
  }

  Future<StagedBackup?> downloadAndStageDriveBackup() async {
    if (_disposed || (!state.isConnected && _pendingAccountEmail == null)) {
      return null;
    }
    _enterBusy();
    if (!_disposed) {
      state = state.copyWith(lastError: null);
    }
    final tempRoot = await _getTempDir();
    final tempZipPath = p.join(
      tempRoot.path,
      'drive_download_${DateTime.now().microsecondsSinceEpoch}_${_tempCounter++}.zip',
    );
    try {
      final remote =
          _pendingRemoteBackup ?? await cloudClient.getLatestBackupInfo();
      final fileId = remote?.fileId;
      if (remote == null || fileId == null || fileId.isEmpty) {
        if (!_disposed && _pendingRemoteBackup == null) {
          state = state.copyWith(lastRemoteBackup: null);
        }
        return null;
      }

      await cloudClient.downloadBackup(fileId, tempZipPath);
      final staged = await archiveService.stageAndValidateZip(tempZipPath);
      if (!_disposed) {
        state = state.copyWith(
          lastRemoteBackup: _pendingRemoteBackup == null
              ? remote
              : state.lastRemoteBackup,
        );
      }
      return staged;
    } on AuthExpiredException {
      if (!_disposed) {
        state = state.copyWith(
          needsReconnect: state.accountEmail != null,
          lastError: null,
        );
      }
      rethrow;
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(lastError: e.toString());
      }
      rethrow;
    } finally {
      await _deleteFileBestEffort(tempZipPath);
      _exitBusy();
    }
  }

  Future<void> commitDriveRestore(StagedBackup staged) async {
    if (_disposed) {
      await archiveService.cleanupStaging(staged);
      return;
    }
    _enterBusy();
    if (!_disposed) {
      state = state.copyWith(lastError: null);
    }
    try {
      _debounceTimer?.cancel();
      final active = _activeUpload;
      if (active != null) {
        await active;
      }
      await archiveService.commitStagedRestore(staged);
      _debounceTimer?.cancel();
      await _setAutoBackupDeferred(false);
      await _setPendingBackup(false);

      final pendingEmail = _pendingAccountEmail;
      final pendingRemote = _pendingRemoteBackup;
      if (pendingEmail != null) {
        _pendingAccountEmail = null;
        _pendingRemoteBackup = null;
        _needsSilentSignIn = false;
        await prefs.setString(prefAccountEmail, pendingEmail);
        _ensureConnectivitySubscription();
        if (!_disposed) {
          state = state.copyWith(
            accountEmail: pendingEmail,
            needsReconnect: false,
            lastRemoteBackup: pendingRemote ?? state.lastRemoteBackup,
          );
        }
      }

      await _onDataRestored?.call();
    } finally {
      _exitBusy();
    }
  }

  Future<bool> restoreFromDrive() async {
    StagedBackup? staged;
    try {
      staged = await downloadAndStageDriveBackup();
      if (staged == null) {
        return false;
      }
      await commitDriveRestore(staged);
      staged = null;
      return true;
    } catch (e) {
      if (staged != null) {
        await archiveService.cleanupStaging(staged);
      }
      if (!_disposed && e is! AuthExpiredException) {
        state = state.copyWith(lastError: e.toString());
      }
      return false;
    }
  }

  Future<void> restoreFromLocalZip(
    StagedBackup staged, {
    bool uploadToDriveAfter = false,
  }) async {
    _debounceTimer?.cancel();
    _enterBusy();
    if (!_disposed) {
      state = state.copyWith(lastError: null);
    }
    try {
      final active = _activeUpload;
      if (active != null) {
        await active;
      }
      await archiveService.commitStagedRestore(staged);
      await _onDataRestored?.call();

      if (uploadToDriveAfter && state.isConnected) {
        await _setAutoBackupDeferred(false);
        await _uploadBackup();
      } else {
        // Suppress automatic Drive overwrite after local import until the user
        // explicitly taps Backup Now or confirms upload.
        if (state.accountEmail != null) {
          await _setAutoBackupDeferred(true);
        }
        await _setPendingBackup(false);
      }
    } finally {
      _exitBusy();
    }
  }

  void notifyDataChanged() {
    if (_disposed ||
        !state.isConnected ||
        !state.autoBackupEnabled ||
        state.isAutoBackupDeferred) {
      return;
    }
    _mutationSeq++;
    unawaited(_setPendingBackup(true));
    _debounceTimer?.cancel();
    _scheduleDebounce();
  }

  void _scheduleDebounce() {
    _debounceTimer = Timer(debounceDuration, () {
      unawaited(_tryAutoBackupNow());
    });
  }

  void _enterBusy() {
    _busyDepth++;
    if (!_disposed && !state.isBusy) {
      state = state.copyWith(isBusy: true);
    }
  }

  void _exitBusy() {
    if (_busyDepth > 0) {
      _busyDepth--;
    }
    if (_busyDepth == 0) {
      if (!_disposed && state.isBusy) {
        state = state.copyWith(isBusy: false);
      }
      if (_needsRetryAfterBusy) {
        _needsRetryAfterBusy = false;
        if (!_disposed &&
            state.isConnected &&
            state.autoBackupEnabled &&
            state.pendingBackup &&
            !state.isAutoBackupDeferred &&
            !(_debounceTimer?.isActive ?? false)) {
          _scheduleDebounce();
        }
      }
    }
  }

  Future<bool> _ensureSilentSignInIfNeeded({
    required bool requireOnline,
    bool? knownOnline,
  }) {
    final existing = _activeSilentSignIn;
    if (existing != null) {
      return existing;
    }
    final future = _runSilentSignInIfNeeded(
      requireOnline: requireOnline,
      knownOnline: knownOnline,
    );
    _activeSilentSignIn = future;
    future.whenComplete(() {
      if (identical(_activeSilentSignIn, future)) {
        _activeSilentSignIn = null;
      }
    });
    return future;
  }

  Future<bool> _runSilentSignInIfNeeded({
    required bool requireOnline,
    bool? knownOnline,
  }) async {
    if (!_needsSilentSignIn || _disposed || state.accountEmail == null) {
      return state.isConnected;
    }
    bool? resolvedOnline = knownOnline;
    if (requireOnline && resolvedOnline == null) {
      final connectivity = await _safeCheckConnectivity();
      resolvedOnline = connectivity.any(
        (result) => result != ConnectivityResult.none,
      );
      if (!resolvedOnline || _disposed || state.accountEmail == null) {
        return false;
      }
    }
    try {
      final email = await cloudClient.signInSilently();
      if (_disposed || state.accountEmail == null) {
        return false;
      }
      if (email == null) {
        final isOnline =
            resolvedOnline ??
            (await _safeCheckConnectivity()).any(
              (result) => result != ConnectivityResult.none,
            );
        if (isOnline && !_disposed && state.accountEmail != null) {
          _needsSilentSignIn = false;
          state = state.copyWith(needsReconnect: true, lastError: null);
        }
        return false;
      }
      _needsSilentSignIn = false;
      if (email != state.accountEmail) {
        await prefs.setString(prefAccountEmail, email);
      }
      if (!_disposed && state.accountEmail != null) {
        state = state.copyWith(
          accountEmail: email,
          needsReconnect: false,
          lastError: null,
        );
      }
      try {
        final remote = await cloudClient.getLatestBackupInfo();
        if (!_disposed && state.accountEmail != null) {
          state = state.copyWith(lastRemoteBackup: remote);
        }
      } on AuthExpiredException {
        if (!_disposed && state.accountEmail != null) {
          state = state.copyWith(needsReconnect: true, lastError: null);
        }
        return false;
      } catch (_) {
        // Keep session active when metadata refresh fails transiently.
      }
      return true;
    } on AuthExpiredException {
      _needsSilentSignIn = false;
      if (!_disposed && state.accountEmail != null) {
        state = state.copyWith(needsReconnect: true, lastError: null);
      }
      return false;
    } catch (_) {
      // Keep _needsSilentSignIn = true to retry on next resume or reconnect.
      return false;
    }
  }

  Future<void> _resumeSilentSignInAndMaybeBackup(
    List<ConnectivityResult> results,
  ) async {
    final ok = await _ensureSilentSignInIfNeeded(
      requireOnline: false,
      knownOnline: true,
    );
    if (!ok ||
        _disposed ||
        !state.isConnected ||
        !state.autoBackupEnabled ||
        !state.pendingBackup ||
        state.isAutoBackupDeferred ||
        state.isBusy) {
      return;
    }
    if (_canUploadOn(results, wifiOnly: state.wifiOnly)) {
      await _tryAutoBackupNow();
    }
  }

  Future<void> onAppPaused() async {
    if (_disposed) {
      return;
    }
    if (_debounceTimer?.isActive ?? false) {
      _debounceTimer!.cancel();
      if (state.isConnected &&
          state.autoBackupEnabled &&
          !state.isAutoBackupDeferred) {
        await _setPendingBackup(true);
      }
    } else if (state.pendingBackup) {
      await prefs.setBool(prefPendingBackup, true);
    }
  }

  Future<void> onAppResumed() async {
    if (_disposed || !state.isConnected || state.isBusy) {
      return;
    }
    if (_needsSilentSignIn) {
      final ok = await _ensureSilentSignInIfNeeded(requireOnline: true);
      if (!ok || _disposed || state.isBusy) {
        return;
      }
    }
    if (!state.autoBackupEnabled ||
        !state.pendingBackup ||
        state.isAutoBackupDeferred) {
      return;
    }
    await _tryAutoBackupNow();
  }

  Future<void> setAutoBackup(bool enabled) async {
    await prefs.setBool(prefAutoBackup, enabled);
    if (!enabled) {
      _debounceTimer?.cancel();
    }
    if (!_disposed) {
      state = state.copyWith(autoBackupEnabled: enabled);
    }
    if (enabled &&
        state.isConnected &&
        state.pendingBackup &&
        !state.isAutoBackupDeferred) {
      unawaited(_tryAutoBackupNow());
    }
  }

  Future<void> setWifiOnly(bool wifiOnly) async {
    await prefs.setBool(prefWifiOnly, wifiOnly);
    if (!_disposed) {
      state = state.copyWith(wifiOnly: wifiOnly);
    }
    if (!wifiOnly &&
        state.isConnected &&
        state.autoBackupEnabled &&
        state.pendingBackup &&
        !state.isAutoBackupDeferred) {
      unawaited(_tryAutoBackupNow());
    }
  }

  Future<void> _tryAutoBackupNow({bool alreadyHoldingBusy = false}) async {
    if (_disposed ||
        !state.isConnected ||
        !state.autoBackupEnabled ||
        !state.pendingBackup ||
        state.isAutoBackupDeferred ||
        (!alreadyHoldingBusy && state.isBusy)) {
      return;
    }

    final lastUpload = _lastUploadAt;
    if (lastUpload != null &&
        _now().difference(lastUpload) < minUploadInterval) {
      await _setPendingBackup(true);
      return;
    }

    final connectivity = await _safeCheckConnectivity();
    if (_disposed ||
        !state.isConnected ||
        !state.autoBackupEnabled ||
        !state.pendingBackup ||
        state.isAutoBackupDeferred ||
        (!alreadyHoldingBusy && state.isBusy)) {
      return;
    }
    if (!_canUploadOn(connectivity, wifiOnly: state.wifiOnly)) {
      await _setPendingBackup(true);
      return;
    }

    _enterBusy();
    try {
      await _uploadBackup();
    } finally {
      _exitBusy();
    }
  }

  Future<bool> _uploadBackup() {
    final existing = _activeUpload;
    if (existing != null) {
      return existing;
    }
    final future = _runUploadBackup();
    _activeUpload = future;
    future.whenComplete(() {
      if (identical(_activeUpload, future)) {
        _activeUpload = null;
      }
    });
    return future;
  }

  Future<bool> _runUploadBackup() async {
    final seqAtStart = _mutationSeq;
    final tempRoot = await _getTempDir();
    final tempZipPath = p.join(
      tempRoot.path,
      'drive_upload_${DateTime.now().microsecondsSinceEpoch}_${_tempCounter++}.zip',
    );
    try {
      final appVersion = await _getAppVersion();
      final zipFile = await archiveService.buildBackupZip(
        outputPath: tempZipPath,
        appVersion: appVersion,
      );
      final entryCount = await _readEntryCountFromZip(zipFile.path);
      final createdAtMs = _now().millisecondsSinceEpoch;

      await cloudClient.uploadBackupWithRotation(
        zipFile,
        entryCount: entryCount,
        createdAtMs: createdAtMs,
      );

      final hadPreviousRemote = state.lastRemoteBackup != null;
      final completedAt = _now();
      _lastUploadAt = completedAt;
      await prefs.setInt(prefLastUploadMs, completedAt.millisecondsSinceEpoch);

      BackupInfo updatedRemote = BackupInfo(
        createdAtMs: createdAtMs,
        entryCount: entryCount,
        hasPrevBackup: hadPreviousRemote,
      );
      try {
        final refreshed = await cloudClient.getLatestBackupInfo();
        if (refreshed != null) {
          updatedRemote = refreshed;
        }
      } catch (_) {
        // Upload already succeeded; keep synthesized metadata.
      }

      final hasNewerMutations = _mutationSeq != seqAtStart;
      await prefs.setBool(prefPendingBackup, hasNewerMutations);
      if (!_disposed) {
        state = state.copyWith(
          needsReconnect: false,
          pendingBackup: hasNewerMutations,
          lastRemoteBackup: updatedRemote,
          lastError: null,
        );
      }
      if (hasNewerMutations &&
          !_disposed &&
          state.isConnected &&
          state.autoBackupEnabled &&
          !state.isAutoBackupDeferred) {
        _needsRetryAfterBusy = true;
      }
      return true;
    } on AuthExpiredException {
      await _setPendingBackup(true);
      if (!_disposed) {
        state = state.copyWith(
          needsReconnect: true,
          pendingBackup: true,
          lastError: null,
        );
      }
      return false;
    } catch (e) {
      await _setPendingBackup(true);
      if (!_disposed) {
        state = state.copyWith(
          pendingBackup: true,
          lastError: e.toString(),
        );
      }
      return false;
    } finally {
      await _deleteFileBestEffort(tempZipPath);
    }
  }

  void _ensureConnectivitySubscription() {
    if (_disposed || _connectivitySub != null) {
      return;
    }
    final stream = _connectivityStream;
    if (stream == null) {
      return;
    }
    try {
      _connectivitySub = stream.listen(
        (results) {
          if (_disposed || !state.isConnected || state.isBusy) {
            return;
          }
          final isOnline = results.any(
            (result) => result != ConnectivityResult.none,
          );
          if (_needsSilentSignIn) {
            if (isOnline) {
              unawaited(_resumeSilentSignInAndMaybeBackup(results));
            }
            return;
          }
          if (!state.autoBackupEnabled ||
              !state.pendingBackup ||
              state.isAutoBackupDeferred) {
            return;
          }
          if (_canUploadOn(results, wifiOnly: state.wifiOnly)) {
            unawaited(_tryAutoBackupNow());
          }
        },
        onError: (_) {
          // Connectivity stream errors must never disrupt offline usage.
        },
      );
    } catch (_) {
      // Plugin may be unavailable in tests/unsupported platforms.
    }
  }

  Future<void> _setAutoBackupDeferred(bool value) async {
    await prefs.setBool(prefAutoBackupDeferred, value);
    if (!_disposed && state.isAutoBackupDeferred != value) {
      state = state.copyWith(isAutoBackupDeferred: value);
    }
  }

  Future<void> _setPendingBackup(bool value) async {
    await prefs.setBool(prefPendingBackup, value);
    if (!_disposed && state.pendingBackup != value) {
      state = state.copyWith(pendingBackup: value);
    }
  }

  Future<List<ConnectivityResult>> _safeCheckConnectivity() async {
    try {
      return await _checkConnectivity();
    } catch (_) {
      return const <ConnectivityResult>[ConnectivityResult.none];
    }
  }

  static Future<int> _readEntryCountFromZip(String zipPath) async {
    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeStream(
        input,
        verify: false,
        throwOnError: true,
      );
      final manifestEntry = archive.findFile('manifest.json');
      if (manifestEntry == null) {
        throw const FormatException(
          'Built backup archive is missing manifest.json.',
        );
      }
      final bytes = manifestEntry.readBytes();
      if (bytes == null) {
        throw const FormatException(
          'Could not read manifest.json from built backup archive.',
        );
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('manifest.json must be a JSON object.');
      }
      return BackupManifest.fromJson(decoded).entryCount;
    } finally {
      await input.close();
    }
  }

  static bool _canUploadOn(
    List<ConnectivityResult> results, {
    required bool wifiOnly,
  }) {
    if (results.isEmpty ||
        results.every((result) => result == ConnectivityResult.none)) {
      return false;
    }
    if (wifiOnly) {
      return results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
    }
    return results.any((result) => result != ConnectivityResult.none);
  }

  static Future<void> _deleteFileBestEffort(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }
}

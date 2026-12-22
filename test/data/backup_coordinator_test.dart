import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path/path.dart' as p;
import 'package:scenema/data/backup/backup_archive_service.dart';
import 'package:scenema/data/backup/backup_coordinator.dart';
import 'package:scenema/data/backup/backup_models.dart';
import 'package:scenema/data/backup/cloud_backup_client.dart';
import 'package:scenema/data/backup/google_drive_backup_service.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MediaEntry _makeEntry({required String id, required String title}) {
  return MediaEntry(
    id: id,
    mediaType: MediaType.movie,
    title: title,
    userRating: 8.5,
    watchStatus: WatchStatus.watched,
    watchedDate: '2026-12-01',
    createdAt: 1700000000000,
    updatedAt: 1700000000000,
  );
}

class _FakeCloudBackupClient implements CloudBackupClient {
  String? interactiveEmail = 'safin@example.com';
  String? silentEmail = 'safin@example.com';
  bool throwAuthExpiredOnSilent = false;
  bool throwAuthExpiredOnUpload = false;
  bool throwAuthExpiredOnGetLatest = false;
  BackupInfo? remoteLatest;
  File? downloadableZip;

  int signOutCalls = 0;
  int uploadCalls = 0;
  int downloadCalls = 0;
  int? lastUploadedEntryCount;
  int? lastUploadedCreatedAtMs;
  String? lastDownloadedFileId;

  @override
  Future<String?> signInInteractive() async => interactiveEmail;

  @override
  Future<String?> signInSilently() async {
    if (throwAuthExpiredOnSilent) {
      throw const AuthExpiredException('Silent session expired');
    }
    return silentEmail;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }

  @override
  Future<BackupInfo?> getLatestBackupInfo() async {
    if (throwAuthExpiredOnGetLatest) {
      throw const AuthExpiredException('Token expired');
    }
    return remoteLatest;
  }

  @override
  Future<void> uploadBackupWithRotation(
    File zipFile, {
    required int entryCount,
    required int createdAtMs,
  }) async {
    if (throwAuthExpiredOnUpload) {
      throw const AuthExpiredException('Upload rejected (401)');
    }
    uploadCalls++;
    lastUploadedEntryCount = entryCount;
    lastUploadedCreatedAtMs = createdAtMs;
    remoteLatest = BackupInfo(
      fileId: 'latest-$uploadCalls',
      createdAtMs: createdAtMs,
      entryCount: entryCount,
      hasPrevBackup: remoteLatest != null,
    );
  }

  @override
  Future<File> downloadBackup(String fileId, String destinationPath) async {
    downloadCalls++;
    lastDownloadedFileId = fileId;
    final src = downloadableZip;
    if (src == null) {
      throw StateError('No downloadable zip configured.');
    }
    await File(destinationPath).parent.create(recursive: true);
    return src.copy(destinationPath);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late Directory cacheDir;
  late DatabaseHelper dbHelper;
  late MediaRepository mediaRepo;
  late PosterStorageService posterService;
  late BackupArchiveService archiveService;
  late _FakeCloudBackupClient fakeCloud;
  late SharedPreferences prefs;
  late DateTime fakeNow;
  late List<ConnectivityResult> connectivityResults;
  late StreamController<List<ConnectivityResult>> connectivityController;
  late int restoredCallbackCalls;

  BackupCoordinator createCoordinator({
    Duration debounceDuration = const Duration(milliseconds: 40),
    Duration minUploadInterval = const Duration(minutes: 5),
  }) {
    return BackupCoordinator(
      cloudClient: fakeCloud,
      archiveService: archiveService,
      mediaRepository: mediaRepo,
      prefs: prefs,
      now: () => fakeNow,
      checkConnectivity: () async => connectivityResults,
      connectivityStream: connectivityController.stream,
      debounceDuration: debounceDuration,
      minUploadInterval: minUploadInterval,
      onDataRestored: () async {
        restoredCallbackCalls++;
      },
      getTempDir: () async => cacheDir,
      getAppVersion: () async => '1.0.0',
    );
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('scenema_coord_test_');
    cacheDir = Directory(p.join(tempDir.path, 'cache'));
    await cacheDir.create(recursive: true);

    dbHelper = DatabaseHelper(
      dbPath: p.join(tempDir.path, 'scenema.db'),
      databaseFactory: databaseFactoryFfi,
    );
    mediaRepo = MediaRepository(dbHelper);
    posterService = PosterStorageService(
      postersDirPath: p.join(tempDir.path, 'posters'),
    );
    archiveService = BackupArchiveService(
      databaseHelper: dbHelper,
      mediaRepository: mediaRepo,
      posterStorageService: posterService,
      getTempDir: () async => cacheDir,
      validationDatabaseFactory: databaseFactoryFfi,
    );
    fakeCloud = _FakeCloudBackupClient();
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    prefs = await SharedPreferences.getInstance();
    fakeNow = DateTime.utc(2026, 12, 22, 10, 0, 0);
    connectivityResults = <ConnectivityResult>[ConnectivityResult.wifi];
    connectivityController =
        StreamController<List<ConnectivityResult>>.broadcast();
    restoredCallbackCalls = 0;
  });

  tearDown(() async {
    await connectivityController.close();
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'connect_with_empty_local_and_existing_remote_offers_restore_without_uploading',
    () async {
      fakeCloud.remoteLatest = const BackupInfo(
        fileId: 'remote-1',
        createdAtMs: 1766300000000,
        entryCount: 12,
        hasPrevBackup: true,
      );
      final coordinator = createCoordinator();
      addTearDown(coordinator.dispose);

      final outcome = await coordinator.connectAccount();

      expect(outcome, DriveConnectOutcome.remoteAvailableForEmptyLocal);
      expect(fakeCloud.uploadCalls, 0);
      expect(coordinator.state.accountEmail, isNull);
      expect(coordinator.state.isConnected, isFalse);
      expect(coordinator.pendingRemoteBackup?.entryCount, 12);
      expect(coordinator.pendingRemoteBackup?.hasPrevBackup, isTrue);
      expect(prefs.getString('drive_account_email'), isNull);

      // Cancelling the empty-local offer signs out without persisting account
      // or arming auto-backup.
      await coordinator.cancelPendingConnect();
      expect(fakeCloud.signOutCalls, 1);
      expect(fakeCloud.uploadCalls, 0);
      expect(coordinator.state.accountEmail, isNull);
      expect(prefs.getString('drive_account_email'), isNull);
      expect(coordinator.pendingRemoteBackup, isNull);
      coordinator.notifyDataChanged();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(fakeCloud.uploadCalls, 0);
    },
  );

  test(
    'connect_with_nonempty_local_and_existing_remote_returns_conflict_and_never_overwrites',
    () async {
      await mediaRepo.upsertEntry(_makeEntry(id: 'local-1', title: 'Dune'));
      fakeCloud.remoteLatest = const BackupInfo(
        fileId: 'remote-1',
        createdAtMs: 1766300000000,
        entryCount: 7,
      );
      final coordinator = createCoordinator();
      addTearDown(coordinator.dispose);

      final outcome = await coordinator.connectAccount();

      expect(outcome, DriveConnectOutcome.conflictNeedsChoice);
      expect(fakeCloud.uploadCalls, 0);
      expect(coordinator.state.accountEmail, isNull);
      expect(prefs.getString('drive_account_email'), isNull);
      expect(coordinator.pendingRemoteBackup?.entryCount, 7);

      // Cancel signs out without persisting account or uploading.
      await coordinator.cancelPendingConnect();
      expect(fakeCloud.signOutCalls, 1);
      expect(fakeCloud.uploadCalls, 0);
      expect(coordinator.state.accountEmail, isNull);
      expect(prefs.getString('drive_account_email'), isNull);
      expect(coordinator.pendingRemoteBackup, isNull);

      // Re-connect and explicitly choose local -> uploads with rotation.
      final retryOutcome = await coordinator.connectAccount();
      expect(retryOutcome, DriveConnectOutcome.conflictNeedsChoice);
      expect(fakeCloud.uploadCalls, 0);

      final uploaded = await coordinator.resolveConflictUseLocal();
      expect(uploaded, isTrue);
      expect(fakeCloud.uploadCalls, 1);
      expect(fakeCloud.lastUploadedEntryCount, 1);
      expect(coordinator.state.accountEmail, 'safin@example.com');
      expect(coordinator.state.lastRemoteBackup?.hasPrevBackup, isTrue);
      expect(prefs.getString('drive_account_email'), 'safin@example.com');
    },
  );

  test(
    'auto_backup_respects_wifi_only_30s_debounce_and_5m_throttle',
    () async {
      await mediaRepo.upsertEntry(_makeEntry(id: 'e1', title: 'Arrival'));
      final coordinator = createCoordinator(
        debounceDuration: const Duration(milliseconds: 50),
        minUploadInterval: const Duration(minutes: 5),
      );
      addTearDown(coordinator.dispose);

      final outcome = await coordinator.connectAccount();
      expect(outcome, DriveConnectOutcome.connectedAndUploaded);
      expect(fakeCloud.uploadCalls, 1);

      // Mobile data with wifiOnly == true skips upload and keeps pending.
      fakeNow = fakeNow.add(const Duration(minutes: 6));
      connectivityResults = <ConnectivityResult>[ConnectivityResult.mobile];
      coordinator.notifyDataChanged();
      coordinator.notifyDataChanged();
      await Future<void>.delayed(const Duration(milliseconds: 110));

      expect(fakeCloud.uploadCalls, 1);
      expect(coordinator.state.pendingBackup, isTrue);
      expect(prefs.getBool('drive_pending_backup'), isTrue);

      // Rapid edits on Wi-Fi collapse into 1 upload after debounce.
      connectivityResults = <ConnectivityResult>[ConnectivityResult.wifi];
      coordinator.notifyDataChanged();
      coordinator.notifyDataChanged();
      coordinator.notifyDataChanged();
      await Future<void>.delayed(const Duration(milliseconds: 110));

      expect(fakeCloud.uploadCalls, 2);
      expect(coordinator.state.pendingBackup, isFalse);

      // Second edit within 5m throttle defers upload and marks pendingBackup.
      fakeNow = fakeNow.add(const Duration(minutes: 2));
      coordinator.notifyDataChanged();
      await Future<void>.delayed(const Duration(milliseconds: 110));

      expect(fakeCloud.uploadCalls, 2);
      expect(coordinator.state.pendingBackup, isTrue);

      // Once 5m elapses, connectivity regain/resume retries and succeeds.
      fakeNow = fakeNow.add(const Duration(minutes: 4));
      await coordinator.onAppResumed();

      expect(fakeCloud.uploadCalls, 3);
      expect(coordinator.state.pendingBackup, isFalse);
    },
  );

  test(
    'auth_expired_sets_needsReconnect_and_pendingBackup_without_throwing',
    () async {
      await mediaRepo.upsertEntry(_makeEntry(id: 'e1', title: 'Inception'));
      final coordinator = createCoordinator();
      addTearDown(coordinator.dispose);

      await coordinator.connectAccount();
      expect(coordinator.state.isConnected, isTrue);

      // Upload auth expiry sets needsReconnect + pendingBackup without throwing.
      fakeCloud.throwAuthExpiredOnUpload = true;
      final ok = await coordinator.backupNow();
      expect(ok, isFalse);
      expect(coordinator.state.needsReconnect, isTrue);
      expect(coordinator.state.pendingBackup, isTrue);
      expect(coordinator.state.isConnected, isFalse);
      expect(prefs.getBool('drive_pending_backup'), isTrue);

      // Silent sign-in auth expiry on init sets needsReconnect without throwing.
      SharedPreferences.setMockInitialValues(<String, Object>{
        'drive_account_email': 'safin@example.com',
      });
      prefs = await SharedPreferences.getInstance();
      fakeCloud.throwAuthExpiredOnSilent = true;
      final freshCoordinator = createCoordinator();
      addTearDown(freshCoordinator.dispose);

      await freshCoordinator.init();
      expect(freshCoordinator.state.needsReconnect, isTrue);
      expect(freshCoordinator.state.accountEmail, 'safin@example.com');
    },
  );

  test(
    'post_local_import_does_not_auto_overwrite_drive_silently',
    () async {
      // Build a valid local backup zip from a separate database.
      final srcDir = Directory(p.join(tempDir.path, 'import_src'));
      final srcDbHelper = DatabaseHelper(
        dbPath: p.join(srcDir.path, 'scenema.db'),
        databaseFactory: databaseFactoryFfi,
      );
      final srcRepo = MediaRepository(srcDbHelper);
      final srcPosters = PosterStorageService(
        postersDirPath: p.join(srcDir.path, 'posters'),
      );
      final srcService = BackupArchiveService(
        databaseHelper: srcDbHelper,
        mediaRepository: srcRepo,
        posterStorageService: srcPosters,
        getTempDir: () async => cacheDir,
        validationDatabaseFactory: databaseFactoryFfi,
      );
      await srcRepo.upsertEntry(_makeEntry(id: 'imp-1', title: 'Interstellar'));
      final zipPath = p.join(tempDir.path, 'local_import.zip');
      await srcService.buildBackupZip(outputPath: zipPath, appVersion: '1.0.0');
      await srcDbHelper.close();

      await mediaRepo.upsertEntry(_makeEntry(id: 'orig-1', title: 'Tenet'));
      final coordinator = createCoordinator(
        debounceDuration: const Duration(milliseconds: 30),
        minUploadInterval: Duration.zero,
      );
      addTearDown(coordinator.dispose);

      await coordinator.connectAccount();
      expect(fakeCloud.uploadCalls, 1);

      // Schedule a pending debounce before local import; import must cancel it
      // and suppress automatic Drive overwrite.
      final staged = await archiveService.stageAndValidateZip(zipPath);
      coordinator.notifyDataChanged();
      await coordinator.restoreFromLocalZip(staged);

      expect(restoredCallbackCalls, 1);
      expect((await mediaRepo.getById('imp-1'))?.title, 'Interstellar');

      coordinator.notifyDataChanged();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(fakeCloud.uploadCalls, 1);
      expect(coordinator.state.pendingBackup, isFalse);
      expect(coordinator.isAutoBackupDeferred, isTrue);

      // Explicit manual Backup Now overrides deferral and uploads.
      final manualOk = await coordinator.backupNow();
      expect(manualOk, isTrue);
      expect(fakeCloud.uploadCalls, 2);
      expect(coordinator.isAutoBackupDeferred, isFalse);
      expect(prefs.getBool('drive_auto_backup_deferred'), isFalse);
    },
  );

  test(
    'post_local_import_deferral_persists_across_restart_until_backupNow',
    () async {
      final srcDir = Directory(p.join(tempDir.path, 'import_restart_src'));
      final srcDbHelper = DatabaseHelper(
        dbPath: p.join(srcDir.path, 'scenema.db'),
        databaseFactory: databaseFactoryFfi,
      );
      final srcRepo = MediaRepository(srcDbHelper);
      final srcPosters = PosterStorageService(
        postersDirPath: p.join(srcDir.path, 'posters'),
      );
      final srcService = BackupArchiveService(
        databaseHelper: srcDbHelper,
        mediaRepository: srcRepo,
        posterStorageService: srcPosters,
        getTempDir: () async => cacheDir,
        validationDatabaseFactory: databaseFactoryFfi,
      );
      await srcRepo.upsertEntry(_makeEntry(id: 'r-1', title: 'Memento'));
      final zipPath = p.join(tempDir.path, 'restart_import.zip');
      await srcService.buildBackupZip(outputPath: zipPath, appVersion: '1.0.0');
      await srcDbHelper.close();

      await mediaRepo.upsertEntry(_makeEntry(id: 'o-1', title: 'Prestige'));
      final firstCoordinator = createCoordinator(
        debounceDuration: const Duration(milliseconds: 30),
        minUploadInterval: Duration.zero,
      );
      await firstCoordinator.connectAccount();
      expect(fakeCloud.uploadCalls, 1);

      final staged = await archiveService.stageAndValidateZip(zipPath);
      await firstCoordinator.restoreFromLocalZip(staged);
      expect(firstCoordinator.state.isAutoBackupDeferred, isTrue);
      expect(prefs.getBool('drive_auto_backup_deferred'), isTrue);
      firstCoordinator.dispose();

      // Recreate coordinator from the same SharedPreferences (simulated restart).
      final restarted = createCoordinator(
        debounceDuration: const Duration(milliseconds: 30),
        minUploadInterval: Duration.zero,
      );
      addTearDown(restarted.dispose);
      expect(restarted.state.isAutoBackupDeferred, isTrue);
      await restarted.init();
      restarted.notifyDataChanged();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(fakeCloud.uploadCalls, 1);
      expect(restarted.state.pendingBackup, isFalse);

      // Manual Backup Now clears persisted deferral and uploads.
      expect(await restarted.backupNow(), isTrue);
      expect(restarted.state.isAutoBackupDeferred, isFalse);
      expect(prefs.getBool('drive_auto_backup_deferred'), isFalse);
      expect(fakeCloud.uploadCalls, 2);
    },
  );

  test(
    'init_silent_null_marks_needsReconnect_only_when_online',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'drive_account_email': 'safin@example.com',
        'drive_pending_backup': true,
      });
      prefs = await SharedPreferences.getInstance();
      fakeCloud.silentEmail = null;

      // Offline cold start must not show a false session-expired banner.
      connectivityResults = <ConnectivityResult>[ConnectivityResult.none];
      final offlineCoord = createCoordinator();
      addTearDown(offlineCoord.dispose);
      await offlineCoord.init();
      expect(offlineCoord.state.needsReconnect, isFalse);
      expect(offlineCoord.state.pendingBackup, isTrue);

      // Online cold start with missing silent auth marks needsReconnect.
      connectivityResults = <ConnectivityResult>[ConnectivityResult.wifi];
      final onlineCoord = createCoordinator();
      addTearDown(onlineCoord.dispose);
      await onlineCoord.init();
      expect(onlineCoord.state.needsReconnect, isTrue);
      expect(onlineCoord.state.pendingBackup, isTrue);
      expect(onlineCoord.state.isConnected, isFalse);
    },
  );

  test(
    'reconnect_same_expired_account_skips_conflict_while_different_account_prompts',
    () async {
      await mediaRepo.upsertEntry(_makeEntry(id: 'loc-1', title: 'Dune'));
      SharedPreferences.setMockInitialValues(<String, Object>{
        'drive_account_email': 'Safin@Example.com',
        'drive_pending_backup': true,
      });
      prefs = await SharedPreferences.getInstance();
      fakeCloud.throwAuthExpiredOnSilent = true;
      fakeCloud.remoteLatest = const BackupInfo(
        fileId: 'remote-1',
        createdAtMs: 1766300000000,
        entryCount: 5,
      );

      final coordinator = createCoordinator();
      addTearDown(coordinator.dispose);
      await coordinator.init();
      expect(coordinator.state.needsReconnect, isTrue);

      // Different account must still trigger explicit conflict dialog.
      fakeCloud.interactiveEmail = 'other@example.com';
      final diffOutcome = await coordinator.connectAccount();
      expect(diffOutcome, DriveConnectOutcome.conflictNeedsChoice);
      expect(fakeCloud.uploadCalls, 0);
      await coordinator.cancelPendingConnect();

      // Same expired account (case-insensitive) reconnects in 1 tap and retries
      // pending backup (rotating latest -> prev) without conflict dialog.
      fakeCloud.interactiveEmail = 'safin@example.com';
      final sameOutcome = await coordinator.connectAccount();
      expect(sameOutcome, DriveConnectOutcome.connectedAndUploaded);
      expect(coordinator.state.needsReconnect, isFalse);
      expect(coordinator.state.isConnected, isTrue);
      expect(fakeCloud.uploadCalls, 1);
      expect(coordinator.state.lastRemoteBackup?.hasPrevBackup, isTrue);
      expect(coordinator.state.pendingBackup, isFalse);
    },
  );

  test(
    'isAuthExpiredApiError_distinguishes_401_and_auth_403_from_quota_and_rate_limits',
    () {
      expect(
        GoogleDriveBackupService.isAuthExpiredApiError(
          drive.DetailedApiRequestError(401, 'Unauthorized'),
        ),
        isTrue,
      );
      expect(
        GoogleDriveBackupService.isAuthExpiredApiError(
          drive.DetailedApiRequestError(
            403,
            'Insufficient permissions',
            jsonResponse: <String, dynamic>{
              'error': <String, dynamic>{
                'errors': <Map<String, dynamic>>[
                  <String, dynamic>{'reason': 'insufficientPermissions'},
                ],
              },
            },
          ),
        ),
        isTrue,
      );
      expect(
        GoogleDriveBackupService.isAuthExpiredApiError(
          drive.DetailedApiRequestError(
            403,
            'Request had insufficient authentication scopes.',
            jsonResponse: <String, dynamic>{
              'error': <String, dynamic>{
                'errors': <Map<String, dynamic>>[
                  <String, dynamic>{'reason': 'forbidden'},
                ],
              },
            },
          ),
        ),
        isTrue,
      );
      expect(
        GoogleDriveBackupService.isAuthExpiredApiError(
          drive.DetailedApiRequestError(
            403,
            'Insufficient scope',
            jsonResponse: <String, dynamic>{
              'error': <String, dynamic>{
                'details': <Map<String, dynamic>>[
                  <String, dynamic>{'reason': 'ACCESS_TOKEN_SCOPE_INSUFFICIENT'},
                ],
              },
            },
          ),
        ),
        isTrue,
      );
      expect(
        GoogleDriveBackupService.isAuthExpiredApiError(
          drive.DetailedApiRequestError(
            403,
            'User Rate Limit Exceeded',
            jsonResponse: <String, dynamic>{
              'error': <String, dynamic>{
                'errors': <Map<String, dynamic>>[
                  <String, dynamic>{'reason': 'userRateLimitExceeded'},
                ],
              },
            },
          ),
        ),
        isFalse,
      );
      expect(
        GoogleDriveBackupService.isAuthExpiredApiError(
          drive.DetailedApiRequestError(
            403,
            "The user's Drive storage quota has been exceeded.",
            jsonResponse: <String, dynamic>{
              'error': <String, dynamic>{
                'errors': <Map<String, dynamic>>[
                  <String, dynamic>{'reason': 'storageQuotaExceeded'},
                ],
              },
            },
          ),
        ),
        isFalse,
      );
      expect(
        GoogleDriveBackupService.isAuthExpiredApiError(
          drive.DetailedApiRequestError(
            403,
            'Rate Limit Exceeded',
            jsonResponse: <String, dynamic>{
              'error': <String, dynamic>{
                'errors': <Map<String, dynamic>>[
                  <String, dynamic>{'reason': 'rateLimitExceeded'},
                ],
              },
            },
          ),
        ),
        isFalse,
      );
      expect(
        GoogleDriveBackupService.isAuthExpiredApiError(
          drive.DetailedApiRequestError(500, 'Internal error'),
        ),
        isFalse,
      );
    },
  );

  test(
    'app_paused_persists_pending_backup_and_resumed_retries',
    () async {
      await mediaRepo.upsertEntry(_makeEntry(id: 'e1', title: 'Oppenheimer'));
      final coordinator = createCoordinator(
        debounceDuration: const Duration(seconds: 30),
        minUploadInterval: const Duration(minutes: 5),
      );
      addTearDown(coordinator.dispose);

      await coordinator.connectAccount();
      expect(fakeCloud.uploadCalls, 1);

      // Data changed starts a long 30s debounce; app pauses before it fires.
      fakeNow = fakeNow.add(const Duration(minutes: 10));
      coordinator.notifyDataChanged();
      await coordinator.onAppPaused();

      expect(coordinator.state.pendingBackup, isTrue);
      expect(prefs.getBool('drive_pending_backup'), isTrue);
      expect(fakeCloud.uploadCalls, 1);

      // Simulate restart/resume: pending flag survives and triggers retry.
      await coordinator.onAppResumed();
      expect(fakeCloud.uploadCalls, 2);
      expect(coordinator.state.pendingBackup, isFalse);
      expect(prefs.getBool('drive_pending_backup'), isFalse);
    },
  );
}

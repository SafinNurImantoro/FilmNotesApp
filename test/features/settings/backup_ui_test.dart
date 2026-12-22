import 'dart:io';

import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:scenema/core/providers/app_providers.dart';
import 'package:scenema/core/theme/app_theme.dart';
import 'package:scenema/data/backup/backup_archive_service.dart';
import 'package:scenema/data/backup/backup_coordinator.dart';
import 'package:scenema/data/backup/backup_models.dart';
import 'package:scenema/data/backup/cloud_backup_client.dart';
import 'package:scenema/data/backup/local_backup_controller.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:scenema/features/onboarding/welcome_screen.dart';
import 'package:scenema/features/settings/settings_screen.dart';
import 'package:scenema/features/settings/widgets/drive_conflict_dialog.dart';
import 'package:scenema/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MediaEntry _makeEntry({required String id, required String title}) {
  return MediaEntry(
    id: id,
    mediaType: MediaType.movie,
    title: title,
    userRating: 9.0,
    watchStatus: WatchStatus.watched,
    watchedDate: '2026-12-01',
    createdAt: 1700000000000,
    updatedAt: 1700000000000,
  );
}

base class _FakePlatformFile extends PlatformFile {
  _FakePlatformFile({required this.name, required this._filePath});

  @override
  final String name;

  final String _filePath;

  @override
  String? get path => _filePath;

  @override
  Uri get uri => Uri.file(_filePath);

  @override
  XFile get xFile => XFile(_filePath);

  @override
  Future<int?> length() async => File(_filePath).length();

  @override
  int? lengthSync() => File(_filePath).lengthSync();

  @override
  Future<Uint8List> readAsBytes() async => File(_filePath).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() =>
      File(_filePath).openRead().map(Uint8List.fromList);
}

class _FakeCloudClient implements CloudBackupClient {
  String? interactiveEmail = 'safin@example.com';
  String? silentEmail = 'safin@example.com';
  bool throwAuthExpiredOnSilent = false;
  BackupInfo? remoteLatest;
  File? downloadableZip;
  int uploadCalls = 0;
  int signInInteractiveCalls = 0;
  int downloadCalls = 0;

  @override
  Future<String?> signInInteractive() async {
    signInInteractiveCalls++;
    return interactiveEmail;
  }

  @override
  Future<String?> signInSilently() async {
    if (throwAuthExpiredOnSilent) {
      throw const AuthExpiredException();
    }
    return silentEmail;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<BackupInfo?> getLatestBackupInfo() async => remoteLatest;

  @override
  Future<void> uploadBackupWithRotation(
    File zipFile, {
    required int entryCount,
    required int createdAtMs,
  }) async {
    uploadCalls++;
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
    final src = downloadableZip;
    if (src == null) {
      throw StateError('No zip configured');
    }
    await File(destinationPath).parent.create(recursive: true);
    return src.copy(destinationPath);
  }
}

Future<File> _buildSampleBackupZip({
  required Directory rootDir,
  required Directory cacheDir,
  required String filename,
  required MediaEntry entry,
}) async {
  final srcDir = Directory(p.join(rootDir.path, 'src_${entry.id}'));
  final dbHelper = DatabaseHelper(
    dbPath: p.join(srcDir.path, 'scenema.db'),
    databaseFactory: databaseFactoryFfi,
  );
  final repo = MediaRepository(dbHelper);
  final posters = PosterStorageService(
    postersDirPath: p.join(srcDir.path, 'posters'),
  );
  final service = BackupArchiveService(
    databaseHelper: dbHelper,
    mediaRepository: repo,
    posterStorageService: posters,
    getTempDir: () async => cacheDir,
    validationDatabaseFactory: databaseFactoryFfi,
  );
  await repo.upsertEntry(entry);
  final zipPath = p.join(rootDir.path, filename);
  final zipFile = await service.buildBackupZip(
    outputPath: zipPath,
    appVersion: '1.0.0',
  );
  await dbHelper.close();
  return zipFile;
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
  late _FakeCloudClient fakeCloud;
  late SharedPreferences prefs;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('scenema_backup_ui_test_');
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
    fakeCloud = _FakeCloudClient();
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() async {
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  List<Override> buildOverrides({
    LocalBackupController? localController,
    BackupCoordinator Function()? coordinatorBuilder,
  }) {
    return <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      databaseHelperProvider.overrideWithValue(dbHelper),
      posterStorageServiceProvider.overrideWithValue(posterService),
      tempDirectoryProvider.overrideWithValue(() async => cacheDir),
      backupArchiveServiceProvider.overrideWithValue(archiveService),
      cloudBackupClientProvider.overrideWithValue(fakeCloud),
      appVersionProvider.overrideWith((ref) async => '1.0.0'),
      if (localController != null)
        localBackupControllerProvider.overrideWithValue(localController),
      backupCoordinatorProvider.overrideWith((ref) {
        if (coordinatorBuilder != null) {
          return coordinatorBuilder();
        }
        return BackupCoordinator(
          cloudClient: fakeCloud,
          archiveService: archiveService,
          mediaRepository: mediaRepo,
          prefs: prefs,
          checkConnectivity: () async => <ConnectivityResult>[
            ConnectivityResult.wifi,
          ],
          getTempDir: () async => cacheDir,
          getAppVersion: () async => '1.0.0',
          onDataRestored: () async {
            ref.read(dataVersionProvider.notifier).state++;
          },
        );
      }),
    ];
  }

  Widget wrapApp(Widget child, List<Override> overrides) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          ...AppLocalizations.localizationsDelegates,
          FlutterQuillLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  testWidgets(
    'welcome_drive_connect_offers_1tap_restore_on_empty_local_db',
    (tester) async {
      final zip = (await tester.runAsync(
        () => _buildSampleBackupZip(
          rootDir: tempDir,
          cacheDir: cacheDir,
          filename: 'remote_welcome.zip',
          entry: _makeEntry(id: 'w-1', title: 'Spirited Away'),
        ),
      ))!;
      fakeCloud.downloadableZip = zip;
      fakeCloud.remoteLatest = const BackupInfo(
        fileId: 'remote-welcome',
        createdAtMs: 1766328000000,
        entryCount: 1,
      );

      final overrides = buildOverrides();
      await tester.pumpWidget(wrapApp(const WelcomeScreen(), overrides));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Connect Google Drive'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (find.text('Backup Found').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();

      expect(find.text('Backup Found'), findsOneWidget);
      expect(
        find.text(
          'We found a Google Drive backup with 1 entries. Restore it now?',
        ),
        findsOneWidget,
      );
      expect(fakeCloud.uploadCalls, 0);

      await tester.tap(find.text('Restore from Drive'));
      await tester.pump();
      for (var i = 0; i < 120; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
        if (prefs.getBool('onboarding_complete') == true ||
            find.byType(SnackBar).evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsNothing,
          reason: 'Restore still in progress; SnackBar='
              '${find.byType(SnackBar).evaluate()}');
      await tester.pumpAndSettle();

      expect(fakeCloud.downloadCalls, 1);
      expect(fakeCloud.uploadCalls, 0);
      expect((await tester.runAsync(() => mediaRepo.getById('w-1')))?.title,
          'Spirited Away');
      expect(prefs.getBool('onboarding_complete'), isTrue);
      expect(prefs.getString('drive_account_email'), 'safin@example.com');
    },
  );

  testWidgets(
    'welcome_drive_cancel_empty_local_restore_does_not_persist_or_complete_onboarding',
    (tester) async {
      fakeCloud.remoteLatest = const BackupInfo(
        fileId: 'remote-welcome-cancel',
        createdAtMs: 1766328000000,
        entryCount: 3,
      );

      final overrides = buildOverrides();
      await tester.pumpWidget(wrapApp(const WelcomeScreen(), overrides));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Connect Google Drive'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (find.text('Backup Found').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(fakeCloud.uploadCalls, 0);
      expect(fakeCloud.downloadCalls, 0);
      expect(prefs.getString('drive_account_email'), isNull);
      expect(prefs.getBool('onboarding_complete'), isNot(true));
      expect(find.byType(WelcomeScreen), findsOneWidget);
    },
  );

  testWidgets(
    'drive_conflict_dialog_renders_counts_prev_note_and_returns_all_choices',
    (tester) async {
      DriveConflictChoice? picked = DriveConflictChoice.keepLocalToDrive;
      const remoteInfo = BackupInfo(
        fileId: 'r-1',
        createdAtMs: 1766328000000,
        entryCount: 9,
        hasPrevBackup: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  picked = await DriveConflictDialog.show(
                    context,
                    localCount: 3,
                    remoteInfo: remoteInfo,
                  );
                },
                child: const Text('Open Conflict'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Choice: Restore from Drive.
      await tester.tap(find.text('Open Conflict'));
      await tester.pumpAndSettle();
      expect(find.text('Backup Conflict Detected'), findsOneWidget);
      expect(find.text('On this device: 3 entries'), findsOneWidget);
      expect(find.textContaining('In Google Drive: 9 entries'), findsOneWidget);
      expect(find.text('Previous safety backup available'), findsOneWidget);
      await tester.tap(find.text('Restore from Drive'));
      await tester.pumpAndSettle();
      expect(picked, DriveConflictChoice.restoreFromDrive);

      // Choice: Backup Local Data to Drive.
      await tester.tap(find.text('Open Conflict'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Backup Local Data to Drive'));
      await tester.pumpAndSettle();
      expect(picked, DriveConflictChoice.keepLocalToDrive);

      // Choice: Cancel -> null.
      await tester.tap(find.text('Open Conflict'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(picked, isNull);
    },
  );

  testWidgets(
    'settings_drive_card_shows_email_last_backup_badges_reconnect_banner_and_local_import_post_prompt',
    (tester) async {
      final importZip = (await tester.runAsync(() async {
        await mediaRepo.upsertEntry(_makeEntry(id: 'loc-1', title: 'Local One'));
        return _buildSampleBackupZip(
          rootDir: tempDir,
          cacheDir: cacheDir,
          filename: 'local_pick.zip',
          entry: _makeEntry(id: 'imp-1', title: 'Imported Film'),
        );
      }))!;

      SharedPreferences.setMockInitialValues(<String, Object>{
        'drive_account_email': 'safin@example.com',
        'drive_pending_backup': true,
      });
      prefs = await SharedPreferences.getInstance();
      fakeCloud.remoteLatest = const BackupInfo(
        fileId: 'remote-1',
        createdAtMs: 1766328000000,
        entryCount: 4,
        hasPrevBackup: true,
      );
      fakeCloud.throwAuthExpiredOnSilent = true;

      final localController = LocalBackupController(
        archiveService: archiveService,
        getTempDir: () async => cacheDir,
        pickZipFile: () async => _FakePlatformFile(
          name: 'local_pick.zip',
          filePath: importZip.path,
        ),
      );

      final overrides = buildOverrides(localController: localController);
      await tester.pumpWidget(wrapApp(const SettingsScreen(), overrides));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      await tester.runAsync(
        () => container.read(backupCoordinatorProvider.notifier).init(),
      );
      await tester.pumpAndSettle();

      // Reconnect banner and pending badge shown on expired session.
      expect(find.text('safin@example.com'), findsOneWidget);
      expect(
        find.text('Session expired — reconnect to continue backup'),
        findsOneWidget,
      );
      expect(find.text('Pending backup'), findsOneWidget);
      expect(find.text('Reconnect'), findsOneWidget);

      // Re-authenticate same expired account with existing remoteLatest:
      // 1-tap reconnect must NOT open DriveConflictDialog and must retry pending
      // backup (rotating latest -> prev).
      fakeCloud.throwAuthExpiredOnSilent = false;
      await tester.tap(find.text('Reconnect'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (container.read(backupCoordinatorProvider).isConnected &&
            !container.read(backupCoordinatorProvider).isBusy &&
            fakeCloud.uploadCalls >= 1) {
          break;
        }
      }
      await tester.pumpAndSettle();

      expect(find.text('Backup Conflict Detected'), findsNothing);
      expect(
        find.text('Session expired — reconnect to continue backup'),
        findsNothing,
      );
      expect(find.text('Connected'), findsWidgets);
      expect(find.textContaining('Last backup:'), findsOneWidget);
      expect(fakeCloud.uploadCalls, 1);
      expect(find.text('Previous safety backup available'), findsOneWidget);

      // Perform a manual backup as well.
      await tester.tap(find.text('Backup Now'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (fakeCloud.uploadCalls >= 2 &&
            !container.read(backupCoordinatorProvider).isBusy) {
          break;
        }
      }
      await tester.pumpAndSettle();
      expect(find.text('Previous safety backup available'), findsOneWidget);

      // Import local .zip -> confirm -> post-import prompt asks upload vs pause.
      await tester.ensureVisible(find.text('Import Backup (.zip)'));
      await tester.tap(find.text('Import Backup (.zip)'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (find.text('Restore Backup?').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
      expect(find.text('Restore Backup?'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (find.text('Sync Imported Data?').evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();

      expect(find.text('Sync Imported Data?'), findsOneWidget);
      expect(find.text('Pause Auto-Backup'), findsOneWidget);
      expect(find.text('Upload Now'), findsOneWidget);
      expect(
        (await tester.runAsync(() => mediaRepo.getById('imp-1')))?.title,
        'Imported Film',
      );

      // Pause auto-backup leaves Drive untouched (still 2 uploads) & shows note.
      await tester.tap(find.text('Pause Auto-Backup'));
      await tester.pumpAndSettle();
      expect(fakeCloud.uploadCalls, 2);
      expect(
        container.read(backupCoordinatorProvider.notifier).isAutoBackupDeferred,
        isTrue,
      );
      expect(
        find.text(
          'Auto-backup paused after local import. Tap Backup Now to resume.',
        ),
        findsOneWidget,
      );
    },
  );
}

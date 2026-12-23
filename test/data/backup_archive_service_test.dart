import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:scenema/data/backup/backup_archive_service.dart';
import 'package:scenema/data/backup/backup_models.dart';
import 'package:scenema/data/backup/local_backup_controller.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MediaEntry _makeEntry({
  required String id,
  required String title,
  String? posterPath,
  String? backdropPath,
}) {
  return MediaEntry(
    id: id,
    mediaType: MediaType.movie,
    title: title,
    posterPath: posterPath,
    backdropPath: backdropPath,
    userRating: 8.5,
    watchStatus: WatchStatus.watched,
    watchedDate: '2026-12-01',
    createdAt: 1700000000000,
    updatedAt: 1700000000000,
  );
}

Future<void> _writeZip(
  String zipPath,
  List<ArchiveFile> files,
) async {
  final archive = Archive();
  for (final file in files) {
    archive.addFile(file);
  }
  final encoded = ZipEncoder().encode(archive);
  await File(zipPath).parent.create(recursive: true);
  await File(zipPath).writeAsBytes(encoded, flush: true);
}

Future<void> _createEmptyValidDb(String dbPath) async {
  final helper = DatabaseHelper(
    dbPath: dbPath,
    databaseFactory: databaseFactoryFfi,
  );
  await helper.database;
  await helper.close();
}

Future<List<String>> _listStagingDirs(Directory cacheDir) async {
  if (!await cacheDir.exists()) {
    return const <String>[];
  }
  final names = <String>[];
  await for (final entity in cacheDir.list(recursive: false)) {
    final base = p.basename(entity.path);
    if (base.startsWith('restore_staging_')) {
      names.add(base);
    }
  }
  return names;
}

Future<List<String>> _listRollbackDirs(Directory cacheDir) async {
  if (!await cacheDir.exists()) {
    return const <String>[];
  }
  final names = <String>[];
  await for (final entity in cacheDir.list(recursive: false)) {
    final base = p.basename(entity.path);
    if (base.startsWith('rollback_backup_')) {
      names.add(base);
    }
  }
  return names;
}

base class _FakePlatformFile extends PlatformFile {
  _FakePlatformFile({
    required this.name,
    required this.uri,
    Uint8List? bytes,
  }) : _bytes = bytes ?? Uint8List(0);

  @override
  final String name;

  @override
  final Uri uri;

  final Uint8List _bytes;

  @override
  XFile get xFile => throw UnimplementedError();

  @override
  Future<int?> length() async => _bytes.length;

  @override
  int? lengthSync() => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  Stream<Uint8List> readAsByteStream() async* {
    if (_bytes.isEmpty) {
      return;
    }
    const chunkSize = 1024;
    for (var offset = 0; offset < _bytes.length; offset += chunkSize) {
      final end = offset + chunkSize > _bytes.length
          ? _bytes.length
          : offset + chunkSize;
      yield Uint8List.sublistView(_bytes, offset, end);
    }
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late Directory appDocDir;
  late Directory cacheDir;
  late DatabaseHelper dbHelper;
  late MediaRepository mediaRepo;
  late PosterStorageService posterService;
  late BackupArchiveService backupService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('scenema_backup_test_');
    appDocDir = Directory(p.join(tempDir.path, 'app_doc'));
    cacheDir = Directory(p.join(tempDir.path, 'cache'));
    await appDocDir.create(recursive: true);
    await cacheDir.create(recursive: true);

    dbHelper = DatabaseHelper(
      dbPath: p.join(appDocDir.path, 'scenema.db'),
      databaseFactory: databaseFactoryFfi,
    );
    mediaRepo = MediaRepository(dbHelper);
    posterService = PosterStorageService(
      postersDirPath: p.join(appDocDir.path, 'posters'),
    );
    backupService = BackupArchiveService(
      databaseHelper: dbHelper,
      mediaRepository: mediaRepo,
      posterStorageService: posterService,
      getTempDir: () async => cacheDir,
      validationDatabaseFactory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'buildBackupZip_bundles_manifest_consistent_db_and_only_referenced_posters',
    () async {
      await Directory(posterService.postersDirPath).create(recursive: true);
      final posterBytes = utf8.encode('poster-bytes');
      final backdropBytes = utf8.encode('backdrop-bytes');
      await File(
        p.join(posterService.postersDirPath, 'entry-1_poster.jpg'),
      ).writeAsBytes(posterBytes, flush: true);
      await File(
        p.join(posterService.postersDirPath, 'entry-1_backdrop.jpg'),
      ).writeAsBytes(backdropBytes, flush: true);
      final orphanFile = File(
        p.join(posterService.postersDirPath, 'orphan_old.jpg'),
      );
      await orphanFile.writeAsBytes(utf8.encode('orphan'), flush: true);

      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'entry-1',
          title: 'Arrival',
          posterPath: 'entry-1_poster.jpg',
          backdropPath: 'entry-1_backdrop.jpg',
        ),
      );

      final outputPath = p.join(tempDir.path, 'exports', 'scenema_backup.zip');
      final zipFile = await backupService.buildBackupZip(
        outputPath: outputPath,
        appVersion: '1.2.3',
      );

      expect(zipFile.path, outputPath);
      expect(await zipFile.exists(), isTrue);

      final input = InputFileStream(zipFile.path);
      try {
        final archive = ZipDecoder().decodeStream(
          input,
          verify: true,
          throwOnError: true,
        );
        final entryNames = archive.files.map((f) => f.name).toSet();
        expect(entryNames, contains('manifest.json'));
        expect(entryNames, contains('scenema.db'));
        expect(entryNames, contains('posters/entry-1_poster.jpg'));
        expect(entryNames, contains('posters/entry-1_backdrop.jpg'));
        expect(entryNames, isNot(contains('posters/orphan_old.jpg')));
        expect(entryNames.every((name) => !name.contains(r'\')), isTrue);

        final manifestEntry = archive.findFile('manifest.json')!;
        final manifestMap =
            jsonDecode(utf8.decode(manifestEntry.readBytes()!))
                as Map<String, dynamic>;
        expect(manifestMap['schema_version'], DatabaseHelper.schemaVersion);
        expect(manifestMap['app_version'], '1.2.3');
        expect(manifestMap['entry_count'], 1);
        expect(manifestMap['created_at_ms'], isA<int>());
        expect(manifestMap['created_at_ms'] as int, greaterThan(0));

        final dbEntry = archive.findFile('scenema.db')!;
        final extractedDbPath = p.join(tempDir.path, 'extracted_check.db');
        await File(extractedDbPath).writeAsBytes(dbEntry.readBytes()!);
        final checkDb = await databaseFactoryFfi.openDatabase(
          extractedDbPath,
          options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
        );
        try {
          final rows = await checkDb.query('media_entries');
          expect(rows.length, 1);
          expect(rows.first['id'], 'entry-1');
          expect(rows.first['title'], 'Arrival');
        } finally {
          await checkDb.close();
        }
      } finally {
        await input.close();
      }

      expect(await orphanFile.exists(), isFalse);
      expect(
        await File(
          p.join(posterService.postersDirPath, 'entry-1_poster.jpg'),
        ).exists(),
        isTrue,
      );
      expect(
        await File(
          p.join(posterService.postersDirPath, 'entry-1_backdrop.jpg'),
        ).exists(),
        isTrue,
      );
    },
  );

  test(
    'stageAndValidateZip_rejects_corrupted_truncated_zip_without_touching_live_db',
    () async {
      await Directory(posterService.postersDirPath).create(recursive: true);
      final livePoster = File(
        p.join(posterService.postersDirPath, 'live-1_poster.jpg'),
      );
      await livePoster.writeAsBytes(utf8.encode('live-poster'), flush: true);
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'live-1',
          title: 'Dune',
          posterPath: 'live-1_poster.jpg',
        ),
      );

      final validZipPath = p.join(tempDir.path, 'valid.zip');
      await backupService.buildBackupZip(
        outputPath: validZipPath,
        appVersion: '1.0.0',
      );
      final validBytes = await File(validZipPath).readAsBytes();

      final truncatedZipPath = p.join(tempDir.path, 'truncated.zip');
      await File(truncatedZipPath).writeAsBytes(
        validBytes.sublist(0, validBytes.length ~/ 2),
        flush: true,
      );

      await expectLater(
        () => backupService.stageAndValidateZip(truncatedZipPath),
        throwsA(
          isA<RestoreException>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.invalidArchive,
          ),
        ),
      );

      final garbageZipPath = p.join(tempDir.path, 'garbage.zip');
      await File(garbageZipPath).writeAsBytes(
        utf8.encode('definitely not a zip file'),
        flush: true,
      );
      await expectLater(
        () => backupService.stageAndValidateZip(garbageZipPath),
        throwsA(
          isA<RestoreException>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.invalidArchive,
          ),
        ),
      );

      final liveEntry = await mediaRepo.getById('live-1');
      expect(liveEntry?.title, 'Dune');
      expect(await livePoster.readAsString(), 'live-poster');
      expect(await _listStagingDirs(cacheDir), isEmpty);
    },
  );

  test('stageAndValidateZip_rejects_future_schema_version', () async {
    final dbPath = p.join(tempDir.path, 'future.db');
    await _createEmptyValidDb(dbPath);
    final manifestJson = jsonEncode(<String, dynamic>{
      'schema_version': 99,
      'app_version': '9.0.0',
      'created_at_ms': 1766328000000,
      'entry_count': 0,
    });
    final zipPath = p.join(tempDir.path, 'future_schema.zip');
    await _writeZip(zipPath, <ArchiveFile>[
      ArchiveFile.string('manifest.json', manifestJson),
      ArchiveFile.bytes('scenema.db', await File(dbPath).readAsBytes()),
    ]);

    await expectLater(
      () => backupService.stageAndValidateZip(zipPath),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.reason,
          'reason',
          RestoreFailureReason.futureSchema,
        ),
      ),
    );
    expect(await _listStagingDirs(cacheDir), isEmpty);
  });

  test('stageAndValidateZip_rejects_corrupt_sqlite_integrity', () async {
    final manifestJson = jsonEncode(<String, dynamic>{
      'schema_version': DatabaseHelper.schemaVersion,
      'app_version': '1.0.0',
      'created_at_ms': 1766328000000,
      'entry_count': 1,
    });

    final nonSqliteZip = p.join(tempDir.path, 'non_sqlite.zip');
    await _writeZip(nonSqliteZip, <ArchiveFile>[
      ArchiveFile.string('manifest.json', manifestJson),
      ArchiveFile.bytes('scenema.db', utf8.encode('not a sqlite database')),
    ]);
    await expectLater(
      () => backupService.stageAndValidateZip(nonSqliteZip),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.reason,
          'reason',
          RestoreFailureReason.integrityCheckFailed,
        ),
      ),
    );

    final badBodyBytes = <int>[
      ...utf8.encode('SQLite format 3\u0000'),
      ...List<int>.filled(256, 0xFF),
    ];
    final badHeaderBodyZip = p.join(tempDir.path, 'bad_sqlite_body.zip');
    await _writeZip(badHeaderBodyZip, <ArchiveFile>[
      ArchiveFile.string('manifest.json', manifestJson),
      ArchiveFile.bytes('scenema.db', badBodyBytes),
    ]);
    await expectLater(
      () => backupService.stageAndValidateZip(badHeaderBodyZip),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.reason,
          'reason',
          RestoreFailureReason.integrityCheckFailed,
        ),
      ),
    );

    final wrongSchemaDbPath = p.join(tempDir.path, 'wrong_schema.db');
    final wrongDb = await databaseFactoryFfi.openDatabase(
      wrongSchemaDbPath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (db, version) async {
          await db.execute('CREATE TABLE unrelated (id INTEGER PRIMARY KEY)');
        },
      ),
    );
    await wrongDb.close();
    final wrongSchemaZip = p.join(tempDir.path, 'wrong_schema.zip');
    await _writeZip(wrongSchemaZip, <ArchiveFile>[
      ArchiveFile.string('manifest.json', manifestJson),
      ArchiveFile.bytes(
        'scenema.db',
        await File(wrongSchemaDbPath).readAsBytes(),
      ),
    ]);
    await expectLater(
      () => backupService.stageAndValidateZip(wrongSchemaZip),
      throwsA(
        isA<RestoreException>().having(
          (e) => e.reason,
          'reason',
          RestoreFailureReason.integrityCheckFailed,
        ),
      ),
    );

    expect(await _listStagingDirs(cacheDir), isEmpty);
  });

  test('stageAndValidateZip_rejects_zip_slip_path_traversal', () async {
    final validDbPath = p.join(tempDir.path, 'slip_base.db');
    await _createEmptyValidDb(validDbPath);
    final dbBytes = await File(validDbPath).readAsBytes();
    final manifestJson = jsonEncode(<String, dynamic>{
      'schema_version': DatabaseHelper.schemaVersion,
      'app_version': '1.0.0',
      'created_at_ms': 1766328000000,
      'entry_count': 0,
    });

    final maliciousEntries = <ArchiveFile>[
      ArchiveFile.string('../evil.txt', 'boom'),
      ArchiveFile.string('posters/../../escape.jpg', 'boom'),
      ArchiveFile.string(r'posters\..\escape.jpg', 'boom'),
      ArchiveFile.string('/etc/passwd', 'boom'),
      ArchiveFile.string('C:/Windows/evil.txt', 'boom'),
      ArchiveFile.string('posters/sub/nested.jpg', 'boom'),
      ArchiveFile.string('unexpected.txt', 'boom'),
      ArchiveFile.symlink('posters/link.jpg', '../secret.jpg'),
    ];

    for (var i = 0; i < maliciousEntries.length; i++) {
      final zipPath = p.join(tempDir.path, 'slip_$i.zip');
      await _writeZip(zipPath, <ArchiveFile>[
        ArchiveFile.string('manifest.json', manifestJson),
        ArchiveFile.bytes('scenema.db', dbBytes),
        maliciousEntries[i],
      ]);

      await expectLater(
        () => backupService.stageAndValidateZip(zipPath),
        throwsA(
          isA<RestoreException>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.invalidArchive,
          ),
        ),
        reason: 'Expected rejection for archive entry: ${maliciousEntries[i].name}',
      );
    }

    expect(await File(p.join(tempDir.path, 'evil.txt')).exists(), isFalse);
    expect(await File(p.join(tempDir.path, 'escape.jpg')).exists(), isFalse);
    expect(await _listStagingDirs(cacheDir), isEmpty);
  });

  test(
    'commitStagedRestore_swaps_db_and_posters_and_rolls_back_on_failure',
    () async {
      // Build a backup archive from a separate source dataset.
      final sourceDir = Directory(p.join(tempDir.path, 'source'));
      final sourceDbHelper = DatabaseHelper(
        dbPath: p.join(sourceDir.path, 'scenema.db'),
        databaseFactory: databaseFactoryFfi,
      );
      final sourceMediaRepo = MediaRepository(sourceDbHelper);
      final sourcePosters = PosterStorageService(
        postersDirPath: p.join(sourceDir.path, 'posters'),
      );
      final sourceService = BackupArchiveService(
        databaseHelper: sourceDbHelper,
        mediaRepository: sourceMediaRepo,
        posterStorageService: sourcePosters,
        getTempDir: () async => cacheDir,
        validationDatabaseFactory: databaseFactoryFfi,
      );

      await Directory(sourcePosters.postersDirPath).create(recursive: true);
      await File(
        p.join(sourcePosters.postersDirPath, 'restored-1_poster.jpg'),
      ).writeAsBytes(utf8.encode('restored-poster-bytes'), flush: true);
      await sourceMediaRepo.upsertEntry(
        _makeEntry(
          id: 'restored-1',
          title: 'Blade Runner 2049',
          posterPath: 'restored-1_poster.jpg',
        ),
      );

      final backupZipPath = p.join(tempDir.path, 'backup_restore.zip');
      await sourceService.buildBackupZip(
        outputPath: backupZipPath,
        appVersion: '1.0.0',
      );
      await sourceDbHelper.close();

      // Seed live DB & posters with different data.
      await Directory(posterService.postersDirPath).create(recursive: true);
      await File(
        p.join(posterService.postersDirPath, 'live-1_poster.jpg'),
      ).writeAsBytes(utf8.encode('live-poster-bytes'), flush: true);
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'live-1',
          title: 'Old Live Entry',
          posterPath: 'live-1_poster.jpg',
        ),
      );

      // Part A: Successful commit replaces DB and posters and cleans temp dirs.
      final stagedSuccess = await backupService.stageAndValidateZip(
        backupZipPath,
      );
      await backupService.commitStagedRestore(stagedSuccess);

      expect(await mediaRepo.countEntries(), 1);
      final restored = await mediaRepo.getById('restored-1');
      expect(restored?.title, 'Blade Runner 2049');
      expect(await mediaRepo.getById('live-1'), isNull);
      expect(
        await File(
          p.join(posterService.postersDirPath, 'restored-1_poster.jpg'),
        ).readAsString(),
        'restored-poster-bytes',
      );
      expect(
        await File(
          p.join(posterService.postersDirPath, 'live-1_poster.jpg'),
        ).exists(),
        isFalse,
      );
      expect(await Directory(stagedSuccess.stagingDir).exists(), isFalse);
      expect(await _listRollbackDirs(cacheDir), isEmpty);

      // Part B: Simulated failure when swapping posters restores live DB & posters.
      final stagedFail = await backupService.stageAndValidateZip(backupZipPath);
      await mediaRepo.upsertEntry(
        _makeEntry(
          id: 'keep-me',
          title: 'Keep Original',
          posterPath: 'keep-me_poster.jpg',
        ),
      );
      await mediaRepo.deleteEntry('restored-1');
      await File(
        p.join(posterService.postersDirPath, 'restored-1_poster.jpg'),
      ).delete();
      await File(
        p.join(posterService.postersDirPath, 'keep-me_poster.jpg'),
      ).writeAsBytes(utf8.encode('original-poster'), flush: true);

      final failingService = BackupArchiveService(
        databaseHelper: dbHelper,
        mediaRepository: mediaRepo,
        posterStorageService: posterService,
        getTempDir: () async => cacheDir,
        validationDatabaseFactory: databaseFactoryFfi,
        movePath: (sourcePath, destinationPath) async {
          if (p.equals(sourcePath, stagedFail.postersDirPath)) {
            throw const FileSystemException('Simulated posters swap failure');
          }
          await BackupArchiveService.defaultMovePath(
            sourcePath,
            destinationPath,
          );
        },
      );

      await expectLater(
        () => failingService.commitStagedRestore(stagedFail),
        throwsA(
          isA<RestoreException>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.ioFailure,
          ),
        ),
      );

      expect(await mediaRepo.countEntries(), 1);
      final kept = await mediaRepo.getById('keep-me');
      expect(kept?.title, 'Keep Original');
      expect(await mediaRepo.getById('restored-1'), isNull);
      expect(
        await File(
          p.join(posterService.postersDirPath, 'keep-me_poster.jpg'),
        ).readAsString(),
        'original-poster',
      );
      expect(
        await File(
          p.join(posterService.postersDirPath, 'restored-1_poster.jpg'),
        ).exists(),
        isFalse,
      );
      expect(await _listRollbackDirs(cacheDir), isEmpty);
      expect(await Directory(stagedFail.stagingDir).exists(), isFalse);

      // cleanupStaging remains safe/idempotent after commit failure cleanup.
      await failingService.cleanupStaging(stagedFail);
      expect(await Directory(stagedFail.stagingDir).exists(), isFalse);

      // Part C: Pre-swap failure moving live DB, sidecar, or live posters keeps
      // untouched live files intact, restores any already-moved items, and
      // cleans both rollback and staging directories.
      final walPath = '${dbHelper.dbPath}-wal';
      for (final failTarget in <String>[
        dbHelper.dbPath,
        walPath,
        posterService.postersDirPath,
      ]) {
        await dbHelper.close();
        await File(walPath).writeAsBytes(
          utf8.encode('wal-sentinel'),
          flush: true,
        );
        final stagedPreSwap = await backupService.stageAndValidateZip(
          backupZipPath,
        );
        final preSwapFailingService = BackupArchiveService(
          databaseHelper: dbHelper,
          mediaRepository: mediaRepo,
          posterStorageService: posterService,
          getTempDir: () async => cacheDir,
          validationDatabaseFactory: databaseFactoryFfi,
          movePath: (sourcePath, destinationPath) async {
            if (p.equals(sourcePath, failTarget)) {
              throw FileSystemException(
                'Simulated pre-swap failure on $failTarget',
              );
            }
            await BackupArchiveService.defaultMovePath(
              sourcePath,
              destinationPath,
            );
          },
        );

        await expectLater(
          () => preSwapFailingService.commitStagedRestore(stagedPreSwap),
          throwsA(
            isA<RestoreException>().having(
              (e) => e.reason,
              'reason',
              RestoreFailureReason.ioFailure,
            ),
          ),
          reason: 'Expected ioFailure when moving $failTarget into rollback',
        );

        expect(await mediaRepo.countEntries(), 1);
        expect((await mediaRepo.getById('keep-me'))?.title, 'Keep Original');
        expect(await File(walPath).exists(), isTrue);
        expect(await File(walPath).readAsString(), 'wal-sentinel');
        expect(
          await File(
            p.join(posterService.postersDirPath, 'keep-me_poster.jpg'),
          ).readAsString(),
          'original-poster',
        );
        expect(await Directory(stagedPreSwap.stagingDir).exists(), isFalse);
        expect(await _listRollbackDirs(cacheDir), isEmpty);
      }

      // Part D: Post-swap failure restores a sidecar that had already been moved.
      await dbHelper.close();
      await File(walPath).writeAsBytes(utf8.encode('wal-sentinel'), flush: true);
      final stagedSidecarRollback = await backupService.stageAndValidateZip(
        backupZipPath,
      );
      final postSwapSidecarFail = BackupArchiveService(
        databaseHelper: dbHelper,
        mediaRepository: mediaRepo,
        posterStorageService: posterService,
        getTempDir: () async => cacheDir,
        validationDatabaseFactory: databaseFactoryFfi,
        movePath: (sourcePath, destinationPath) async {
          if (p.equals(sourcePath, stagedSidecarRollback.postersDirPath)) {
            throw const FileSystemException(
              'Simulated post-swap failure with sidecar',
            );
          }
          await BackupArchiveService.defaultMovePath(
            sourcePath,
            destinationPath,
          );
        },
      );
      await expectLater(
        () => postSwapSidecarFail.commitStagedRestore(stagedSidecarRollback),
        throwsA(
          isA<RestoreException>().having(
            (e) => e.reason,
            'reason',
            RestoreFailureReason.ioFailure,
          ),
        ),
      );
      expect(await mediaRepo.countEntries(), 1);
      expect((await mediaRepo.getById('keep-me'))?.title, 'Keep Original');
      expect(await File(walPath).exists(), isTrue);
      expect(await File(walPath).readAsString(), 'wal-sentinel');
      expect(await Directory(stagedSidecarRollback.stagingDir).exists(), isFalse);
      expect(await _listRollbackDirs(cacheDir), isEmpty);

      // Part E: Successful restore discards old live sidecar cleanly.
      await dbHelper.close();
      await File(walPath).writeAsBytes(utf8.encode('wal-sentinel'), flush: true);
      final stagedCleanWal = await backupService.stageAndValidateZip(
        backupZipPath,
      );
      await backupService.commitStagedRestore(stagedCleanWal);
      if (await File(walPath).exists()) {
        expect(
          await File(walPath).readAsBytes(),
          isNot(equals(utf8.encode('wal-sentinel'))),
        );
      }
      expect((await mediaRepo.getById('restored-1'))?.title, 'Blade Runner 2049');
      expect(await Directory(stagedCleanWal.stagingDir).exists(), isFalse);
      expect(await _listRollbackDirs(cacheDir), isEmpty);
    },
  );

  test('BackupManifest_fromJson_enforces_strict_types_and_bounds', () {
    expect(
      () => BackupManifest.fromJson(<String, dynamic>{
        'schema_version': 0,
        'app_version': '1.0.0',
        'created_at_ms': 1,
        'entry_count': 0,
      }),
      throwsFormatException,
    );
    expect(
      () => BackupManifest.fromJson(<String, dynamic>{
        'schema_version': '1',
        'app_version': '1.0.0',
        'created_at_ms': 1,
        'entry_count': 0,
      }),
      throwsFormatException,
    );
    expect(
      () => BackupManifest.fromJson(<String, dynamic>{
        'schema_version': 1,
        'app_version': '',
        'created_at_ms': 1,
        'entry_count': 0,
      }),
      throwsFormatException,
    );
    expect(
      () => BackupManifest.fromJson(<String, dynamic>{
        'schema_version': 1,
        'app_version': '1.0.0',
        'created_at_ms': -1,
        'entry_count': 0,
      }),
      throwsFormatException,
    );
    expect(
      () => BackupManifest.fromJson(<String, dynamic>{
        'schema_version': 1,
        'app_version': '1.0.0',
        'created_at_ms': 1,
        'entry_count': -3,
      }),
      throwsFormatException,
    );
  });

  test(
    'LocalBackupController_exports_cleans_stale_and_handles_content_uri_stream',
    () async {
      await mediaRepo.upsertEntry(_makeEntry(id: 'local-1', title: 'Spirited'));
      final exportsDir = Directory(p.join(cacheDir.path, 'local_exports'));
      await exportsDir.create(recursive: true);
      final staleExport = File(p.join(exportsDir.path, 'stale_old.zip'));
      await staleExport.writeAsBytes(utf8.encode('old'), flush: true);

      ShareParams? capturedShare;
      PlatformFile? nextPicked;
      final controller = LocalBackupController(
        archiveService: backupService,
        getTempDir: () async => cacheDir,
        shareFile: (params) async {
          capturedShare = params;
          return const ShareResult('', ShareResultStatus.success);
        },
        pickZipFile: () async => nextPicked,
      );

      await controller.exportAndShare('1.0.0');
      expect(await staleExport.exists(), isFalse);
      expect(capturedShare, isNotNull);
      expect(capturedShare!.files, hasLength(1));
      final exportedPath = capturedShare!.files!.first.path;
      expect(
        RegExp(r'scenema_backup_\d{8}_\d{6}\.zip$').hasMatch(exportedPath),
        isTrue,
      );
      final exportedBytes = await File(exportedPath).readAsBytes();

      // Canceled pick returns null.
      nextPicked = null;
      expect(await controller.pickAndStageZip(), isNull);

      // Direct file:// URI stages cleanly.
      nextPicked = _FakePlatformFile(
        name: 'backup.zip',
        uri: Uri.file(exportedPath),
      );
      final stagedDirect = await controller.pickAndStageZip();
      expect(stagedDirect, isNotNull);
      expect(stagedDirect!.manifest.entryCount, 1);
      await backupService.cleanupStaging(stagedDirect);

      // Android SAF content:// URI (path == null) streams to temp zip and cleans temp copy.
      nextPicked = _FakePlatformFile(
        name: 'backup.zip',
        uri: Uri.parse('content://com.android.providers.downloads/document/42'),
        bytes: exportedBytes,
      );
      final stagedStreamed = await controller.pickAndStageZip();
      expect(stagedStreamed, isNotNull);
      expect(stagedStreamed!.manifest.entryCount, 1);
      await backupService.cleanupStaging(stagedStreamed);

      final leftoverImportCopies = await cacheDir
          .list(recursive: false)
          .where((e) => p.basename(e.path).startsWith('import_copy_'))
          .toList();
      expect(leftoverImportCopies, isEmpty);
    },
  );
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:scenema/data/backup/backup_archive_service.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:scenema/data/storage/poster_storage_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('Milestone 7 performance benchmarks (250 entries, 40 posters)', () {
    const entryCount = 250;
    const posterCount = 40;

    late Directory tempDir;
    late Directory liveDir;
    late Directory cacheDir;
    late DatabaseHelper dbHelper;
    late MediaRepository mediaRepo;
    late TagRepository tagRepo;
    late PosterStorageService posterService;
    late BackupArchiveService backupService;
    late List<int> tagIds;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('scenema_perf_bench_');
      liveDir = Directory(p.join(tempDir.path, 'live'));
      cacheDir = Directory(p.join(tempDir.path, 'cache'));
      await liveDir.create(recursive: true);
      await cacheDir.create(recursive: true);

      dbHelper = DatabaseHelper(
        dbPath: p.join(liveDir.path, 'scenema.db'),
        databaseFactory: databaseFactoryFfi,
      );
      mediaRepo = MediaRepository(dbHelper);
      tagRepo = TagRepository(dbHelper);
      posterService = PosterStorageService(
        postersDirPath: p.join(liveDir.path, 'posters'),
      );
      backupService = BackupArchiveService(
        databaseHelper: dbHelper,
        mediaRepository: mediaRepo,
        posterStorageService: posterService,
        getTempDir: () async => cacheDir,
        validationDatabaseFactory: databaseFactoryFfi,
      );

      final tags = await tagRepo.getAllTags();
      tagIds = tags.map((t) => t.id).toList();

      // Create 40 compact JPEG poster files to exercise zip STORE + file cache.
      await Directory(posterService.postersDirPath).create(recursive: true);
      final baseImg = img.Image(width: 240, height: 360);
      img.fill(baseImg, color: img.ColorRgb8(108, 92, 231));
      final baseJpg = Uint8List.fromList(img.encodeJpg(baseImg, quality: 80));
      for (var i = 0; i < posterCount; i++) {
        final file = File(
          p.join(posterService.postersDirPath, 'entry-${i}_poster.jpg'),
        );
        await file.writeAsBytes(baseJpg, flush: false);
      }

      // Seed 250 entries with realistic notes/synopsis blobs via one transaction.
      final db = await dbHelper.database;
      final longSynopsis = List<String>.filled(
        10,
        'An atmospheric sci-fi mystery set across distant orbital stations.',
      ).join(' ');
      final batch = db.batch();
      for (var i = 0; i < entryCount; i++) {
        final isMovie = i.isEven;
        final hasPoster = i < posterCount;
        final plainNote =
            'Review note #$i: memorable cinematography ${i % 13 == 0 ? 'docking needle' : 'theme'}. '
            'Second sentence with extra thoughts for realistic SQLite row size.';
        final deltaJson = jsonEncode(<Map<String, Object?>>[
          <String, Object?>{'insert': '$plainNote\n'},
        ]);
        final status = switch (i % 3) {
          0 => WatchStatus.watched,
          1 => WatchStatus.watching,
          _ => WatchStatus.wantToWatch,
        };
        batch.insert('media_entries', <String, Object?>{
          'id': 'entry-$i',
          'tmdb_id': i < 200 ? 10000 + i : null,
          'media_type': (isMovie ? MediaType.movie : MediaType.series).dbValue,
          'title': 'Title ${i.toString().padLeft(3, '0')}',
          'original_title': 'Original Title $i',
          'release_year': 1990 + (i % 37),
          'runtime_minutes': isMovie ? 95 + (i % 60) : 45,
          'synopsis': longSynopsis,
          'poster_path': hasPoster ? 'entry-${i}_poster.jpg' : null,
          'backdrop_path': null,
          'tmdb_rating': 6.0 + ((i % 40) / 10.0),
          'user_rating': i % 5 == 0 ? null : 5.0 + ((i % 11) * 0.5),
          'watch_status': status.dbValue,
          'is_favorite': i % 4 == 0 ? 1 : 0,
          'watched_date': status == WatchStatus.watched ? '2026-11-15' : null,
          'notes_delta_json': deltaJson,
          'notes_plain_text': plainNote,
          'notes_updated_at': 1700000000000 + i * 1000,
          'created_at': 1700000000000 + i * 1000,
          'updated_at': 1700000000000 + i * 1000,
        });
        // Assign 2 tags per entry.
        batch.insert('entry_tags', <String, Object?>{
          'entry_id': 'entry-$i',
          'tag_id': tagIds[i % tagIds.length],
        });
        batch.insert('entry_tags', <String, Object?>{
          'entry_id': 'entry-$i',
          'tag_id': tagIds[(i + 3) % tagIds.length],
        });
      }
      await batch.commit(noResult: true);
    });

    tearDown(() async {
      await dbHelper.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('queryHomeSummaries matches queryEntries order and skips blobs/tags', () async {
      final filters = <EntryFilter>[
        const EntryFilter(),
        const EntryFilter(
          mediaType: MediaType.movie,
          favoriteOnly: true,
          sortOrder: SortOrder.highestRating,
        ),
        const EntryFilter(
          query: 'docking needle',
          sortOrder: SortOrder.titleAsc,
        ),
        EntryFilter(
          tagId: tagIds.first,
          status: WatchStatus.watched,
          sortOrder: SortOrder.yearDesc,
        ),
      ];

      final fullWatch = Stopwatch()..start();
      final fullResults = <List<MediaEntry>>[];
      for (final filter in filters) {
        fullResults.add(await mediaRepo.queryEntries(filter));
      }
      fullWatch.stop();

      final summaryWatch = Stopwatch()..start();
      final summaryResults = <List<MediaEntry>>[];
      for (final filter in filters) {
        summaryResults.add(await mediaRepo.queryHomeSummaries(filter));
      }
      summaryWatch.stop();

      for (var i = 0; i < filters.length; i++) {
        expect(
          summaryResults[i].map((e) => e.id).toList(),
          fullResults[i].map((e) => e.id).toList(),
        );
        for (final entry in summaryResults[i]) {
          expect(entry.synopsis, isNull);
          expect(entry.notesDeltaJson, isNull);
          expect(entry.notesPlainText, isNull);
          expect(entry.tags, isEmpty);
        }
      }
      expect(summaryResults[0].length, entryCount);
      expect(summaryResults[2].length, greaterThan(0));
      debugPrint(
        '[PERF] queryEntries(4 filters): ${fullWatch.elapsedMilliseconds}ms | '
        'queryHomeSummaries(4 filters): ${summaryWatch.elapsedMilliseconds}ms',
      );
    });

    test('findExistingIdsByTmdbKeys batch-resolves 20 mixed TMDB keys', () async {
      final keys = <(int, MediaType)>[
        for (var i = 0; i < 10; i++)
          (10000 + i, i.isEven ? MediaType.movie : MediaType.series),
        for (var i = 0; i < 5; i++)
          // Wrong mediaType must not match.
          (10000 + i, i.isEven ? MediaType.series : MediaType.movie),
        for (var i = 0; i < 5; i++) (99000 + i, MediaType.movie),
      ];

      final sw = Stopwatch()..start();
      final matches = await mediaRepo.findExistingIdsByTmdbKeys(keys);
      sw.stop();

      expect(matches.length, 10);
      for (var i = 0; i < 10; i++) {
        final expectedType = i.isEven ? MediaType.movie : MediaType.series;
        expect(matches[(10000 + i, expectedType)], 'entry-$i');
      }
      debugPrint(
        '[PERF] findExistingIdsByTmdbKeys(20 keys): ${sw.elapsedMicroseconds}us',
      );
    });

    test('PosterStorageService resizes 1600x2400 PNG in isolate and caches existence', () async {
      final large = img.Image(width: 1600, height: 2400);
      img.fill(large, color: img.ColorRgb8(30, 26, 46));
      final largePng = Uint8List.fromList(img.encodePng(large, level: 1));

      final sw = Stopwatch()..start();
      final savedFilename = await posterService.savePosterBytes(
        'bench-large',
        largePng,
      );
      sw.stop();

      expect(savedFilename, 'bench-large_poster.jpg');
      final decoded = img.decodeJpg(
        await posterService.resolveFile(savedFilename)!.readAsBytes(),
      );
      expect(decoded, isNotNull);
      expect(decoded!.width, lessThanOrEqualTo(600));

      await posterService.warmFileCache();
      expect(posterService.resolveExistingFileSync(savedFilename), isNotNull);
      expect(posterService.resolveExistingFileSync('missing_poster.jpg'), isNull);

      await posterService.deleteFile(savedFilename);
      expect(posterService.resolveExistingFileSync(savedFilename), isNull);

      debugPrint(
        '[PERF] savePosterBytes(1600x2400 PNG in isolate): ${sw.elapsedMilliseconds}ms',
      );
    });

    test('BackupArchiveService builds STORE-poster zip in isolate and restores all 250 entries', () async {
      final zipPath = p.join(tempDir.path, 'bench_backup.zip');

      final buildSw = Stopwatch()..start();
      final built = await backupService.buildBackupZipWithManifest(
        outputPath: zipPath,
        appVersion: '1.0.0',
      );
      buildSw.stop();

      expect(built.manifest.entryCount, entryCount);
      expect(await built.file.exists(), isTrue);

      // Verify poster JPEGs were stored without DEFLATE re-compression.
      final input = InputFileStream(zipPath);
      try {
        final archive = ZipDecoder().decodeStream(input, verify: false);
        final posterFiles = archive.files
            .where((f) => f.name.startsWith('posters/') && !f.isDirectory)
            .toList();
        expect(posterFiles.length, posterCount);
        for (final poster in posterFiles) {
          expect(poster.compression, CompressionType.none);
        }
        final dbEntry = archive.findFile('scenema.db')!;
        expect(dbEntry.compression, CompressionType.deflate);
      } finally {
        await input.close();
      }

      // Stage & validate in isolate, then restore into a fresh DB directory.
      final stageSw = Stopwatch()..start();
      final staged = await backupService.stageAndValidateZip(zipPath);
      stageSw.stop();

      expect(staged.manifest.entryCount, entryCount);
      await backupService.commitStagedRestore(staged);

      expect(await mediaRepo.countEntries(), entryCount);
      await posterService.warmFileCache();
      for (var i = 0; i < posterCount; i++) {
        expect(
          posterService.resolveExistingFileSync('entry-${i}_poster.jpg'),
          isNotNull,
        );
      }

      final zipSizeKb = (await built.file.length()) / 1024.0;
      debugPrint(
        '[PERF] buildBackupZipWithManifest(250 entries, 40 posters): '
        '${buildSw.elapsedMilliseconds}ms (${zipSizeKb.toStringAsFixed(1)} KB) | '
        'stageAndValidateZip: ${stageSw.elapsedMilliseconds}ms',
      );
    });
  });
}

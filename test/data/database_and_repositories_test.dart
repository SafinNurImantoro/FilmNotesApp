import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/models/tag.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String _todayIso() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
}

MediaEntry _makeEntry({
  String id = '',
  int? tmdbId,
  MediaType mediaType = MediaType.movie,
  String title = 'Untitled',
  String? originalTitle,
  int? releaseYear,
  int? runtimeMinutes,
  String? synopsis,
  String? posterPath,
  String? backdropPath,
  double? tmdbRating,
  double? userRating,
  WatchStatus watchStatus = WatchStatus.watched,
  bool isFavorite = false,
  String? watchedDate,
  String? notesDeltaJson,
  String? notesPlainText,
  int? notesUpdatedAt,
  int createdAt = 1700000000000,
  int updatedAt = 1700000000000,
  List<Tag> tags = const <Tag>[],
}) {
  return MediaEntry(
    id: id,
    tmdbId: tmdbId,
    mediaType: mediaType,
    title: title,
    originalTitle: originalTitle,
    releaseYear: releaseYear,
    runtimeMinutes: runtimeMinutes,
    synopsis: synopsis,
    posterPath: posterPath,
    backdropPath: backdropPath,
    tmdbRating: tmdbRating,
    userRating: userRating,
    watchStatus: watchStatus,
    isFavorite: isFavorite,
    watchedDate: watchedDate,
    notesDeltaJson: notesDeltaJson,
    notesPlainText: notesPlainText,
    notesUpdatedAt: notesUpdatedAt,
    createdAt: createdAt,
    updatedAt: updatedAt,
    tags: tags,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late DatabaseHelper dbHelper;
  late TagRepository tagRepo;
  late MediaRepository mediaRepo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('scenema_db_test_');
    dbHelper = DatabaseHelper(
      dbPath: p.join(tempDir.path, 'scenema.db'),
      databaseFactory: databaseFactoryFfi,
    );
    tagRepo = TagRepository(dbHelper);
    mediaRepo = MediaRepository(dbHelper);
  });

  tearDown(() async {
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'seeds_13_default_tags_once_and_does_not_reseed_deleted_default',
    () async {
      const expected = <String>[
        'Action',
        'Animation',
        'Anime',
        'Comedy',
        'Documentary',
        'Drama',
        'Fantasy',
        'Horror',
        'K-Drama',
        'K-Pop',
        'Romance',
        'Sci-Fi',
        'Thriller',
      ];

      final initialTags = await tagRepo.getAllTags();
      expect(initialTags.length, 13);
      expect(initialTags.map((t) => t.name).toList(), expected);
      expect(initialTags.every((t) => t.isDefault), isTrue);

      final kpop = initialTags.firstWhere((t) => t.name == 'K-Pop');
      await tagRepo.deleteTag(kpop.id);

      await dbHelper.close();
      await dbHelper.reopen();

      final afterReopen = await tagRepo.getAllTags();
      expect(afterReopen.length, 12);
      expect(afterReopen.any((t) => t.name == 'K-Pop'), isFalse);
    },
  );

  test('enforces_case_insensitive_unique_tag_and_cascade_delete', () async {
    final existing = await tagRepo.getOrCreateTag('action');
    expect(existing.name, 'Action');
    expect(existing.isDefault, isTrue);

    final custom = await tagRepo.getOrCreateTag('  Neo-Noir  ');
    expect(custom.name, 'Neo-Noir');
    expect(custom.isDefault, isFalse);

    final sameCustom = await tagRepo.getOrCreateTag('neo-noir');
    expect(sameCustom.id, custom.id);

    final entry = await mediaRepo.upsertEntry(
      _makeEntry(title: 'Se7en', releaseYear: 1995),
      tagIds: <int>[existing.id, custom.id, custom.id],
    );
    expect(entry.id, isNotEmpty);
    expect(entry.tags.map((t) => t.id).toSet(), <int>{existing.id, custom.id});

    await mediaRepo.deleteEntry(entry.id);
    final db = await dbHelper.database;
    final orphanRows = await db.query(
      'entry_tags',
      where: 'entry_id = ?',
      whereArgs: <Object?>[entry.id],
    );
    expect(orphanRows, isEmpty);
  });

  test('enforces_unique_tmdb_id_per_media_type_only', () async {
    final movie = await mediaRepo.upsertEntry(
      _makeEntry(tmdbId: 100, mediaType: MediaType.movie, title: 'Dune Movie'),
    );
    final series = await mediaRepo.upsertEntry(
      _makeEntry(
        tmdbId: 100,
        mediaType: MediaType.series,
        title: 'Dune Series',
      ),
    );
    expect(movie.id, isNot(series.id));

    expect(await mediaRepo.findByTmdb(100, MediaType.movie), isNotNull);
    expect(await mediaRepo.findByTmdb(100, MediaType.series), isNotNull);

    await expectLater(
      () => mediaRepo.upsertEntry(
        _makeEntry(
          tmdbId: 100,
          mediaType: MediaType.movie,
          title: 'Duplicate Dune Movie',
        ),
      ),
      throwsA(isA<DatabaseException>()),
    );

    final manual1 = await mediaRepo.upsertEntry(
      _makeEntry(tmdbId: null, title: 'Home Video 1'),
    );
    final manual2 = await mediaRepo.upsertEntry(
      _makeEntry(tmdbId: null, title: 'Home Video 2'),
    );
    expect(manual1.id, isNot(manual2.id));
    expect(await mediaRepo.countEntries(), 4);
  });

  test(
    'query_filters_combine_mediaType_favorite_status_tag_sort_and_notes_search',
    () async {
      final sciFi = await tagRepo.getOrCreateTag('Sci-Fi');
      final drama = await tagRepo.getOrCreateTag('Drama');

      final e1 = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Interstellar',
          mediaType: MediaType.movie,
          watchStatus: WatchStatus.watched,
          isFavorite: true,
          userRating: 9.5,
          releaseYear: 2014,
          notesPlainText: 'Hans Zimmer organ soundtrack gives chills',
          createdAt: 1000,
          updatedAt: 1000,
        ),
        tagIds: <int>[sciFi.id],
      );
      final e2 = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Arrival',
          mediaType: MediaType.movie,
          watchStatus: WatchStatus.watched,
          isFavorite: false,
          userRating: null,
          releaseYear: 2016,
          notesPlainText: 'Linguistics and non-linear time',
          createdAt: 3000,
          updatedAt: 3000,
        ),
        tagIds: <int>[sciFi.id, drama.id],
      );
      final e3 = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Severance',
          mediaType: MediaType.series,
          watchStatus: WatchStatus.watching,
          isFavorite: true,
          userRating: 10.0,
          releaseYear: null,
          notesPlainText: 'Amazing cinematography',
          createdAt: 2000,
          updatedAt: 2000,
        ),
        tagIds: <int>[sciFi.id, drama.id],
      );
      final e4 = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Before Sunrise',
          mediaType: MediaType.movie,
          watchStatus: WatchStatus.wantToWatch,
          isFavorite: true,
          userRating: 8.0,
          releaseYear: 1995,
          notesPlainText: 'Vienna walk',
          createdAt: 4000,
          updatedAt: 4000,
        ),
        tagIds: <int>[drama.id],
      );
      final e5 = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Dune Messiah',
          mediaType: MediaType.movie,
          watchStatus: WatchStatus.upcoming,
          isFavorite: false,
          userRating: null,
          releaseYear: 2027,
          createdAt: 5000,
          updatedAt: 5000,
        ),
        tagIds: <int>[sciFi.id],
      );

      final upcomingOnly = await mediaRepo.queryEntries(
        const EntryFilter(status: WatchStatus.upcoming),
      );
      expect(upcomingOnly.map((e) => e.id).toList(), <String>[e5.id]);
      expect(WatchStatus.fromDbValue('upcoming'), WatchStatus.upcoming);
      expect(upcomingOnly.first.watchedDate, isNull);

      // Query matches notes_plain_text and title
      final byNote = await mediaRepo.queryEntries(
        const EntryFilter(query: 'ORGAN'),
      );
      expect(byNote.map((e) => e.id).toList(), <String>[e1.id]);

      final byTitle = await mediaRepo.queryEntries(
        const EntryFilter(query: 'sever'),
      );
      expect(byTitle.map((e) => e.id).toList(), <String>[e3.id]);

      // Combine mediaType + favoriteOnly + status + tagId
      final combined = await mediaRepo.queryEntries(
        EntryFilter(
          mediaType: MediaType.movie,
          favoriteOnly: true,
          status: WatchStatus.watched,
          tagId: sciFi.id,
        ),
      );
      expect(combined.map((e) => e.id).toList(), <String>[e1.id]);
      expect(combined.first.tags.map((t) => t.id).toList(), <int>[sciFi.id]);

      // All 4 SortOrder values (with nulls last for rating & year)
      final newest = await mediaRepo.queryEntries(
        const EntryFilter(sortOrder: SortOrder.newest),
      );
      expect(newest.map((e) => e.id).toList(), <String>[
        e5.id,
        e4.id,
        e2.id,
        e3.id,
        e1.id,
      ]);

      final highestRating = await mediaRepo.queryEntries(
        const EntryFilter(sortOrder: SortOrder.highestRating),
      );
      expect(highestRating.map((e) => e.id).toList(), <String>[
        e3.id,
        e1.id,
        e4.id,
        e2.id,
        e5.id,
      ]);

      final titleAsc = await mediaRepo.queryEntries(
        const EntryFilter(sortOrder: SortOrder.titleAsc),
      );
      expect(titleAsc.map((e) => e.title).toList(), <String>[
        'Arrival',
        'Before Sunrise',
        'Dune Messiah',
        'Interstellar',
        'Severance',
      ]);

      final yearDesc = await mediaRepo.queryEntries(
        const EntryFilter(sortOrder: SortOrder.yearDesc),
      );
      expect(yearDesc.map((e) => e.id).toList(), <String>[
        e5.id,
        e2.id,
        e1.id,
        e4.id,
        e3.id,
      ]);
    },
  );

  test('createSnapshotTo_produces_integrity_ok_sqlite_file', () async {
    final sciFi = await tagRepo.getOrCreateTag('Sci-Fi');
    await mediaRepo.upsertEntry(
      _makeEntry(title: 'Blade Runner 2049', userRating: 9.0),
      tagIds: <int>[sciFi.id],
    );
    await mediaRepo.upsertEntry(_makeEntry(title: 'Parasite', userRating: 9.5));

    final snapshotPath = p.join(tempDir.path, 'snapshots', "user's backup.db");
    // Pre-create a dummy file to verify createSnapshotTo replaces it cleanly
    await File(snapshotPath).create(recursive: true);
    await File(snapshotPath).writeAsString('stale');

    await dbHelper.createSnapshotTo(snapshotPath);

    final snapshotDb = await databaseFactoryFfi.openDatabase(
      snapshotPath,
      options: OpenDatabaseOptions(readOnly: true),
    );
    try {
      final integrity = await snapshotDb.rawQuery('PRAGMA integrity_check');
      expect(integrity.first.values.first, 'ok');
      final countResult = await snapshotDb.rawQuery(
        'SELECT COUNT(*) FROM media_entries',
      );
      expect(countResult.first.values.first, 2);
    } finally {
      await snapshotDb.close();
    }
  });

  test('upsertEntry_with_null_tagIds_preserves_existing_entry_tags', () async {
    final drama = await tagRepo.getOrCreateTag('Drama');
    final thriller = await tagRepo.getOrCreateTag('Thriller');

    final created = await mediaRepo.upsertEntry(
      _makeEntry(title: 'Memories of Murder'),
      tagIds: <int>[drama.id, thriller.id],
    );
    expect(created.tags.length, 2);

    final updated = await mediaRepo.upsertEntry(
      created.copyWith(title: 'Memories of Murder (Director Cut)'),
      tagIds: null,
    );
    expect(updated.title, 'Memories of Murder (Director Cut)');
    expect(updated.tags.map((t) => t.id).toSet(), <int>{drama.id, thriller.id});

    // Passing an explicit empty list clears tags
    final cleared = await mediaRepo.upsertEntry(updated, tagIds: <int>[]);
    expect(cleared.tags, isEmpty);
  });

  test(
    'watchedDate_autofill_on_insert_and_transition_without_overwriting_clear',
    () async {
      final today = _todayIso();

      // Insert as watched with null date -> auto-filled today
      final watchedOnInsert = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Past Lives',
          watchStatus: WatchStatus.watched,
          watchedDate: null,
        ),
      );
      expect(watchedOnInsert.watchedDate, today);

      // Edit already-watched entry clearing watchedDate to null -> stays null
      final explicitlyCleared = await mediaRepo.upsertEntry(
        watchedOnInsert.copyWith(watchedDate: null),
      );
      expect(explicitlyCleared.watchedDate, isNull);

      // Insert as wantToWatch -> watchedDate stays null
      final planned = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Dune: Part Two',
          watchStatus: WatchStatus.wantToWatch,
          watchedDate: null,
        ),
      );
      expect(planned.watchedDate, isNull);

      // Transition wantToWatch -> watched with null date via upsertEntry -> auto-filled today
      final transitionedUpsert = await mediaRepo.upsertEntry(
        planned.copyWith(watchStatus: WatchStatus.watched, watchedDate: null),
      );
      expect(transitionedUpsert.watchedDate, today);

      // Transition watching -> watched via updateStatus with null date -> auto-filled today
      final watching = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Shogun',
          mediaType: MediaType.series,
          watchStatus: WatchStatus.watching,
        ),
      );
      expect(watching.watchedDate, isNull);
      await mediaRepo.updateStatus(watching.id, WatchStatus.watched);
      expect((await mediaRepo.getById(watching.id))?.watchedDate, today);

      // Explicit date in updateStatus is respected
      await mediaRepo.updateStatus(
        watching.id,
        WatchStatus.watched,
        watchedDate: '2025-05-01',
      );
      expect((await mediaRepo.getById(watching.id))?.watchedDate, '2025-05-01');
    },
  );

  test('validates_title_userRating_and_relative_image_paths', () async {
    await expectLater(
      () => mediaRepo.upsertEntry(_makeEntry(title: '   ')),
      throwsArgumentError,
    );
    for (final badRating in <double>[0.0, 0.25, 8.3, 10.5, -1.0]) {
      await expectLater(
        () => mediaRepo.upsertEntry(
          _makeEntry(title: 'Film', userRating: badRating),
        ),
        throwsArgumentError,
      );
    }
    await expectLater(
      () => mediaRepo.upsertEntry(
        _makeEntry(title: 'Film', posterPath: '/abs/poster.jpg'),
      ),
      throwsArgumentError,
    );
    await expectLater(
      () => mediaRepo.upsertEntry(
        _makeEntry(title: 'Film', backdropPath: r'dir\backdrop.jpg'),
      ),
      throwsArgumentError,
    );

    final valid = await mediaRepo.upsertEntry(
      _makeEntry(title: 'Film', userRating: 8.5, posterPath: 'abc_poster.jpg'),
    );
    await expectLater(
      () => mediaRepo.updateRating(valid.id, 7.2),
      throwsArgumentError,
    );
  });

  test('updates_favorite_rating_notes_referenced_images_and_tags', () async {
    final entry = await mediaRepo.upsertEntry(
      _makeEntry(
        title: 'Oldboy',
        posterPath: 'oldboy_poster.jpg',
        backdropPath: 'oldboy_backdrop.jpg',
        userRating: 9.0,
        isFavorite: false,
      ),
    );
    await mediaRepo.upsertEntry(
      _makeEntry(title: 'No Poster Film', posterPath: null, backdropPath: ''),
    );

    await mediaRepo.toggleFavorite(entry.id, true);
    await mediaRepo.updateRating(entry.id, 9.5);
    await mediaRepo.updateNotes(
      entry.id,
      deltaJson: '[{"insert":"Corridor scene\\n"}]',
      plainText: 'Corridor scene',
      updatedAtMs: 1700001234000,
    );

    final reloaded = await mediaRepo.getById(entry.id);
    expect(reloaded?.isFavorite, isTrue);
    expect(reloaded?.userRating, 9.5);
    expect(reloaded?.notesDeltaJson, '[{"insert":"Corridor scene\\n"}]');
    expect(reloaded?.notesPlainText, 'Corridor scene');
    expect(reloaded?.notesUpdatedAt, 1700001234000);

    final refs = await mediaRepo.getReferencedImageFilenames();
    expect(refs, <String>{'oldboy_poster.jpg', 'oldboy_backdrop.jpg'});

    final custom = await tagRepo.getOrCreateTag('Korean');
    await tagRepo.renameTag(custom.id, 'South Korean');
    final allTags = await tagRepo.getAllTags();
    expect(allTags.any((t) => t.name == 'South Korean'), isTrue);
    expect(allTags.any((t) => t.name == 'Korean'), isFalse);

    await expectLater(() => tagRepo.getOrCreateTag('   '), throwsArgumentError);
    await expectLater(
      () => tagRepo.renameTag(custom.id, ''),
      throwsArgumentError,
    );
  });

  test('escapes_like_wildcards_in_search_query', () async {
    await mediaRepo.upsertEntry(_makeEntry(title: '100% Pure Cinema'));
    await mediaRepo.upsertEntry(_makeEntry(title: '1000 Pure Cinema'));
    await mediaRepo.upsertEntry(_makeEntry(title: 'foo_bar'));
    await mediaRepo.upsertEntry(_makeEntry(title: 'fooxbar'));
    await mediaRepo.upsertEntry(_makeEntry(title: r'a\b test'));

    final percentMatch = await mediaRepo.queryEntries(
      const EntryFilter(query: '100%'),
    );
    expect(percentMatch.map((e) => e.title).toList(), <String>[
      '100% Pure Cinema',
    ]);

    final underscoreMatch = await mediaRepo.queryEntries(
      const EntryFilter(query: 'foo_b'),
    );
    expect(underscoreMatch.map((e) => e.title).toList(), <String>['foo_bar']);

    final backslashMatch = await mediaRepo.queryEntries(
      const EntryFilter(query: r'a\b'),
    );
    expect(backslashMatch.map((e) => e.title).toList(), <String>[r'a\b test']);
  });

  test(
    'createSnapshotTo_preserves_existing_destination_on_failure_and_cleans_tmp',
    () async {
      final existingPath = p.join(tempDir.path, 'existing_backup.db');
      final existingFile = File(existingPath);
      await existingFile.writeAsString('keep-me');

      // Case 1: Opening the DB fails (directory path instead of file).
      final badDbDir = await Directory(p.join(tempDir.path, 'dir_as_db'))
          .create();
      final brokenHelper = DatabaseHelper(
        dbPath: badDbDir.path,
        databaseFactory: databaseFactoryFfi,
      );
      await expectLater(
        () => brokenHelper.createSnapshotTo(existingPath),
        throwsA(isA<DatabaseException>()),
      );
      expect(await existingFile.readAsString(), 'keep-me');
      expect(await File('$existingPath.tmp').exists(), isFalse);

      // Case 2: Successful replacement leaves no sibling .tmp file behind.
      await mediaRepo.upsertEntry(_makeEntry(title: 'Fresh Entry'));
      await dbHelper.createSnapshotTo(existingPath);
      expect(await File('$existingPath.tmp').exists(), isFalse);
      final snapshotDb = await databaseFactoryFfi.openDatabase(
        existingPath,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        final countResult = await snapshotDb.rawQuery(
          'SELECT COUNT(*) FROM media_entries',
        );
        expect(countResult.first.values.first, 1);
      } finally {
        await snapshotDb.close();
      }
    },
  );

  test(
    'database_reopens_after_underlying_handle_is_closed_externally',
    () async {
      await mediaRepo.upsertEntry(_makeEntry(title: 'Before External Close'));
      final firstDb = await dbHelper.database;
      expect(firstDb.isOpen, isTrue);

      await firstDb.close();
      expect(firstDb.isOpen, isFalse);

      final reopenedDb = await dbHelper.database;
      expect(reopenedDb.isOpen, isTrue);
      expect(await mediaRepo.countEntries(), 1);
    },
  );

  test('supportsVacuumInto_checks_sqlite_3_27_0_threshold', () {
    expect(DatabaseHelper.supportsVacuumInto('3.8.10'), isFalse);
    expect(DatabaseHelper.supportsVacuumInto('3.22.0'), isFalse);
    expect(DatabaseHelper.supportsVacuumInto('3.26.9'), isFalse);
    expect(DatabaseHelper.supportsVacuumInto('3.27.0'), isTrue);
    expect(DatabaseHelper.supportsVacuumInto('3.45.1'), isTrue);
    expect(DatabaseHelper.supportsVacuumInto('4.0.0'), isTrue);
    expect(DatabaseHelper.supportsVacuumInto('invalid'), isFalse);
    expect(DatabaseHelper.supportsVacuumInto('3'), isFalse);
  });

  test(
    'upsertEntry_advances_updatedAt_on_update_while_preserving_createdAt',
    () async {
      const seededTimestamp = 1700000000000;
      final existing = await mediaRepo.upsertEntry(
        _makeEntry(
          title: 'Original',
          createdAt: seededTimestamp,
          updatedAt: seededTimestamp,
        ),
      );
      expect(existing.createdAt, seededTimestamp);
      expect(existing.updatedAt, seededTimestamp);

      final updated = await mediaRepo.upsertEntry(
        existing.copyWith(title: 'Updated'),
      );
      expect(updated.title, 'Updated');
      expect(updated.createdAt, seededTimestamp);
      expect(updated.updatedAt, greaterThan(seededTimestamp));

      final reloaded = await mediaRepo.getById(existing.id);
      expect(reloaded?.updatedAt, updated.updatedAt);
      expect(reloaded?.createdAt, seededTimestamp);
    },
  );

  test(
    'createSnapshotTo_serializes_concurrent_snapshots_without_tmp_leftovers',
    () async {
      await mediaRepo.upsertEntry(_makeEntry(title: 'Concurrent One'));
      await mediaRepo.upsertEntry(_makeEntry(title: 'Concurrent Two'));

      final snapshotDir = Directory(
        p.join(tempDir.path, 'concurrent_snapshots'),
      );
      final snapshotPath = p.join(snapshotDir.path, 'backup.db');

      await Future.wait<void>(<Future<void>>[
        dbHelper.createSnapshotTo(snapshotPath),
        dbHelper.createSnapshotTo(snapshotPath),
      ]);

      final entries = await snapshotDir.list().toList();
      expect(entries.where((e) => e.path.endsWith('.tmp')), isEmpty);
      expect(await File(snapshotPath).exists(), isTrue);

      final snapshotDb = await databaseFactoryFfi.openDatabase(
        snapshotPath,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        final integrity = await snapshotDb.rawQuery('PRAGMA integrity_check');
        expect(integrity.first.values.first, 'ok');
        final countResult = await snapshotDb.rawQuery(
          'SELECT COUNT(*) FROM media_entries',
        );
        expect(countResult.first.values.first, 2);
      } finally {
        await snapshotDb.close();
      }
    },
  );

  test('isWalCheckpointComplete_evaluates_sqlite_checkpoint_rows', () {
    expect(
      DatabaseHelper.isWalCheckpointComplete(<Map<String, Object?>>[
        <String, Object?>{'busy': 0, 'log': -1, 'checkpointed': -1},
      ]),
      isTrue,
    );
    expect(
      DatabaseHelper.isWalCheckpointComplete(<Map<String, Object?>>[
        <String, Object?>{'busy': 0, 'log': 10, 'checkpointed': 10},
      ]),
      isTrue,
    );
    expect(
      DatabaseHelper.isWalCheckpointComplete(<Map<String, Object?>>[
        <String, Object?>{'busy': 1, 'log': 10, 'checkpointed': 10},
      ]),
      isFalse,
    );
    expect(
      DatabaseHelper.isWalCheckpointComplete(<Map<String, Object?>>[
        <String, Object?>{'busy': 0, 'log': 10, 'checkpointed': 7},
      ]),
      isFalse,
    );
    expect(
      DatabaseHelper.isWalCheckpointComplete(const <Map<String, Object?>>[]),
      isFalse,
    );
    expect(
      DatabaseHelper.isWalCheckpointComplete(<Map<String, Object?>>[
        <String, Object?>{'busy': null, 'log': 10, 'checkpointed': 10},
      ]),
      isFalse,
    );
  });
}

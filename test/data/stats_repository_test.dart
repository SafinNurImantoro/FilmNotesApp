import 'package:flutter_test/flutter_test.dart';
import 'package:scenema/data/db/database_helper.dart';
import 'package:scenema/data/db/models/media_entry.dart';
import 'package:scenema/data/db/repositories/media_repository.dart';
import 'package:scenema/data/db/repositories/stats_repository.dart';
import 'package:scenema/data/db/repositories/tag_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late DatabaseHelper dbHelper;
  late MediaRepository mediaRepository;
  late TagRepository tagRepository;
  late StatsRepository statsRepository;

  final fixedNow = DateTime(2026, 3, 31, 12, 0);

  setUp(() async {
    dbHelper = DatabaseHelper(
      dbPath: inMemoryDatabasePath,
      databaseFactory: databaseFactoryFfi,
    );
    mediaRepository = MediaRepository(dbHelper);
    tagRepository = TagRepository(dbHelper);
    statsRepository = StatsRepository(dbHelper, now: () => fixedNow);
  });

  tearDown(() async {
    await dbHelper.close();
  });

  MediaEntry makeEntry({
    required String id,
    required String title,
    MediaType mediaType = MediaType.movie,
    WatchStatus watchStatus = WatchStatus.watched,
    double? userRating,
    bool isFavorite = false,
    String? watchedDate,
    String? notesPlainText,
  }) {
    final nowMs = fixedNow.millisecondsSinceEpoch;
    return MediaEntry(
      id: id,
      mediaType: mediaType,
      title: title,
      watchStatus: watchStatus,
      userRating: userRating,
      isFavorite: isFavorite,
      watchedDate: watchedDate,
      notesPlainText: notesPlainText,
      createdAt: nowMs,
      updatedAt: nowMs,
    );
  }

  test('stats_handles_empty_database_gracefully', () async {
    final summary = await statsRepository.computeStats(months: 6);

    expect(summary.watchedMovies, 0);
    expect(summary.watchedSeries, 0);
    expect(summary.totalWatched, 0);
    expect(summary.avgUserRating, isNull);
    expect(summary.totalFavorites, 0);
    expect(summary.totalWithNotes, 0);
    expect(summary.countWatched, 0);
    expect(summary.countWatching, 0);
    expect(summary.countWantToWatch, 0);
    expect(summary.countUpcoming, 0);
    expect(summary.totalEntries, 0);
    expect(summary.isEmpty, isTrue);
    expect(summary.topTags, isEmpty);
    expect(summary.topTagsFallbackToAll, isFalse);
    expect(
      summary.monthlyCounts.map((m) => '${m.yearMonth}:${m.count}').toList(),
      <String>[
        '2025-10:0',
        '2025-11:0',
        '2025-12:0',
        '2026-01:0',
        '2026-02:0',
        '2026-03:0',
      ],
    );

    expect(
      () => statsRepository.computeStats(months: 0),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('stats_scopes_totals_and_monthly_chart_to_watched_only', () async {
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'w1',
        title: 'Watched Movie Feb',
        mediaType: MediaType.movie,
        watchStatus: WatchStatus.watched,
        userRating: 9.0,
        isFavorite: true,
        watchedDate: '2026-02-14',
        notesPlainText: 'Great pacing!\n',
      ),
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'w2',
        title: 'Watched Series Feb',
        mediaType: MediaType.series,
        watchStatus: WatchStatus.watched,
        userRating: 8.0,
        isFavorite: false,
        watchedDate: '2026-02-28',
        notesPlainText: '\n',
      ),
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'w3',
        title: 'Watched Movie Dec',
        mediaType: MediaType.movie,
        watchStatus: WatchStatus.watched,
        userRating: null,
        isFavorite: false,
        watchedDate: '2025-12-01',
        notesPlainText: '  \r\n  ',
      ),
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'w4',
        title: 'Watched Movie Earlier Year',
        mediaType: MediaType.movie,
        watchStatus: WatchStatus.watched,
        userRating: 7.0,
        isFavorite: false,
        watchedDate: '2025-07-10',
        notesPlainText: '',
      ),
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'w5',
        title: 'Watched Movie Too Old',
        mediaType: MediaType.movie,
        watchStatus: WatchStatus.watched,
        userRating: null,
        isFavorite: false,
        watchedDate: '2024-01-05',
        notesPlainText: null,
      ),
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'ing1',
        title: 'Watching Series',
        mediaType: MediaType.series,
        watchStatus: WatchStatus.watching,
        userRating: 10.0,
        isFavorite: true,
        watchedDate: '2026-03-10',
        notesPlainText: 'Mid-season twist',
      ),
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'want1',
        title: 'Want Movie',
        mediaType: MediaType.movie,
        watchStatus: WatchStatus.wantToWatch,
        userRating: 6.0,
        isFavorite: true,
        watchedDate: '2026-03-20',
        notesPlainText: '   \n',
      ),
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'up1',
        title: 'Upcoming Movie',
        mediaType: MediaType.movie,
        watchStatus: WatchStatus.upcoming,
      ),
    );

    final sixMonth = await statsRepository.computeStats(months: 6);
    expect(sixMonth.watchedMovies, 4);
    expect(sixMonth.watchedSeries, 1);
    expect(sixMonth.totalWatched, 5);
    expect(sixMonth.countWatched, 5);
    expect(sixMonth.countWatching, 1);
    expect(sixMonth.countWantToWatch, 1);
    expect(sixMonth.countUpcoming, 1);
    expect(sixMonth.totalEntries, 8);
    expect(sixMonth.isEmpty, isFalse);
    // Ratings across ALL entries: (9 + 8 + 7 + 10 + 6) / 5 = 8.0
    expect(sixMonth.avgUserRating, closeTo(8.0, 1e-9));
    // Favorites across ALL entries: w1, ing1, want1
    expect(sixMonth.totalFavorites, 3);
    // Non-blank notes across ALL entries: w1, ing1 (ignores "\n", "  \r\n  ", "", null)
    expect(sixMonth.totalWithNotes, 2);
    // Monthly counts strictly watched and within [2025-10, 2026-03] (handles Mar 31 -> Feb without rollover)
    expect(
      sixMonth.monthlyCounts.map((m) => '${m.yearMonth}:${m.count}').toList(),
      <String>[
        '2025-10:0',
        '2025-11:0',
        '2025-12:1',
        '2026-01:0',
        '2026-02:2',
        '2026-03:0',
      ],
    );

    final twelveMonth = await statsRepository.computeStats(months: 12);
    expect(twelveMonth.monthlyCounts.length, 12);
    expect(
      twelveMonth.monthlyCounts
          .map((m) => '${m.yearMonth}:${m.count}')
          .toList(),
      <String>[
        '2025-04:0',
        '2025-05:0',
        '2025-06:0',
        '2025-07:1',
        '2025-08:0',
        '2025-09:0',
        '2025-10:0',
        '2025-11:0',
        '2025-12:1',
        '2026-01:0',
        '2026-02:2',
        '2026-03:0',
      ],
    );
  });

  test('stats_top_tags_falls_back_to_all_when_zero_watched', () async {
    final action = await tagRepository.getOrCreateTag('Action');
    final drama = await tagRepository.getOrCreateTag('Drama');
    final anime = await tagRepository.getOrCreateTag('Anime');
    final comedy = await tagRepository.getOrCreateTag('Comedy');
    final horror = await tagRepository.getOrCreateTag('Horror');
    final romance = await tagRepository.getOrCreateTag('Romance');

    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'u1',
        title: 'Planned 1',
        watchStatus: WatchStatus.wantToWatch,
      ),
      tagIds: <int>[drama.id, action.id, anime.id, comedy.id, horror.id, romance.id],
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'u2',
        title: 'Watching 1',
        watchStatus: WatchStatus.watching,
      ),
      tagIds: <int>[drama.id, action.id],
    );

    final summary = await statsRepository.computeStats(months: 6);

    expect(summary.totalWatched, 0);
    expect(summary.topTagsFallbackToAll, isTrue);
    expect(summary.topTags.length, 5);
    expect(summary.topTags[0], const TagStat(name: 'Action', count: 2));
    expect(summary.topTags[1], const TagStat(name: 'Drama', count: 2));
    expect(summary.topTags[2], const TagStat(name: 'Anime', count: 1));
    expect(summary.topTags[3], const TagStat(name: 'Comedy', count: 1));
    expect(summary.topTags[4], const TagStat(name: 'Horror', count: 1));
  });

  test('stats_top_tags_uses_watched_only_when_watched_entries_exist', () async {
    final scifi = await tagRepository.getOrCreateTag('Sci-Fi');
    final horror = await tagRepository.getOrCreateTag('Horror');

    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'watched-1',
        title: 'Watched Sci-Fi',
        watchStatus: WatchStatus.watched,
        watchedDate: '2026-03-01',
      ),
      tagIds: <int>[scifi.id],
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'plan-1',
        title: 'Plan Horror 1',
        watchStatus: WatchStatus.wantToWatch,
      ),
      tagIds: <int>[horror.id],
    );
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'plan-2',
        title: 'Plan Horror 2',
        watchStatus: WatchStatus.watching,
      ),
      tagIds: <int>[horror.id],
    );

    final summary = await statsRepository.computeStats(months: 6);

    expect(summary.totalWatched, 1);
    expect(summary.topTagsFallbackToAll, isFalse);
    expect(summary.topTags, const <TagStat>[TagStat(name: 'Sci-Fi', count: 1)]);
  });

  test('stats_is_not_empty_when_only_upcoming_entries_exist', () async {
    await mediaRepository.upsertEntry(
      makeEntry(
        id: 'only-up',
        title: 'Dune Messiah',
        watchStatus: WatchStatus.upcoming,
      ),
    );

    final summary = await statsRepository.computeStats(months: 6);
    expect(summary.countUpcoming, 1);
    expect(summary.totalEntries, 1);
    expect(summary.isEmpty, isFalse);
  });
}

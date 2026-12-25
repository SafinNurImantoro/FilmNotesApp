import '../database_helper.dart';

class TagStat {
  const TagStat({
    required this.name,
    required this.count,
  });

  final String name;
  final int count;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TagStat && other.name == name && other.count == count;
  }

  @override
  int get hashCode => Object.hash(name, count);

  @override
  String toString() => 'TagStat(name: $name, count: $count)';
}

class MonthlyWatchCount {
  const MonthlyWatchCount({
    required this.yearMonth,
    required this.count,
  });

  final String yearMonth;
  final int count;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MonthlyWatchCount &&
        other.yearMonth == yearMonth &&
        other.count == count;
  }

  @override
  int get hashCode => Object.hash(yearMonth, count);

  @override
  String toString() =>
      'MonthlyWatchCount(yearMonth: $yearMonth, count: $count)';
}

class StatsSummary {
  const StatsSummary({
    required this.watchedMovies,
    required this.watchedSeries,
    required this.totalWatched,
    required this.avgUserRating,
    required this.totalFavorites,
    required this.totalWithNotes,
    required this.countWatched,
    required this.countWatching,
    required this.countWantToWatch,
    required this.countUpcoming,
    required this.topTags,
    required this.topTagsFallbackToAll,
    required this.monthlyCounts,
  });

  final int watchedMovies;
  final int watchedSeries;
  final int totalWatched;
  final double? avgUserRating;
  final int totalFavorites;
  final int totalWithNotes;
  final int countWatched;
  final int countWatching;
  final int countWantToWatch;
  final int countUpcoming;
  final List<TagStat> topTags;
  final bool topTagsFallbackToAll;
  final List<MonthlyWatchCount> monthlyCounts;

  int get totalEntries =>
      countWatched + countWatching + countWantToWatch + countUpcoming;

  bool get isEmpty => totalEntries == 0;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is StatsSummary &&
        other.watchedMovies == watchedMovies &&
        other.watchedSeries == watchedSeries &&
        other.totalWatched == totalWatched &&
        other.avgUserRating == avgUserRating &&
        other.totalFavorites == totalFavorites &&
        other.totalWithNotes == totalWithNotes &&
        other.countWatched == countWatched &&
        other.countWatching == countWatching &&
        other.countWantToWatch == countWantToWatch &&
        other.countUpcoming == countUpcoming &&
        other.topTagsFallbackToAll == topTagsFallbackToAll &&
        _listsEqual(other.topTags, topTags) &&
        _listsEqual(other.monthlyCounts, monthlyCounts);
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
        watchedMovies,
        watchedSeries,
        totalWatched,
        avgUserRating,
        totalFavorites,
        totalWithNotes,
        countWatched,
        countWatching,
        countWantToWatch,
        countUpcoming,
        topTagsFallbackToAll,
        Object.hashAll(topTags),
        Object.hashAll(monthlyCounts),
      ]);

  @override
  String toString() {
    return 'StatsSummary('
        'watchedMovies: $watchedMovies, '
        'watchedSeries: $watchedSeries, '
        'totalWatched: $totalWatched, '
        'avgUserRating: $avgUserRating, '
        'totalFavorites: $totalFavorites, '
        'totalWithNotes: $totalWithNotes, '
        'countWatched: $countWatched, '
        'countWatching: $countWatching, '
        'countWantToWatch: $countWantToWatch, '
        'countUpcoming: $countUpcoming, '
        'topTags: $topTags, '
        'topTagsFallbackToAll: $topTagsFallbackToAll, '
        'monthlyCounts: $monthlyCounts)';
  }
}

class StatsRepository {
  StatsRepository(this._databaseHelper, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  static const int _topTagLimit = 5;

  final DatabaseHelper _databaseHelper;
  final DateTime Function() _now;

  Future<StatsSummary> computeStats({int months = 6}) async {
    if (months < 1) {
      throw ArgumentError.value(
        months,
        'months',
        'Months window must be at least 1.',
      );
    }

    final db = await _databaseHelper.database;

    final aggregateRows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN watch_status = 'watched' AND media_type = 'movie' THEN 1 ELSE 0 END), 0) AS watched_movies,
        COALESCE(SUM(CASE WHEN watch_status = 'watched' AND media_type = 'series' THEN 1 ELSE 0 END), 0) AS watched_series,
        COALESCE(SUM(CASE WHEN watch_status = 'watched' THEN 1 ELSE 0 END), 0) AS count_watched,
        COALESCE(SUM(CASE WHEN watch_status = 'watching' THEN 1 ELSE 0 END), 0) AS count_watching,
        COALESCE(SUM(CASE WHEN watch_status = 'want_to_watch' THEN 1 ELSE 0 END), 0) AS count_want_to_watch,
        COALESCE(SUM(CASE WHEN watch_status = 'upcoming' THEN 1 ELSE 0 END), 0) AS count_upcoming,
        AVG(user_rating) AS avg_user_rating,
        COALESCE(SUM(CASE WHEN is_favorite = 1 THEN 1 ELSE 0 END), 0) AS total_favorites,
        COALESCE(SUM(CASE WHEN TRIM(REPLACE(REPLACE(COALESCE(notes_plain_text, ''), CHAR(10), ''), CHAR(13), '')) != '' THEN 1 ELSE 0 END), 0) AS total_with_notes
      FROM media_entries
    ''');

    final row = aggregateRows.first;
    final watchedMovies = _asInt(row['watched_movies']);
    final watchedSeries = _asInt(row['watched_series']);
    final countWatched = _asInt(row['count_watched']);
    final countWatching = _asInt(row['count_watching']);
    final countWantToWatch = _asInt(row['count_want_to_watch']);
    final countUpcoming = _asInt(row['count_upcoming']);
    final avgUserRating = (row['avg_user_rating'] as num?)?.toDouble();
    final totalFavorites = _asInt(row['total_favorites']);
    final totalWithNotes = _asInt(row['total_with_notes']);
    final totalWatched = countWatched;

    final List<Map<String, Object?>> tagRows;
    final bool useAllFallback = totalWatched == 0;
    if (!useAllFallback) {
      tagRows = await db.rawQuery(
        '''
        SELECT t.name AS name, COUNT(*) AS cnt
        FROM entry_tags et
        INNER JOIN tags t ON t.id = et.tag_id
        INNER JOIN media_entries me ON me.id = et.entry_id
        WHERE me.watch_status = 'watched'
        GROUP BY t.id, t.name
        ORDER BY cnt DESC, t.name COLLATE NOCASE ASC
        LIMIT ?
        ''',
        <Object?>[_topTagLimit],
      );
    } else {
      tagRows = await db.rawQuery(
        '''
        SELECT t.name AS name, COUNT(*) AS cnt
        FROM entry_tags et
        INNER JOIN tags t ON t.id = et.tag_id
        GROUP BY t.id, t.name
        ORDER BY cnt DESC, t.name COLLATE NOCASE ASC
        LIMIT ?
        ''',
        <Object?>[_topTagLimit],
      );
    }

    final topTags = List<TagStat>.unmodifiable(
      tagRows.map(
        (tagRow) => TagStat(
          name: tagRow['name']! as String,
          count: _asInt(tagRow['cnt']),
        ),
      ),
    );
    final topTagsFallbackToAll = useAllFallback && topTags.isNotEmpty;

    final now = _now();
    final buckets = List<String>.generate(months, (index) {
      final offset = months - 1 - index;
      final bucketDate = DateTime(now.year, now.month - offset, 1);
      final year = bucketDate.year.toString().padLeft(4, '0');
      final month = bucketDate.month.toString().padLeft(2, '0');
      return '$year-$month';
    });

    final monthlyRows = await db.rawQuery(
      '''
      SELECT substr(watched_date, 1, 7) AS ym, COUNT(*) AS cnt
      FROM media_entries
      WHERE watch_status = 'watched'
        AND watched_date IS NOT NULL
        AND length(watched_date) >= 7
        AND substr(watched_date, 1, 7) >= ?
        AND substr(watched_date, 1, 7) <= ?
      GROUP BY ym
      ''',
      <Object?>[buckets.first, buckets.last],
    );

    final countsByMonth = <String, int>{
      for (final monthlyRow in monthlyRows)
        monthlyRow['ym']! as String: _asInt(monthlyRow['cnt']),
    };

    final monthlyCounts = List<MonthlyWatchCount>.unmodifiable(
      buckets.map(
        (ym) => MonthlyWatchCount(
          yearMonth: ym,
          count: countsByMonth[ym] ?? 0,
        ),
      ),
    );

    return StatsSummary(
      watchedMovies: watchedMovies,
      watchedSeries: watchedSeries,
      totalWatched: totalWatched,
      avgUserRating: avgUserRating,
      totalFavorites: totalFavorites,
      totalWithNotes: totalWithNotes,
      countWatched: countWatched,
      countWatching: countWatching,
      countWantToWatch: countWantToWatch,
      countUpcoming: countUpcoming,
      topTags: topTags,
      topTagsFallbackToAll: topTagsFallbackToAll,
      monthlyCounts: monthlyCounts,
    );
  }

  static int _asInt(Object? value) => (value as num?)?.toInt() ?? 0;
}

bool _listsEqual<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

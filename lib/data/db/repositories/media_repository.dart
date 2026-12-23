import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../database_helper.dart';
import '../models/media_entry.dart';
import '../models/tag.dart';

class MediaRepository {
  MediaRepository(this._databaseHelper);

  static const Uuid _uuid = Uuid();
  static const int _tagBatchChunkSize = 900;

  final DatabaseHelper _databaseHelper;

  Future<MediaEntry> upsertEntry(MediaEntry entry, {List<int>? tagIds}) async {
    final trimmedTitle = _validateAndTrimTitle(entry.title);
    _validateUserRating(entry.userRating);
    _validateImageFilename(entry.posterPath, 'posterPath');
    _validateImageFilename(entry.backdropPath, 'backdropPath');

    final db = await _databaseHelper.database;
    final entryId = entry.id.isEmpty ? _uuid.v4() : entry.id;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    return db.transaction((txn) async {
      final existingRows = await txn.query(
        'media_entries',
        columns: <String>['id', 'watch_status', 'created_at'],
        where: 'id = ?',
        whereArgs: <Object?>[entryId],
        limit: 1,
      );

      if (existingRows.isEmpty) {
        final watchedDate =
            entry.watchStatus == WatchStatus.watched &&
                entry.watchedDate == null
            ? _todayIsoDate()
            : entry.watchedDate;
        final createdAt = entry.createdAt > 0 ? entry.createdAt : nowMs;
        final insertUpdatedAt = entry.updatedAt > 0 ? entry.updatedAt : nowMs;
        final toInsert = entry.copyWith(
          id: entryId,
          title: trimmedTitle,
          watchedDate: watchedDate,
          createdAt: createdAt,
          updatedAt: insertUpdatedAt,
        );
        await txn.insert('media_entries', toInsert.toMap());
      } else {
        final existing = existingRows.first;
        final prevStatus = WatchStatus.fromDbValue(
          existing['watch_status']! as String,
        );
        final existingCreatedAt = existing['created_at']! as int;
        final watchedDate =
            prevStatus != WatchStatus.watched &&
                entry.watchStatus == WatchStatus.watched &&
                entry.watchedDate == null
            ? _todayIsoDate()
            : entry.watchedDate;
        final toUpdate = entry.copyWith(
          id: entryId,
          title: trimmedTitle,
          watchedDate: watchedDate,
          createdAt: existingCreatedAt,
          updatedAt: nowMs,
        );
        await txn.update(
          'media_entries',
          toUpdate.toMap(),
          where: 'id = ?',
          whereArgs: <Object?>[entryId],
        );
      }

      if (tagIds != null) {
        await txn.delete(
          'entry_tags',
          where: 'entry_id = ?',
          whereArgs: <Object?>[entryId],
        );
        final uniqueTagIds = tagIds.toSet();
        if (uniqueTagIds.isNotEmpty) {
          final batch = txn.batch();
          for (final tagId in uniqueTagIds) {
            batch.insert('entry_tags', <String, Object?>{
              'entry_id': entryId,
              'tag_id': tagId,
            });
          }
          await batch.commit(noResult: true);
        }
      }

      final hydrated = await _getByIdWithExecutor(txn, entryId);
      return hydrated!;
    });
  }

  Future<MediaEntry?> getById(String id) async {
    final db = await _databaseHelper.database;
    return _getByIdWithExecutor(db, id);
  }

  Future<MediaEntry?> findByTmdb(int tmdbId, MediaType type) async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      'media_entries',
      where: 'tmdb_id = ? AND media_type = ?',
      whereArgs: <Object?>[tmdbId, type.dbValue],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final entryMap = rows.first;
    final tagsByEntry = await _fetchTagsByEntryIds(db, <String>[
      entryMap['id']! as String,
    ]);
    return MediaEntry.fromMap(
      entryMap,
      tags: tagsByEntry[entryMap['id']! as String] ?? const <Tag>[],
    );
  }

  Future<List<MediaEntry>> queryEntries(EntryFilter filter) async {
    final db = await _databaseHelper.database;
    final queryParts = _buildFilterQuery(filter);

    final rows = await db.rawQuery(
      'SELECT me.* FROM media_entries me ${queryParts.whereSql} '
      'ORDER BY ${queryParts.orderBySql}',
      queryParts.whereArgs,
    );
    if (rows.isEmpty) {
      return const <MediaEntry>[];
    }

    final ids = rows.map((row) => row['id']! as String).toList();
    final tagsByEntry = await _fetchTagsByEntryIds(db, ids);
    return rows.map((row) {
      final id = row['id']! as String;
      return MediaEntry.fromMap(row, tags: tagsByEntry[id] ?? const <Tag>[]);
    }).toList();
  }

  /// Lightweight projection for the Home poster grid that applies identical
  /// filter/search/sort SQL (including `notes_plain_text` matching) without
  /// transferring large text blobs or joining `entry_tags`.
  Future<List<MediaEntry>> queryHomeSummaries(EntryFilter filter) async {
    final db = await _databaseHelper.database;
    final queryParts = _buildFilterQuery(filter);

    final rows = await db.rawQuery(
      'SELECT me.id, me.tmdb_id, me.media_type, me.title, me.release_year, '
      'me.poster_path, me.backdrop_path, me.user_rating, me.watch_status, '
      'me.is_favorite, me.created_at, me.updated_at '
      'FROM media_entries me ${queryParts.whereSql} '
      'ORDER BY ${queryParts.orderBySql}',
      queryParts.whereArgs,
    );
    if (rows.isEmpty) {
      return const <MediaEntry>[];
    }
    return rows.map(MediaEntry.fromMap).toList();
  }

  /// Batch-resolves existing local entry IDs for TMDB search results to avoid
  /// N+1 `findByTmdb` queries.
  Future<Map<(int, MediaType), String>> findExistingIdsByTmdbKeys(
    Iterable<(int, MediaType)> keys,
  ) async {
    final keySet = keys.toSet();
    if (keySet.isEmpty) {
      return const <(int, MediaType), String>{};
    }

    final db = await _databaseHelper.database;
    final uniqueIds = keySet.map((k) => k.$1).toSet().toList();
    final matches = <(int, MediaType), String>{};

    for (
      var offset = 0;
      offset < uniqueIds.length;
      offset += _tagBatchChunkSize
    ) {
      final end = offset + _tagBatchChunkSize > uniqueIds.length
          ? uniqueIds.length
          : offset + _tagBatchChunkSize;
      final chunk = uniqueIds.sublist(offset, end);
      final placeholders = List<String>.filled(chunk.length, '?').join(', ');
      final rows = await db.rawQuery(
        'SELECT id, tmdb_id, media_type FROM media_entries '
        'WHERE tmdb_id IN ($placeholders)',
        chunk,
      );
      for (final row in rows) {
        final tmdbId = row['tmdb_id'] as int?;
        if (tmdbId == null) continue;
        final mediaType = MediaType.fromDbValue(row['media_type']! as String);
        final key = (tmdbId, mediaType);
        if (keySet.contains(key)) {
          matches[key] = row['id']! as String;
        }
      }
    }

    return matches;
  }

  ({String whereSql, List<Object?> whereArgs, String orderBySql})
  _buildFilterQuery(EntryFilter filter) {
    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    final trimmedQuery = filter.query.trim();
    if (trimmedQuery.isNotEmpty) {
      final escaped = trimmedQuery
          .toLowerCase()
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final pattern = '%$escaped%';
      whereClauses.add(
        "(LOWER(me.title) LIKE ? ESCAPE '\\' "
        "OR LOWER(COALESCE(me.notes_plain_text, '')) LIKE ? ESCAPE '\\')",
      );
      whereArgs
        ..add(pattern)
        ..add(pattern);
    }

    if (filter.mediaType != null) {
      whereClauses.add('me.media_type = ?');
      whereArgs.add(filter.mediaType!.dbValue);
    }

    if (filter.favoriteOnly) {
      whereClauses.add('me.is_favorite = 1');
    }

    if (filter.status != null) {
      whereClauses.add('me.watch_status = ?');
      whereArgs.add(filter.status!.dbValue);
    }

    if (filter.tagId != null) {
      whereClauses.add(
        'EXISTS (SELECT 1 FROM entry_tags et '
        'WHERE et.entry_id = me.id AND et.tag_id = ?)',
      );
      whereArgs.add(filter.tagId);
    }

    final whereSql = whereClauses.isEmpty
        ? ''
        : 'WHERE ${whereClauses.join(' AND ')}';
    final orderBySql = _orderByClause(filter.sortOrder);

    return (
      whereSql: whereSql,
      whereArgs: whereArgs,
      orderBySql: orderBySql,
    );
  }

  Future<void> deleteEntry(String id) async {
    final db = await _databaseHelper.database;
    await db.delete('media_entries', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<void> toggleFavorite(String id, bool isFavorite) async {
    final db = await _databaseHelper.database;
    await db.update(
      'media_entries',
      <String, Object?>{
        'is_favorite': isFavorite ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> updateRating(String id, double? rating) async {
    _validateUserRating(rating);
    final db = await _databaseHelper.database;
    await db.update(
      'media_entries',
      <String, Object?>{
        'user_rating': rating,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> updateStatus(
    String id,
    WatchStatus status, {
    String? watchedDate,
  }) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'media_entries',
        columns: <String>['watch_status', 'watched_date'],
        where: 'id = ?',
        whereArgs: <Object?>[id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        return;
      }
      final existing = existingRows.first;
      final prevStatus = WatchStatus.fromDbValue(
        existing['watch_status']! as String,
      );
      final existingWatchedDate = existing['watched_date'] as String?;

      final String? nextWatchedDate;
      if (watchedDate != null) {
        nextWatchedDate = watchedDate;
      } else if (prevStatus != WatchStatus.watched &&
          status == WatchStatus.watched &&
          existingWatchedDate == null) {
        nextWatchedDate = _todayIsoDate();
      } else {
        nextWatchedDate = existingWatchedDate;
      }

      await txn.update(
        'media_entries',
        <String, Object?>{
          'watch_status': status.dbValue,
          'watched_date': nextWatchedDate,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
    });
  }

  Future<void> updateNotes(
    String id, {
    required String? deltaJson,
    required String? plainText,
    required int updatedAtMs,
  }) async {
    final db = await _databaseHelper.database;
    await db.update(
      'media_entries',
      <String, Object?>{
        'notes_delta_json': deltaJson,
        'notes_plain_text': plainText,
        'notes_updated_at': updatedAtMs,
        'updated_at': updatedAtMs,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<int> countEntries() async {
    final db = await _databaseHelper.database;
    final rows = await db.rawQuery('SELECT COUNT(*) FROM media_entries');
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  Future<Set<String>> getReferencedImageFilenames() async {
    final db = await _databaseHelper.database;
    final rows = await db.rawQuery(
      'SELECT poster_path, backdrop_path FROM media_entries '
      "WHERE (poster_path IS NOT NULL AND poster_path != '') "
      "OR (backdrop_path IS NOT NULL AND backdrop_path != '')",
    );
    final filenames = <String>{};
    for (final row in rows) {
      final poster = row['poster_path'] as String?;
      if (poster != null && poster.isNotEmpty) {
        filenames.add(poster);
      }
      final backdrop = row['backdrop_path'] as String?;
      if (backdrop != null && backdrop.isNotEmpty) {
        filenames.add(backdrop);
      }
    }
    return filenames;
  }

  Future<MediaEntry?> _getByIdWithExecutor(
    DatabaseExecutor executor,
    String id,
  ) async {
    final rows = await executor.query(
      'media_entries',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final tagsByEntry = await _fetchTagsByEntryIds(executor, <String>[id]);
    return MediaEntry.fromMap(
      rows.first,
      tags: tagsByEntry[id] ?? const <Tag>[],
    );
  }

  Future<Map<String, List<Tag>>> _fetchTagsByEntryIds(
    DatabaseExecutor executor,
    List<String> entryIds,
  ) async {
    final result = <String, List<Tag>>{};
    for (
      var offset = 0;
      offset < entryIds.length;
      offset += _tagBatchChunkSize
    ) {
      final end = offset + _tagBatchChunkSize > entryIds.length
          ? entryIds.length
          : offset + _tagBatchChunkSize;
      final chunk = entryIds.sublist(offset, end);
      final placeholders = List<String>.filled(chunk.length, '?').join(', ');
      final rows = await executor.rawQuery(
        'SELECT et.entry_id, t.id, t.name, t.is_default '
        'FROM entry_tags et '
        'INNER JOIN tags t ON t.id = et.tag_id '
        'WHERE et.entry_id IN ($placeholders) '
        'ORDER BY t.name COLLATE NOCASE ASC',
        chunk,
      );
      for (final row in rows) {
        final entryId = row['entry_id']! as String;
        result.putIfAbsent(entryId, () => <Tag>[]).add(Tag.fromMap(row));
      }
    }
    return result;
  }

  static String _orderByClause(SortOrder sortOrder) {
    return switch (sortOrder) {
      SortOrder.newest =>
        'me.created_at DESC, me.updated_at DESC, me.title COLLATE NOCASE ASC',
      SortOrder.highestRating =>
        'CASE WHEN me.user_rating IS NULL THEN 1 ELSE 0 END ASC, '
            'me.user_rating DESC, me.title COLLATE NOCASE ASC',
      SortOrder.titleAsc => 'me.title COLLATE NOCASE ASC, me.created_at DESC',
      SortOrder.yearDesc =>
        'CASE WHEN me.release_year IS NULL THEN 1 ELSE 0 END ASC, '
            'me.release_year DESC, me.title COLLATE NOCASE ASC',
    };
  }

  static String _validateAndTrimTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Title must not be blank.');
    }
    return trimmed;
  }

  static void _validateUserRating(double? rating) {
    if (rating == null) {
      return;
    }
    if (rating.isNaN || rating.isInfinite || rating < 0.5 || rating > 10.0) {
      throw ArgumentError.value(
        rating,
        'userRating',
        'Rating must be between 0.5 and 10.0.',
      );
    }
    final doubled = rating * 2;
    if ((doubled - doubled.roundToDouble()).abs() > 1e-9) {
      throw ArgumentError.value(
        rating,
        'userRating',
        'Rating must be a multiple of 0.5.',
      );
    }
  }

  static void _validateImageFilename(String? value, String fieldName) {
    if (value == null || value.isEmpty) {
      return;
    }
    if (value.contains('/') || value.contains(r'\')) {
      throw ArgumentError.value(
        value,
        fieldName,
        'Image path must be a relative filename without directory separators.',
      );
    }
  }

  static String _todayIsoDate() {
    final now = DateTime.now();
    final year = now.year.toString().padLeft(4, '0');
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

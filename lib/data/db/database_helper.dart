import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  DatabaseHelper({required this.dbPath, DatabaseFactory? databaseFactory})
    : _databaseFactory = databaseFactory ?? sqflite.databaseFactory;

  static const int schemaVersion = 1;
  static const int _maxWalCheckpointAttempts = 3;
  static const Duration _walCheckpointRetryDelay = Duration(milliseconds: 50);
  static int _snapshotCounter = 0;

  static const List<String> defaultTags = <String>[
    'Action',
    'Drama',
    'Comedy',
    'Horror',
    'Thriller',
    'Sci-Fi',
    'Fantasy',
    'Romance',
    'Animation',
    'Documentary',
    'K-Drama',
    'Anime',
    'K-Pop',
  ];

  final String dbPath;
  final DatabaseFactory _databaseFactory;

  DatabaseFactory get databaseFactory => _databaseFactory;

  Database? _db;
  Future<Database>? _openFuture;
  final Map<String, Future<void>> _pendingSnapshots = <String, Future<void>>{};

  Future<Database> get database async {
    final existing = _db;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    final pending = _openFuture ??= _open();
    try {
      final db = await pending;
      if (identical(_openFuture, pending)) {
        _db = db;
      }
      return db;
    } finally {
      if (identical(_openFuture, pending)) {
        _openFuture = null;
      }
    }
  }

  Future<Database> _open() async {
    if (dbPath != inMemoryDatabasePath) {
      await Directory(p.dirname(dbPath)).create(recursive: true);
    }
    return _databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON;');
          if (dbPath != inMemoryDatabasePath) {
            await db.rawQuery('PRAGMA journal_mode = WAL;');
            await db.execute('PRAGMA synchronous = NORMAL;');
          }
        },
        onCreate: (db, version) async {
          await _createSchema(db);
          await _seedDefaultTags(db);
        },
      ),
    );
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE media_entries (
        id TEXT PRIMARY KEY,
        tmdb_id INTEGER NULL,
        media_type TEXT NOT NULL,
        title TEXT NOT NULL,
        original_title TEXT NULL,
        release_year INTEGER NULL,
        runtime_minutes INTEGER NULL,
        synopsis TEXT NULL,
        poster_path TEXT NULL,
        backdrop_path TEXT NULL,
        tmdb_rating REAL NULL,
        user_rating REAL NULL,
        watch_status TEXT NOT NULL DEFAULT 'watched',
        is_favorite INTEGER NOT NULL DEFAULT 0,
        watched_date TEXT NULL,
        notes_delta_json TEXT NULL,
        notes_plain_text TEXT NULL,
        notes_updated_at INTEGER NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        is_default INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE entry_tags (
        entry_id TEXT NOT NULL REFERENCES media_entries(id) ON DELETE CASCADE,
        tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
        PRIMARY KEY (entry_id, tag_id)
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_entries_status ON media_entries (watch_status)',
    );
    await db.execute(
      'CREATE INDEX idx_entries_type ON media_entries (media_type)',
    );
    await db.execute(
      'CREATE INDEX idx_entries_favorite ON media_entries (is_favorite)',
    );
    await db.execute(
      'CREATE INDEX idx_entries_watched_date ON media_entries (watched_date)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX idx_entries_tmdb_unique '
      'ON media_entries (tmdb_id, media_type) '
      'WHERE tmdb_id IS NOT NULL',
    );
  }

  Future<void> _seedDefaultTags(Database db) async {
    final batch = db.batch();
    for (final name in defaultTags) {
      batch.insert('tags', <String, Object?>{'name': name, 'is_default': 1});
    }
    await batch.commit(noResult: true);
  }

  Future<void> close() async {
    final pending = _openFuture;
    _openFuture = null;
    Database? db = _db;
    _db = null;
    if (db == null && pending != null) {
      try {
        db = await pending;
      } catch (_) {
        return;
      }
    }
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  Future<void> reopen() async {
    await close();
    await database;
  }

  static bool supportsVacuumInto(String sqliteVersion) {
    final parts = sqliteVersion.trim().split('.');
    if (parts.length < 2) {
      return false;
    }
    final major = int.tryParse(parts[0]);
    final minor = int.tryParse(parts[1]);
    if (major == null || minor == null) {
      return false;
    }
    return major > 3 || (major == 3 && minor >= 27);
  }

  static bool isWalCheckpointComplete(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) {
      return false;
    }
    final row = rows.first;
    final busy = row['busy'];
    final log = row['log'];
    final checkpointed = row['checkpointed'];
    if (busy is! num || log is! num || checkpointed is! num) {
      return false;
    }
    return busy == 0 && (log < 0 || checkpointed >= log);
  }

  Future<void> createSnapshotTo(String destinationPath) async {
    final lockKey = p.normalize(p.absolute(destinationPath));
    await _withSnapshotLock(lockKey, () async {
      final db = await database;
      final destinationFile = File(destinationPath);
      await destinationFile.parent.create(recursive: true);
      final tempPath =
          '$destinationPath.${DateTime.now().microsecondsSinceEpoch}_${_snapshotCounter++}.tmp';
      final tempFile = File(tempPath);
      try {
        final versionRows = await db.rawQuery('SELECT sqlite_version()');
        final version = versionRows.isNotEmpty
            ? (versionRows.first.values.first?.toString() ?? '')
            : '';
        if (supportsVacuumInto(version)) {
          final escapedPath = tempPath.replaceAll("'", "''");
          await db.execute("VACUUM INTO '$escapedPath'");
        } else {
          if (dbPath == inMemoryDatabasePath) {
            throw UnsupportedError(
              'Legacy snapshot fallback requires a file-backed database.',
            );
          }
          var checkpointComplete = false;
          for (
            var attempt = 0;
            attempt < _maxWalCheckpointAttempts;
            attempt++
          ) {
            final checkpointRows = await db.rawQuery(
              'PRAGMA wal_checkpoint(FULL);',
            );
            if (isWalCheckpointComplete(checkpointRows)) {
              checkpointComplete = true;
              break;
            }
            if (attempt < _maxWalCheckpointAttempts - 1) {
              await Future<void>.delayed(_walCheckpointRetryDelay);
            }
          }
          if (!checkpointComplete) {
            throw StateError(
              'SQLite WAL checkpoint could not complete before snapshot.',
            );
          }
          await File(dbPath).copy(tempPath);
        }
        await tempFile.rename(destinationPath);
      } catch (_) {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
        rethrow;
      }
    });
  }

  Future<T> _withSnapshotLock<T>(
    String destinationKey,
    Future<T> Function() action,
  ) {
    final previous = _pendingSnapshots[destinationKey] ?? Future<void>.value();
    final current = previous.catchError((Object _) {}).then((_) => action());
    final tracked = current.then<void>((_) {}, onError: (Object _) {});
    _pendingSnapshots[destinationKey] = tracked;
    tracked.whenComplete(() {
      if (identical(_pendingSnapshots[destinationKey], tracked)) {
        _pendingSnapshots.remove(destinationKey);
      }
    });
    return current;
  }
}

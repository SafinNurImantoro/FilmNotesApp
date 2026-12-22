import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite/sqflite.dart';

import '../db/database_helper.dart';
import '../db/repositories/media_repository.dart';
import '../storage/poster_storage_service.dart';
import 'backup_models.dart';

typedef MovePathFn =
    Future<void> Function(String sourcePath, String destinationPath);

/// Builds unified `.zip` backups (`manifest.json`, `scenema.db`, active
/// `posters/*`) and performs validated, atomic restores with automatic rollback.
class BackupArchiveService {
  BackupArchiveService({
    required this.databaseHelper,
    required this.mediaRepository,
    required this.posterStorageService,
    Future<Directory> Function()? getTempDir,
    DatabaseFactory? validationDatabaseFactory,
    MovePathFn? movePath,
  }) : _getTempDir = getTempDir ?? getTemporaryDirectory,
       _validationDatabaseFactory =
           validationDatabaseFactory ?? sqflite.databaseFactory,
       _movePath = movePath ?? defaultMovePath;

  static const String _manifestFilename = 'manifest.json';
  static const String _dbFilename = 'scenema.db';
  static const String _postersPrefix = 'posters/';
  static const List<String> _sqliteSidecars = <String>['-wal', '-shm', '-journal'];
  static const Set<String> _requiredTables = <String>{
    'media_entries',
    'tags',
    'entry_tags',
  };
  static final List<int> _sqliteMagicHeader = utf8.encode(
    'SQLite format 3\u0000',
  );
  static final RegExp _drivePrefixPattern = RegExp(r'^[a-zA-Z]:');
  static int _nonceCounter = 0;

  final DatabaseHelper databaseHelper;
  final MediaRepository mediaRepository;
  final PosterStorageService posterStorageService;
  final Future<Directory> Function() _getTempDir;
  final DatabaseFactory _validationDatabaseFactory;
  final MovePathFn _movePath;

  /// Cross-device-safe move for a file or directory. Attempts `rename` first
  /// and falls back to copy + delete when crossing mount points or volumes.
  static Future<void> defaultMovePath(
    String sourcePath,
    String destinationPath,
  ) async {
    final type = await FileSystemEntity.type(sourcePath, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      await _moveDirectory(Directory(sourcePath), Directory(destinationPath));
    } else if (type == FileSystemEntityType.file) {
      await _moveFile(File(sourcePath), File(destinationPath));
    } else {
      throw FileSystemException(
        'Cannot move missing or unsupported filesystem entry.',
        sourcePath,
      );
    }
  }

  Future<File> buildBackupZip({
    required String outputPath,
    required String appVersion,
  }) async {
    final tempRoot = await _getTempDir();
    final nonce = _nextNonce();
    final workDir = Directory(p.join(tempRoot.path, 'backup_build_$nonce'));
    final outputFile = File(outputPath);
    final tempZipPath = '$outputPath.$nonce.tmp';
    final tempZipFile = File(tempZipPath);

    await workDir.create(recursive: true);
    try {
      final snapshotDbPath = p.join(workDir.path, _dbFilename);
      await databaseHelper.createSnapshotTo(snapshotDbPath);

      final snapshotInfo = await _readSnapshotInfo(snapshotDbPath);
      final manifest = BackupManifest(
        schemaVersion: DatabaseHelper.schemaVersion,
        appVersion: appVersion,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
        entryCount: snapshotInfo.entryCount,
      );
      final manifestFile = File(p.join(workDir.path, _manifestFilename));
      await manifestFile.writeAsString(
        jsonEncode(manifest.toJson()),
        flush: true,
      );

      await outputFile.parent.create(recursive: true);
      final encoder = ZipFileEncoder();
      encoder.create(tempZipPath);
      var encoderClosed = false;
      try {
        await encoder.addFile(manifestFile, _manifestFilename);
        await encoder.addFile(File(snapshotDbPath), _dbFilename);
        final sortedPosters = snapshotInfo.referencedFilenames.toList()..sort();
        for (final filename in sortedPosters) {
          final file = posterStorageService.resolveFile(filename);
          if (file != null && await file.exists()) {
            await encoder.addFile(file, '$_postersPrefix$filename');
          }
        }
        await encoder.close();
        encoderClosed = true;
      } finally {
        if (!encoderClosed) {
          try {
            await encoder.close();
          } catch (_) {}
        }
      }

      await _moveFile(tempZipFile, outputFile);

      try {
        final liveReferenced = await mediaRepository
            .getReferencedImageFilenames();
        await posterStorageService.pruneOrphans(<String>{
          ...snapshotInfo.referencedFilenames,
          ...liveReferenced,
        });
      } catch (_) {
        // Orphan cleanup is best-effort and must not fail a finished backup.
      }

      return outputFile;
    } catch (_) {
      await _deleteFileIfExists(tempZipPath);
      rethrow;
    } finally {
      await _deleteDirectoryIfExists(workDir.path);
    }
  }

  Future<StagedBackup> stageAndValidateZip(String zipPath) async {
    final zipFile = File(zipPath);
    if (!await zipFile.exists()) {
      throw RestoreException(
        RestoreFailureReason.ioFailure,
        'Backup archive does not exist: $zipPath',
      );
    }

    final tempRoot = await _getTempDir();
    final stagingDir = Directory(
      p.join(tempRoot.path, 'restore_staging_${_nextNonce()}'),
    );
    await stagingDir.create(recursive: true);

    try {
      final stagedDbPath = p.join(stagingDir.path, _dbFilename);
      final stagedPostersPath = p.join(stagingDir.path, 'posters');
      final BackupManifest manifest;

      final input = InputFileStream(zipPath);
      try {
        final archive = ZipDecoder().decodeStream(
          input,
          verify: true,
          throwOnError: true,
        );

        ArchiveFile? manifestEntry;
        ArchiveFile? dbEntry;
        final posterEntries = <String, ArchiveFile>{};

        for (final entry in archive.files) {
          final normalized = _validateAndNormalizeArchivePath(entry);
          if (entry.isDirectory) {
            continue;
          }
          if (normalized == _manifestFilename) {
            if (manifestEntry != null) {
              throw const RestoreException(
                RestoreFailureReason.invalidArchive,
                'Archive contains duplicate manifest.json entries.',
              );
            }
            manifestEntry = entry;
          } else if (normalized == _dbFilename) {
            if (dbEntry != null) {
              throw const RestoreException(
                RestoreFailureReason.invalidArchive,
                'Archive contains duplicate scenema.db entries.',
              );
            }
            dbEntry = entry;
          } else {
            final basename = normalized.substring(_postersPrefix.length);
            if (posterEntries.containsKey(basename)) {
              throw RestoreException(
                RestoreFailureReason.invalidArchive,
                'Archive contains duplicate poster entry: $basename',
              );
            }
            posterEntries[basename] = entry;
          }
        }

        if (manifestEntry == null) {
          throw const RestoreException(
            RestoreFailureReason.invalidArchive,
            'Archive is missing manifest.json.',
          );
        }
        if (dbEntry == null) {
          throw const RestoreException(
            RestoreFailureReason.invalidArchive,
            'Archive is missing scenema.db.',
          );
        }

        manifest = _parseManifest(manifestEntry);
        if (manifest.schemaVersion > DatabaseHelper.schemaVersion) {
          throw RestoreException(
            RestoreFailureReason.futureSchema,
            'Backup schema version ${manifest.schemaVersion} is newer than '
            'supported version ${DatabaseHelper.schemaVersion}.',
          );
        }

        await _extractEntryToFile(dbEntry, stagedDbPath);
        if (posterEntries.isNotEmpty) {
          await Directory(stagedPostersPath).create(recursive: true);
          for (final item in posterEntries.entries) {
            final destPath = p.join(stagedPostersPath, item.key);
            await _extractEntryToFile(item.value, destPath);
          }
        }
      } finally {
        await input.close();
      }

      await _validateDatabaseFile(stagedDbPath);

      return StagedBackup(
        stagingDir: stagingDir.path,
        manifest: manifest,
        dbFilePath: stagedDbPath,
        postersDirPath: stagedPostersPath,
      );
    } on RestoreException {
      await _deleteDirectoryIfExists(stagingDir.path);
      rethrow;
    } on ArchiveException catch (e) {
      await _deleteDirectoryIfExists(stagingDir.path);
      throw RestoreException(
        RestoreFailureReason.invalidArchive,
        'Corrupted or unreadable zip archive: $e',
      );
    } on FileSystemException catch (e) {
      await _deleteDirectoryIfExists(stagingDir.path);
      throw RestoreException(
        RestoreFailureReason.ioFailure,
        'Failed to read or extract backup archive: $e',
      );
    } catch (e) {
      await _deleteDirectoryIfExists(stagingDir.path);
      throw RestoreException(
        RestoreFailureReason.invalidArchive,
        'Invalid backup archive: $e',
      );
    }
  }

  Future<void> commitStagedRestore(StagedBackup staged) async {
    try {
      final stagedDbFile = File(staged.dbFilePath);
      if (!await stagedDbFile.exists()) {
        throw RestoreException(
          RestoreFailureReason.ioFailure,
          'Staged database file is missing: ${staged.dbFilePath}',
        );
      }

      final tempRoot = await _getTempDir();
      final rollbackDir = Directory(
        p.join(tempRoot.path, 'rollback_backup_${_nextNonce()}'),
      );
      await rollbackDir.create(recursive: true);

      final liveDbPath = databaseHelper.dbPath;
      final livePostersPath = posterStorageService.postersDirPath;
      final rollbackDbPath = p.join(rollbackDir.path, _dbFilename);
      final rollbackPostersPath = p.join(rollbackDir.path, 'posters');

      var enteredSwap = false;
      var liveDbMoved = false;
      var livePostersMoved = false;
      var stagedDbTouched = false;
      var stagedPostersTouched = false;
      final movedSidecars = <String>[];

      try {
        await databaseHelper.close();
        enteredSwap = true;

        if (await File(liveDbPath).exists()) {
          await _movePath(liveDbPath, rollbackDbPath);
          liveDbMoved = true;
        }

        for (final suffix in _sqliteSidecars) {
          final sidecarPath = '$liveDbPath$suffix';
          if (await File(sidecarPath).exists()) {
            await _movePath(sidecarPath, '$rollbackDbPath$suffix');
            movedSidecars.add(suffix);
          }
        }

        if (await Directory(livePostersPath).exists()) {
          await _movePath(livePostersPath, rollbackPostersPath);
          livePostersMoved = true;
        }

        await File(liveDbPath).parent.create(recursive: true);
        stagedDbTouched = true;
        await _movePath(staged.dbFilePath, liveDbPath);

        if (await Directory(staged.postersDirPath).exists()) {
          stagedPostersTouched = true;
          await _movePath(staged.postersDirPath, livePostersPath);
        } else {
          stagedPostersTouched = true;
          await Directory(livePostersPath).create(recursive: true);
        }

        await databaseHelper.reopen();
        final db = await databaseHelper.database;
        await db.rawQuery('SELECT COUNT(*) FROM media_entries');
      } catch (e) {
        var rollbackSucceeded = true;
        if (enteredSwap) {
          try {
            await databaseHelper.close();
          } catch (_) {}

          try {
            if (liveDbMoved || stagedDbTouched) {
              await _deleteFileStrict(liveDbPath);
            }
            for (final suffix in _sqliteSidecars) {
              if (stagedDbTouched || movedSidecars.contains(suffix)) {
                await _deleteFileStrict('$liveDbPath$suffix');
              }
            }
            if (livePostersMoved || stagedPostersTouched) {
              await _deleteDirectoryStrict(livePostersPath);
            }

            if (liveDbMoved) {
              await defaultMovePath(rollbackDbPath, liveDbPath);
            }
            for (final suffix in movedSidecars) {
              await defaultMovePath(
                '$rollbackDbPath$suffix',
                '$liveDbPath$suffix',
              );
            }
            if (livePostersMoved) {
              await defaultMovePath(rollbackPostersPath, livePostersPath);
            }
            await databaseHelper.reopen();
          } catch (_) {
            rollbackSucceeded = false;
          }
        }

        if (rollbackSucceeded) {
          await _deleteDirectoryIfExists(rollbackDir.path);
        }
        throw RestoreException(
          RestoreFailureReason.ioFailure,
          'Failed to restore backup archive: $e',
        );
      }

      await _deleteDirectoryIfExists(rollbackDir.path);
    } finally {
      await cleanupStaging(staged);
    }
  }

  Future<void> cleanupStaging(StagedBackup staged) async {
    await _deleteDirectoryIfExists(staged.stagingDir);
  }

  Future<_SnapshotInfo> _readSnapshotInfo(String snapshotDbPath) async {
    final db = await _validationDatabaseFactory.openDatabase(
      snapshotDbPath,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      final countRows = await db.rawQuery('SELECT COUNT(*) FROM media_entries');
      final entryCount = Sqflite.firstIntValue(countRows) ?? 0;

      final imageRows = await db.rawQuery(
        'SELECT poster_path, backdrop_path FROM media_entries '
        "WHERE (poster_path IS NOT NULL AND poster_path != '') "
        "OR (backdrop_path IS NOT NULL AND backdrop_path != '')",
      );
      final filenames = <String>{};
      for (final row in imageRows) {
        final poster = row['poster_path'] as String?;
        if (poster != null && poster.isNotEmpty) {
          filenames.add(poster);
        }
        final backdrop = row['backdrop_path'] as String?;
        if (backdrop != null && backdrop.isNotEmpty) {
          filenames.add(backdrop);
        }
      }
      return _SnapshotInfo(
        entryCount: entryCount,
        referencedFilenames: filenames,
      );
    } finally {
      await db.close();
    }
  }

  BackupManifest _parseManifest(ArchiveFile entry) {
    final bytes = entry.readBytes();
    if (bytes == null) {
      throw const RestoreException(
        RestoreFailureReason.invalidArchive,
        'Could not read manifest.json from archive.',
      );
    }
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const RestoreException(
          RestoreFailureReason.invalidArchive,
          'manifest.json must be a JSON object.',
        );
      }
      return BackupManifest.fromJson(decoded);
    } on RestoreException {
      rethrow;
    } on FormatException catch (e) {
      throw RestoreException(
        RestoreFailureReason.invalidArchive,
        'Invalid manifest.json format: $e',
      );
    }
  }

  String _validateAndNormalizeArchivePath(ArchiveFile entry) {
    if (entry.symbolicLink != null ||
        entry.isSymbolicLink ||
        entry.isHardLink) {
      throw RestoreException(
        RestoreFailureReason.invalidArchive,
        'Archive links are not permitted: ${entry.name}',
      );
    }

    final rawName = entry.name;
    if (rawName.isEmpty || rawName.contains('\u0000')) {
      throw RestoreException(
        RestoreFailureReason.invalidArchive,
        'Invalid archive entry name: $rawName',
      );
    }

    final normalized = rawName.replaceAll(r'\', '/');
    if (normalized.startsWith('/') || _drivePrefixPattern.hasMatch(normalized)) {
      throw RestoreException(
        RestoreFailureReason.invalidArchive,
        'Absolute paths are not permitted in archive: $rawName',
      );
    }

    if (entry.isDirectory) {
      if (normalized == _postersPrefix) {
        return normalized;
      }
      throw RestoreException(
        RestoreFailureReason.invalidArchive,
        'Unexpected directory entry in archive: $rawName',
      );
    }

    final segments = normalized.split('/');
    for (final segment in segments) {
      if (segment.isEmpty || segment == '.' || segment == '..') {
        throw RestoreException(
          RestoreFailureReason.invalidArchive,
          'Unsafe path segment in archive: $rawName',
        );
      }
    }

    if (normalized == _manifestFilename || normalized == _dbFilename) {
      return normalized;
    }

    if (normalized.startsWith(_postersPrefix)) {
      final remainder = normalized.substring(_postersPrefix.length);
      if (remainder.isNotEmpty &&
          !remainder.contains('/') &&
          !remainder.contains(':') &&
          remainder != '.' &&
          remainder != '..' &&
          p.basename(remainder) == remainder) {
        return normalized;
      }
    }

    throw RestoreException(
      RestoreFailureReason.invalidArchive,
      'Unexpected file path in archive: $rawName',
    );
  }

  Future<void> _extractEntryToFile(ArchiveFile entry, String destPath) async {
    await File(destPath).parent.create(recursive: true);
    final output = OutputFileStream(destPath);
    try {
      entry.writeContent(output);
    } finally {
      await output.close();
    }
  }

  Future<void> _validateDatabaseFile(String dbFilePath) async {
    final file = File(dbFilePath);
    if (!await file.exists()) {
      throw const RestoreException(
        RestoreFailureReason.integrityCheckFailed,
        'Extracted database file is missing.',
      );
    }

    final header = await _readHeaderBytes(file, _sqliteMagicHeader.length);
    if (!_bytesEqual(header, _sqliteMagicHeader)) {
      throw const RestoreException(
        RestoreFailureReason.integrityCheckFailed,
        'Database file header is not a valid SQLite 3 database.',
      );
    }

    Database? validationDb;
    try {
      validationDb = await _validationDatabaseFactory.openDatabase(
        dbFilePath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );

      final integrityRows = await validationDb.rawQuery(
        'PRAGMA integrity_check;',
      );
      if (integrityRows.length != 1) {
        throw const RestoreException(
          RestoreFailureReason.integrityCheckFailed,
          'SQLite integrity check returned multiple rows.',
        );
      }
      final result = integrityRows.first.values.first?.toString().toLowerCase();
      if (result != 'ok') {
        throw RestoreException(
          RestoreFailureReason.integrityCheckFailed,
          'SQLite integrity check failed: $result',
        );
      }

      final tableRows = await validationDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name IN ('media_entries', 'tags', 'entry_tags')",
      );
      final foundTables = tableRows
          .map((row) => row['name'] as String?)
          .whereType<String>()
          .toSet();
      if (!foundTables.containsAll(_requiredTables)) {
        final missing = _requiredTables.difference(foundTables).toList()..sort();
        throw RestoreException(
          RestoreFailureReason.integrityCheckFailed,
          'Database is missing required tables: ${missing.join(', ')}.',
        );
      }
    } on RestoreException {
      rethrow;
    } on DatabaseException catch (e) {
      throw RestoreException(
        RestoreFailureReason.integrityCheckFailed,
        'Failed to verify SQLite database integrity: $e',
      );
    } finally {
      await validationDb?.close();
    }
  }

  static Future<List<int>> _readHeaderBytes(File file, int count) async {
    final raf = await file.open();
    try {
      return await raf.read(count);
    } finally {
      await raf.close();
    }
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  static String _nextNonce() =>
      '${DateTime.now().microsecondsSinceEpoch}_${_nonceCounter++}';

  static Future<void> _moveFile(File source, File destination) async {
    await destination.parent.create(recursive: true);
    try {
      await source.rename(destination.path);
    } on FileSystemException {
      await source.copy(destination.path);
      await source.delete();
    }
  }

  static Future<void> _moveDirectory(
    Directory source,
    Directory destination,
  ) async {
    await destination.parent.create(recursive: true);
    try {
      await source.rename(destination.path);
    } on FileSystemException {
      await _copyDirectory(source, destination);
      await source.delete(recursive: true);
    }
  }

  static Future<void> _copyDirectory(
    Directory source,
    Directory destination,
  ) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(recursive: false, followLinks: false)) {
      final targetPath = p.join(destination.path, p.basename(entity.path));
      if (entity is File) {
        await entity.copy(targetPath);
      } else if (entity is Directory) {
        await _copyDirectory(entity, Directory(targetPath));
      }
    }
  }

  static Future<void> _deleteFileStrict(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  static Future<void> _deleteDirectoryStrict(String path) async {
    final dir = Directory(path);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  static Future<void> _deleteFileIfExists(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static Future<void> _deleteDirectoryIfExists(String path) async {
    try {
      final dir = Directory(path);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}

class _SnapshotInfo {
  const _SnapshotInfo({
    required this.entryCount,
    required this.referencedFilenames,
  });

  final int entryCount;
  final Set<String> referencedFilenames;
}

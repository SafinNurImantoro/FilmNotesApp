/// Metadata stored in `manifest.json` inside a Scenema backup `.zip` archive.
class BackupManifest {
  const BackupManifest({
    required this.schemaVersion,
    required this.appVersion,
    required this.createdAtMs,
    required this.entryCount,
  });

  final int schemaVersion;
  final String appVersion;
  final int createdAtMs;
  final int entryCount;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'schema_version': schemaVersion,
      'app_version': appVersion,
      'created_at_ms': createdAtMs,
      'entry_count': entryCount,
    };
  }

  /// Parses and strictly validates a decoded `manifest.json` object.
  ///
  /// Throws a [FormatException] when required keys are missing, have invalid
  /// types, or violate bounds (`schema_version <= 0`, blank `app_version`,
  /// negative `created_at_ms`, or negative `entry_count`).
  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    final schemaVersion = _requireInt(json, 'schema_version');
    if (schemaVersion <= 0) {
      throw FormatException(
        'Invalid schema_version: $schemaVersion (must be > 0).',
      );
    }

    final appVersion = json['app_version'];
    if (appVersion is! String || appVersion.trim().isEmpty) {
      throw const FormatException(
        'Invalid app_version: must be a non-empty string.',
      );
    }

    final createdAtMs = _requireInt(json, 'created_at_ms');
    if (createdAtMs < 0) {
      throw FormatException(
        'Invalid created_at_ms: $createdAtMs (must be >= 0).',
      );
    }

    final entryCount = _requireInt(json, 'entry_count');
    if (entryCount < 0) {
      throw FormatException(
        'Invalid entry_count: $entryCount (must be >= 0).',
      );
    }

    return BackupManifest(
      schemaVersion: schemaVersion,
      appVersion: appVersion,
      createdAtMs: createdAtMs,
      entryCount: entryCount,
    );
  }

  static int _requireInt(Map<String, dynamic> json, String key) {
    if (!json.containsKey(key)) {
      throw FormatException('Missing required manifest key: $key.');
    }
    final value = json[key];
    if (value is! int) {
      throw FormatException(
        'Invalid manifest key "$key": expected int, got ${value.runtimeType}.',
      );
    }
    return value;
  }
}

/// Summary metadata for an available backup (local or Google Drive).
class BackupInfo {
  const BackupInfo({
    this.fileId,
    required this.createdAtMs,
    required this.entryCount,
    this.hasPrevBackup = false,
  });

  final String? fileId;
  final int createdAtMs;
  final int entryCount;
  final bool hasPrevBackup;
}

/// Extracted and validated backup archive waiting for user confirmation/commit.
class StagedBackup {
  const StagedBackup({
    required this.stagingDir,
    required this.manifest,
    required this.dbFilePath,
    required this.postersDirPath,
  });

  final String stagingDir;
  final BackupManifest manifest;
  final String dbFilePath;
  final String postersDirPath;
}

enum RestoreFailureReason {
  invalidArchive,
  futureSchema,
  integrityCheckFailed,
  ioFailure,
}

class RestoreException implements Exception {
  const RestoreException(this.reason, this.message);

  final RestoreFailureReason reason;
  final String message;

  @override
  String toString() => 'RestoreException(${reason.name}): $message';
}

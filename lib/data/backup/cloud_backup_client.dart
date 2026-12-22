import 'dart:io';

import 'backup_models.dart';

/// Thrown when Google Drive credentials are missing, revoked, or expired.
class AuthExpiredException implements Exception {
  const AuthExpiredException([
    this.message = 'Google Drive session expired.',
  ]);

  final String message;

  @override
  String toString() => 'AuthExpiredException: $message';
}

/// Abstract cloud backup transport used by [BackupCoordinator].
abstract class CloudBackupClient {
  Future<String?> signInInteractive();

  Future<String?> signInSilently();

  Future<void> signOut();

  Future<BackupInfo?> getLatestBackupInfo();

  Future<void> uploadBackupWithRotation(
    File zipFile, {
    required int entryCount,
    required int createdAtMs,
  });

  Future<File> downloadBackup(String fileId, String destinationPath);
}

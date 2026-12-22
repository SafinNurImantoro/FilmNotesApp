import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'backup_archive_service.dart';
import 'backup_models.dart';

/// Handles offline `.zip` export (share sheet) and import (file picker + stage).
class LocalBackupController {
  LocalBackupController({
    required this.archiveService,
    Future<Directory> Function()? getTempDir,
    Future<ShareResult> Function(ShareParams params)? shareFile,
    Future<PlatformFile?> Function()? pickZipFile,
  }) : _getTempDir = getTempDir ?? getTemporaryDirectory,
       _shareFile = shareFile ?? ((params) => SharePlus.instance.share(params)),
       _pickZipFile =
           pickZipFile ??
           (() => FilePicker.pickFile(
             type: FileType.custom,
             allowedExtensions: const <String>['zip'],
           ));

  static int _importCopyCounter = 0;

  final BackupArchiveService archiveService;
  final Future<Directory> Function() _getTempDir;
  final Future<ShareResult> Function(ShareParams params) _shareFile;
  final Future<PlatformFile?> Function() _pickZipFile;

  /// Clears stale exports, builds a timestamped backup `.zip`, and opens the
  /// platform share sheet.
  Future<void> exportAndShare(String appVersion) async {
    final tempRoot = await _getTempDir();
    final exportsDir = Directory(p.join(tempRoot.path, 'local_exports'));
    await exportsDir.create(recursive: true);
    await _cleanStaleExports(exportsDir);

    final filename = 'scenema_backup_${_formatTimestamp(DateTime.now())}.zip';
    final outputPath = p.join(exportsDir.path, filename);
    final zipFile = await archiveService.buildBackupZip(
      outputPath: outputPath,
      appVersion: appVersion,
    );

    await _shareFile(
      ShareParams(
        files: <XFile>[XFile(zipFile.path)],
        subject: filename,
      ),
    );
  }

  /// Opens the file picker for a `.zip` backup and validates it into staging.
  /// Returns `null` if the user cancels the picker.
  Future<StagedBackup?> pickAndStageZip() async {
    final picked = await _pickZipFile();
    if (picked == null) {
      return null;
    }

    final directPath = picked.path;
    if (directPath != null && directPath.isNotEmpty) {
      return archiveService.stageAndValidateZip(directPath);
    }

    // On Android SAF content:// URIs, PlatformFile.path is null.
    final tempRoot = await _getTempDir();
    await tempRoot.create(recursive: true);
    final tempCopy = File(
      p.join(
        tempRoot.path,
        'import_copy_${DateTime.now().microsecondsSinceEpoch}_${_importCopyCounter++}.zip',
      ),
    );
    try {
      final sink = tempCopy.openWrite();
      try {
        await sink.addStream(picked.readAsByteStream());
        await sink.flush();
      } finally {
        await sink.close();
      }
      return await archiveService.stageAndValidateZip(tempCopy.path);
    } finally {
      try {
        if (await tempCopy.exists()) {
          await tempCopy.delete();
        }
      } catch (_) {}
    }
  }

  static Future<void> _cleanStaleExports(Directory exportsDir) async {
    await for (final entity in exportsDir.list(recursive: false)) {
      try {
        await entity.delete(recursive: true);
      } catch (_) {}
    }
  }

  static String _formatTimestamp(DateTime value) {
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    final second = value.second.toString().padLeft(2, '0');
    return '$year$month${day}_$hour$minute$second';
  }
}

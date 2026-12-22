import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/backup/backup_models.dart';
import '../../../l10n/app_localizations.dart';

enum DriveConflictChoice { restoreFromDrive, keepLocalToDrive }

/// Formats a backup epoch timestamp for display in dialogs and settings.
String formatBackupDate(BuildContext context, int createdAtMs) {
  final date = DateTime.fromMillisecondsSinceEpoch(createdAtMs).toLocal();
  final locale = Localizations.maybeLocaleOf(context)?.languageCode ?? 'en';
  try {
    return DateFormat.yMMMd(locale).add_Hm().format(date);
  } catch (_) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$year-$month-$day $hour:$minute';
  }
}

/// Explicit anti-overwrite conflict dialog shown when both the device and
/// Google Drive already contain Scenema data during account connection.
class DriveConflictDialog extends StatelessWidget {
  const DriveConflictDialog({
    super.key,
    required this.localCount,
    required this.remoteInfo,
  });

  final int localCount;
  final BackupInfo remoteInfo;

  static Future<DriveConflictChoice?> show(
    BuildContext context, {
    required int localCount,
    required BackupInfo remoteInfo,
  }) {
    return showDialog<DriveConflictChoice>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DriveConflictDialog(
        localCount: localCount,
        remoteInfo: remoteInfo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final formattedDate = formatBackupDate(context, remoteInfo.createdAtMs);

    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      title: Text(
        l10n.backupConflictTitle,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.backupConflictBody,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.elevatedSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Icon(
                        Icons.phone_android_rounded,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.backupConflictLocalCount(localCount),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      const Icon(
                        Icons.cloud_done_outlined,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.backupConflictRemoteCount(
                            remoteInfo.entryCount,
                            formattedDate,
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (remoteInfo.hasPrevBackup) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(
                    Icons.history_rounded,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.settingsDrivePrevAvailable,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(
                DriveConflictChoice.keepLocalToDrive,
              ),
              child: Text(
                l10n.backupConflictKeepLocal,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(
                DriveConflictChoice.restoreFromDrive,
              ),
              child: Text(
                l10n.backupConflictRestoreDrive,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(l10n.actionCancel),
            ),
          ],
        ),
      ),
    );
  }
}

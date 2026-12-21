import 'package:material_ui/material_ui.dart';

import '../../data/db/models/media_entry.dart';
import '../../data/db/repositories/media_repository.dart';
import '../../data/storage/poster_storage_service.dart';
import '../../l10n/app_localizations.dart';

Future<bool> confirmAndDeleteEntry({
  required BuildContext context,
  required MediaEntry entry,
  required MediaRepository mediaRepository,
  required PosterStorageService posterStorage,
  required void Function(String message) onError,
  VoidCallback? onDeleted,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final errorColor = Theme.of(dialogContext).colorScheme.error;
      final onErrorColor = Theme.of(dialogContext).colorScheme.onError;
      return AlertDialog(
        title: Text(l10n.detailDeleteTitle),
        content: Text(l10n.detailDeleteBody(entry.title)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.actionCancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: errorColor,
              foregroundColor: onErrorColor,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.actionDelete),
          ),
        ],
      );
    },
  );
  if (confirmed != true || !context.mounted) {
    return false;
  }

  try {
    await mediaRepository.deleteEntry(entry.id);
  } catch (error) {
    if (context.mounted) {
      onError('$error');
    }
    return false;
  }

  onDeleted?.call();

  for (final filename in <String?>[entry.posterPath, entry.backdropPath]) {
    if (filename == null || filename.isEmpty) {
      continue;
    }
    try {
      await posterStorage.deleteFile(filename);
    } catch (error) {
      debugPrint('Failed to delete local image "$filename": $error');
    }
  }

  return true;
}

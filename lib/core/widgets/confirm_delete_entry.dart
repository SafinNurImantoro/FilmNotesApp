import 'package:material_ui/material_ui.dart';

import '../../data/db/models/media_entry.dart';
import '../../data/db/repositories/media_repository.dart';
import '../../data/storage/poster_storage_service.dart';
import '../../l10n/app_localizations.dart';

Future<void> _deleteImageFiles(
  PosterStorageService posterStorage,
  MediaEntry entry,
) {
  final filenames = <String?>[entry.posterPath, entry.backdropPath]
      .whereType<String>()
      .where((name) => name.isNotEmpty);
  return Future.wait(
    filenames.map((filename) async {
      try {
        await posterStorage.deleteFile(filename);
      } catch (error) {
        debugPrint('Failed to delete local image "$filename": $error');
      }
    }),
  );
}

Future<bool> confirmAndDeleteEntry({
  required BuildContext context,
  required MediaEntry entry,
  required MediaRepository mediaRepository,
  required PosterStorageService posterStorage,
  required void Function(String message) onError,
  VoidCallback? onDeleted,
  VoidCallback? onUndoRestored,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.maybeOf(context);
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

  MediaEntry snapshot = entry;
  if (onUndoRestored != null) {
    try {
      snapshot = await mediaRepository.getById(entry.id) ?? entry;
    } catch (_) {
      snapshot = entry;
    }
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

  if (onUndoRestored == null || messenger == null) {
    await _deleteImageFiles(posterStorage, snapshot);
    return true;
  }

  final tagIds = snapshot.tags.map((tag) => tag.id).toList();
  // Keep local poster files until the Undo window closes without restoring.
  messenger.hideCurrentSnackBar();
  final controller = messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 4),
      content: Text(l10n.entryDeletedSnack(snapshot.title)),
      action: SnackBarAction(
        label: l10n.actionUndo,
        onPressed: () async {
          try {
            await mediaRepository.upsertEntry(snapshot, tagIds: tagIds);
            onUndoRestored();
          } catch (error) {
            onError('$error');
          }
        },
      ),
    ),
  );
  controller.closed.then((reason) {
    if (reason != SnackBarClosedReason.action) {
      _deleteImageFiles(posterStorage, snapshot);
    }
  });

  return true;
}

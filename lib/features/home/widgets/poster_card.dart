import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_image_cache.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/db/models/media_entry.dart';
import '../../../l10n/app_localizations.dart';

enum _PosterMenuAction { edit, toggleFavorite, delete }

class PosterCard extends ConsumerWidget {
  const PosterCard({
    super.key,
    required this.entry,
    required this.onTap,
    required this.onEdit,
    required this.onToggleFavorite,
    required this.onDelete,
  });

  final MediaEntry entry;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onToggleFavorite;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final posterStorage = ref.watch(posterStorageServiceProvider);
    final posterFile = posterStorage.resolveExistingFileSync(entry.posterPath);

    return RepaintBoundary(
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      if (posterFile != null)
                        _PosterImage(file: posterFile)
                      else
                        const _PosterPlaceholder(),
                    if (entry.isFavorite)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.94),
                            shape: BoxShape.circle,
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.favorite_rounded,
                            size: 13,
                            color: colors.onPrimary,
                          ),
                        ),
                      ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: _CardPopupMenu(
                        entryId: entry.id,
                        isFavorite: entry.isFavorite,
                        l10n: l10n,
                        onEdit: onEdit,
                        onToggleFavorite: onToggleFavorite,
                        onDelete: onDelete,
                      ),
                    ),
                    Positioned(
                      left: 6,
                      right: 6,
                      bottom: 6,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: _StatusBadge(
                          key: ValueKey<String>(
                            'poster_status_badge_${entry.id}',
                          ),
                          status: entry.watchStatus,
                          l10n: l10n,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        entry.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: colors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (entry.releaseYear != null || entry.userRating != null)
                        Row(
                          mainAxisAlignment: entry.releaseYear != null
                              ? MainAxisAlignment.spaceBetween
                              : MainAxisAlignment.end,
                          children: <Widget>[
                            if (entry.releaseYear != null)
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${entry.releaseYear}',
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            if (entry.releaseYear != null &&
                                entry.userRating != null)
                              const SizedBox(width: 4),
                            if (entry.userRating != null)
                              Flexible(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Icon(
                                          Icons.star_rounded,
                                          size: 13,
                                          color: colors.ratingStar,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          entry.userRating!.toStringAsFixed(1),
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: colors.ratingStar,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _PosterImage extends StatelessWidget {
  const _PosterImage({required this.file});

  final File file;

  @override
  Widget build(BuildContext context) {
    return Image.file(
      file,
      fit: BoxFit.cover,
      cacheWidth: AppImageCache.posterCardWidth,
      gaplessPlayback: true,
      filterQuality: FilterQuality.low,
      errorBuilder: (context, error, stackTrace) => const _PosterPlaceholder(),
    );
  }
}

class _PosterPlaceholder extends StatelessWidget {
  const _PosterPlaceholder();

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return ColoredBox(
      color: colors.elevatedSurface,
      child: Center(
        child: Icon(
          Icons.movie_outlined,
          size: 30,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    super.key,
    required this.status,
    required this.l10n,
  });

  final WatchStatus status;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final (label, color) = switch (status) {
      WatchStatus.watched => (l10n.statusWatched, colors.statusWatched),
      WatchStatus.watching => (l10n.statusWatching, colors.statusWatching),
      WatchStatus.wantToWatch => (
          l10n.statusWantToWatch,
          colors.statusWantToWatch,
        ),
      WatchStatus.upcoming => (l10n.statusUpcoming, colors.statusUpcoming),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: colors.background.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.85)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                height: 1.15,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardPopupMenu extends StatelessWidget {
  const _CardPopupMenu({
    required this.entryId,
    required this.isFavorite,
    required this.l10n,
    required this.onEdit,
    required this.onToggleFavorite,
    required this.onDelete,
  });

  final String entryId;
  final bool isFavorite;
  final AppLocalizations l10n;
  final VoidCallback onEdit;
  final VoidCallback onToggleFavorite;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final errorColor = Theme.of(context).colorScheme.error;
    return PopupMenuButton<_PosterMenuAction>(
      key: ValueKey<String>('poster_menu_$entryId'),
      tooltip: MaterialLocalizations.of(context).showMenuTooltip,
      padding: EdgeInsets.zero,
      color: colors.elevatedSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border),
      ),
      onSelected: (action) {
        switch (action) {
          case _PosterMenuAction.edit:
            onEdit();
          case _PosterMenuAction.toggleFavorite:
            onToggleFavorite();
          case _PosterMenuAction.delete:
            onDelete();
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<_PosterMenuAction>>[
        PopupMenuItem<_PosterMenuAction>(
          value: _PosterMenuAction.edit,
          child: Row(
            children: <Widget>[
              const Icon(Icons.edit_outlined, size: 18),
              const SizedBox(width: 10),
              Text(l10n.actionEdit),
            ],
          ),
        ),
        PopupMenuItem<_PosterMenuAction>(
          value: _PosterMenuAction.toggleFavorite,
          child: Row(
            children: <Widget>[
              Icon(
                isFavorite
                    ? Icons.favorite_border_rounded
                    : Icons.favorite_rounded,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(isFavorite ? l10n.actionUnfavorite : l10n.actionFavorite),
            ],
          ),
        ),
        PopupMenuItem<_PosterMenuAction>(
          value: _PosterMenuAction.delete,
          child: Row(
            children: <Widget>[
              Icon(Icons.delete_outline_rounded, size: 18, color: errorColor),
              const SizedBox(width: 10),
              Text(
                l10n.actionDelete,
                style: TextStyle(color: errorColor),
              ),
            ],
          ),
        ),
      ],
      child: SizedBox(
        width: 44,
        height: 44,
        child: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 4, right: 4),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: colors.background.withValues(alpha: 0.78),
                shape: BoxShape.circle,
                border: Border.all(
                  color: colors.border.withValues(alpha: 0.85),
                ),
              ),
              child: Icon(
                Icons.more_horiz_rounded,
                size: 16,
                color: colors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

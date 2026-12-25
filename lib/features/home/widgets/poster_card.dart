import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_image_cache.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/db/models/media_entry.dart';
import '../../../l10n/app_localizations.dart';

class PosterCard extends ConsumerWidget {
  const PosterCard({
    super.key,
    required this.entry,
    required this.onTap,
    required this.onEdit,
    required this.onToggleFavorite,
    required this.onDelete,
    this.onLongPressOpened,
  });

  final MediaEntry entry;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onToggleFavorite;
  final VoidCallback onDelete;
  final VoidCallback? onLongPressOpened;

  Future<void> _showActionSheet(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    onLongPressOpened?.call();
    final sheetColors = context.scenemaColors;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: sheetColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: sheetColors.border),
      ),
      builder: (sheetContext) {
        final colors = sheetContext.scenemaColors;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                  child: Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.edit_outlined, color: colors.textPrimary),
                  title: Text(
                    l10n.actionEdit,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onEdit();
                  },
                ),
                ListTile(
                  leading: Icon(
                    entry.isFavorite
                        ? Icons.favorite_border_rounded
                        : Icons.favorite_rounded,
                    color: entry.isFavorite
                        ? colors.textPrimary
                        : colors.danger,
                  ),
                  title: Text(
                    entry.isFavorite
                        ? l10n.actionUnfavorite
                        : l10n.actionFavorite,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onToggleFavorite();
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: colors.danger,
                  ),
                  title: Text(
                    l10n.actionDelete,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.danger,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onDelete();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final posterStorage = ref.watch(posterStorageServiceProvider);
    final posterFile = posterStorage.resolveExistingFileSync(entry.posterPath);
    final typeLabel = entry.mediaType == MediaType.movie
        ? l10n.filterMovie
        : l10n.filterSeries;
    final metaText = entry.releaseYear != null
        ? '${entry.releaseYear} · $typeLabel'
        : typeLabel;

    return RepaintBoundary(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          onLongPress: () => _showActionSheet(context, l10n),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AspectRatio(
                aspectRatio: 2 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      if (posterFile != null)
                        _PosterImage(file: posterFile)
                      else
                        const _PosterPlaceholder(),
                      Positioned(
                        top: 6,
                        left: 6,
                        right: 6,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            StatusIconBadge(
                              key: ValueKey<String>(
                                'poster_status_badge_${entry.id}',
                              ),
                              status: entry.watchStatus,
                              l10n: l10n,
                            ),
                            if (entry.userRating != null) ...<Widget>[
                              const SizedBox(width: 4),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.topRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.topRight,
                                    child: _RatingPill(
                                      key: ValueKey<String>(
                                        'poster_rating_badge_${entry.id}',
                                      ),
                                      rating: entry.userRating!,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 7, 2, 2),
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
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              metaText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                          if (entry.isFavorite) ...<Widget>[
                            const SizedBox(width: 4),
                            Semantics(
                              label: l10n.filterFavorites,
                              child: Icon(
                                Icons.favorite_rounded,
                                key: ValueKey<String>(
                                  'poster_favorite_icon_${entry.id}',
                                ),
                                size: 13,
                                color: colors.danger,
                              ),
                            ),
                          ],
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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.elevatedSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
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

class StatusIconBadge extends StatelessWidget {
  const StatusIconBadge({
    super.key,
    required this.status,
    required this.l10n,
  });

  final WatchStatus status;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final (label, icon, bg, fg) = switch (status) {
      WatchStatus.watched => (
          l10n.statusWatched,
          Icons.check_rounded,
          colors.statusWatchedBg,
          colors.statusWatchedFg,
        ),
      WatchStatus.watching => (
          l10n.statusWatching,
          Icons.play_arrow_rounded,
          colors.statusWatchingBg,
          colors.statusWatchingFg,
        ),
      WatchStatus.wantToWatch => (
          l10n.statusWantToWatch,
          Icons.bookmark_rounded,
          colors.statusWantToWatchBg,
          colors.statusWantToWatchFg,
        ),
      WatchStatus.upcoming => (
          l10n.statusUpcoming,
          Icons.event_rounded,
          colors.statusUpcomingBg,
          colors.statusUpcomingFg,
        ),
    };

    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: bg.withValues(alpha: 0.94),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 14, color: fg),
        ),
      ),
    );
  }
}

class _RatingPill extends StatelessWidget {
  const _RatingPill({super.key, required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
      decoration: BoxDecoration(
        color: colors.ratingPillBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.star_rounded,
            size: 11,
            color: colors.ratingPillFg,
          ),
          const SizedBox(width: 2),
          Text(
            rating.toStringAsFixed(1),
            maxLines: 1,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              height: 1.1,
              color: colors.ratingPillFg,
            ),
          ),
        ],
      ),
    );
  }
}

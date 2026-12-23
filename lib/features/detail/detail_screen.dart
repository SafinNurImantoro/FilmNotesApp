import 'dart:io';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_image_cache.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/confirm_delete_entry.dart';
import '../../data/db/models/media_entry.dart';
import '../../l10n/app_localizations.dart';
import '../entry_form/entry_form_screen.dart';
import 'widgets/my_notes_card.dart';
import 'widgets/rating_picker_sheet.dart';

enum _DetailMenuAction { edit, delete }

final mediaEntryDetailProvider =
    FutureProvider.autoDispose.family<MediaEntry?, String>((ref, entryId) {
      ref.watch(dataVersionProvider);
      return ref.watch(mediaRepositoryProvider).getById(entryId);
    });

class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key, required this.entryId, this.onEditEntry});

  final String entryId;
  final void Function(MediaEntry entry)? onEditEntry;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  bool _synopsisExpanded = false;
  bool _isDeleted = false;
  MediaEntry? _lastEntry;

  void _showNotice(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleFavorite(MediaEntry entry) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final mediaRepo = container.read(mediaRepositoryProvider);
    try {
      await mediaRepo.toggleFavorite(entry.id, !entry.isFavorite);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showNotice('$error');
      return;
    }
    recordLocalDataMutation(container);
  }

  Future<void> _pickRating(MediaEntry entry) async {
    final result = await RatingPickerSheet.show(
      context,
      initialRating: entry.userRating,
    );
    if (result == null || !mounted) {
      return;
    }
    final container = ProviderScope.containerOf(context, listen: false);
    final mediaRepo = container.read(mediaRepositoryProvider);
    try {
      await mediaRepo.updateRating(entry.id, result.value);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showNotice('$error');
      return;
    }
    recordLocalDataMutation(container);
  }

  Future<void> _showStatusSheet(MediaEntry entry) async {
    final l10n = AppLocalizations.of(context)!;
    final selected = await showModalBottomSheet<WatchStatus>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (sheetContext) {
        final options = <(WatchStatus, String)>[
          (WatchStatus.watched, l10n.statusWatched),
          (WatchStatus.watching, l10n.statusWatching),
          (WatchStatus.wantToWatch, l10n.statusWantToWatch),
        ];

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
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                for (final (status, label) in options)
                  ListTile(
                    title: Text(
                      label,
                      style: TextStyle(
                        fontWeight: entry.watchStatus == status
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: entry.watchStatus == status
                            ? AppColors.primary
                            : AppColors.textPrimary,
                      ),
                    ),
                    trailing: entry.watchStatus == status
                        ? const Icon(
                            Icons.check_rounded,
                            color: AppColors.primary,
                            size: 20,
                          )
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(status),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (selected == null || selected == entry.watchStatus || !mounted) {
      return;
    }
    final container = ProviderScope.containerOf(context, listen: false);
    final mediaRepo = container.read(mediaRepositoryProvider);
    try {
      await mediaRepo.updateStatus(entry.id, selected);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showNotice('$error');
      return;
    }
    recordLocalDataMutation(container);
  }

  void _handleEdit(MediaEntry entry) {
    if (widget.onEditEntry != null) {
      widget.onEditEntry!(entry);
      return;
    }
    Navigator.of(context).push<MediaEntry>(
      MaterialPageRoute<MediaEntry>(
        builder: (_) => EntryFormScreen(existingEntry: entry),
      ),
    );
  }

  Future<void> _confirmAndDelete(MediaEntry entry) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final mediaRepo = container.read(mediaRepositoryProvider);
    final posterStorage = container.read(posterStorageServiceProvider);
    final deleted = await confirmAndDeleteEntry(
      context: context,
      entry: entry,
      mediaRepository: mediaRepo,
      posterStorage: posterStorage,
      onError: _showNotice,
      onDeleted: () {
        _isDeleted = true;
        _lastEntry = entry;
      },
    );
    if (!deleted) {
      return;
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
    recordLocalDataMutation(container);
  }

  static String _buildMetadataLine(AppLocalizations l10n, MediaEntry entry) {
    final parts = <String>[
      if (entry.releaseYear != null) '${entry.releaseYear}',
      entry.mediaType == MediaType.movie ? l10n.filterMovie : l10n.filterSeries,
      if (entry.runtimeMinutes != null && entry.runtimeMinutes! > 0)
        l10n.detailMinutes(entry.runtimeMinutes!),
    ];
    return parts.join(' • ');
  }

  static String _statusLabel(AppLocalizations l10n, WatchStatus status) {
    return switch (status) {
      WatchStatus.watched => l10n.statusWatched,
      WatchStatus.watching => l10n.statusWatching,
      WatchStatus.wantToWatch => l10n.statusWantToWatch,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entryAsync = ref.watch(mediaEntryDetailProvider(widget.entryId));
    final posterStorage = ref.watch(posterStorageServiceProvider);

    if (entryAsync.isLoading && !entryAsync.hasValue) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (entryAsync.hasError && !entryAsync.hasValue) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '${entryAsync.error}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ),
      );
    }

    if (entryAsync.value != null) {
      _lastEntry = entryAsync.value;
    }
    final entry = _isDeleted
        ? (_lastEntry ?? entryAsync.value)
        : entryAsync.value;
    if (entry == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(),
        body: Center(
          child: Text(
            l10n.homeEmptyTitle,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    final posterFile = posterStorage.resolveExistingFileSync(entry.posterPath);
    final rawBackdropFile = posterStorage.resolveExistingFileSync(
      entry.backdropPath,
    );
    final heroBackgroundFile = rawBackdropFile ?? posterFile;
    final errorColor = Theme.of(context).colorScheme.error;

    // Capture container before callbacks so flush-on-dispose never uses a
    // deactivated BuildContext.
    final container = ProviderScope.containerOf(context, listen: false);
    final mediaRepo = container.read(mediaRepositoryProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            RepaintBoundary(
              child: _HeroHeader(
                entry: entry,
                backgroundFile: heroBackgroundFile,
                posterFile: posterFile,
                errorColor: errorColor,
                l10n: l10n,
                onBack: () => Navigator.of(context).maybePop(),
                onToggleFavorite: () => _toggleFavorite(entry),
                onEdit: () => _handleEdit(entry),
                onDelete: () => _confirmAndDelete(entry),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    _buildMetadataLine(l10n, entry),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      _ActionPill(
                        key: const Key('detail_rating_pill'),
                        onTap: () => _pickRating(entry),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.star_rounded,
                              size: 17,
                              color: AppColors.ratingStar,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                entry.userRating != null
                                    ? '${entry.userRating!.toStringAsFixed(1)} / 10'
                                    : l10n.detailNotRated,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: entry.userRating != null
                                      ? AppColors.ratingStar
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (entry.tmdbRating != null)
                        Container(
                          key: const Key('detail_tmdb_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            'TMDB ${entry.tmdbRating!.toStringAsFixed(1)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      _ActionPill(
                        key: const Key('detail_status_pill'),
                        backgroundColor: AppColors.primary.withValues(
                          alpha: 0.16,
                        ),
                        borderColor: AppColors.primary.withValues(alpha: 0.55),
                        onTap: () => _showStatusSheet(entry),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                _statusLabel(l10n, entry.watchStatus),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: AppColors.textPrimary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (entry.synopsis != null &&
                      entry.synopsis!.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 18),
                    _ExpandableSynopsis(
                      text: entry.synopsis!.trim(),
                      expanded: _synopsisExpanded,
                      readMoreLabel: l10n.detailReadMore,
                      showLessLabel: l10n.detailShowLess,
                      onToggle: () {
                        setState(() {
                          _synopsisExpanded = !_synopsisExpanded;
                        });
                      },
                    ),
                  ],
                  if (entry.tags.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final tag in entry.tags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.elevatedSurface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(
                              tag.name,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  MyNotesCard(
                    key: ValueKey<String>('my_notes_${entry.id}'),
                    initialDeltaJson: entry.notesDeltaJson,
                    initialPlainText: entry.notesPlainText,
                    lastEditedMs: entry.notesUpdatedAt,
                    onSave: (deltaJson, plainText) async {
                      if (_isDeleted) {
                        return;
                      }
                      await mediaRepo.updateNotes(
                        entry.id,
                        deltaJson: deltaJson,
                        plainText: plainText,
                        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                      );
                      if (_isDeleted) {
                        return;
                      }
                      recordLocalDataMutation(container);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({
    required this.entry,
    required this.backgroundFile,
    required this.posterFile,
    required this.errorColor,
    required this.l10n,
    required this.onBack,
    required this.onToggleFavorite,
    required this.onEdit,
    required this.onDelete,
  });

  final MediaEntry entry;
  final File? backgroundFile;
  final File? posterFile;
  final Color errorColor;
  final AppLocalizations l10n;
  final VoidCallback onBack;
  final VoidCallback onToggleFavorite;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    final showOriginalTitle =
        entry.originalTitle != null &&
        entry.originalTitle!.trim().isNotEmpty &&
        entry.originalTitle!.trim() != entry.title.trim();

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: topPadding + 236),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: backgroundFile != null
                ? ClipRect(
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                      child: Image.file(
                        backgroundFile!,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        cacheWidth: AppImageCache.detailBackdropBlurWidth,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.low,
                        errorBuilder: (context, error, stackTrace) =>
                            const _HeroGradientFallback(),
                      ),
                    ),
                  )
                : const _HeroGradientFallback(),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    AppColors.background.withValues(alpha: 0.45),
                    AppColors.background.withValues(alpha: 0.72),
                    AppColors.background,
                  ],
                  stops: const <double>[0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(0, topPadding + 8, 0, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  key: const Key('detail_hero_actions'),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: <Widget>[
                      _CircleIconButton(
                        key: const Key('detail_back_button'),
                        icon: Icons.arrow_back_rounded,
                        tooltip:
                            MaterialLocalizations.of(context).backButtonTooltip,
                        onPressed: onBack,
                      ),
                      const Spacer(),
                      _CircleIconButton(
                        key: const Key('detail_favorite_button'),
                        icon: entry.isFavorite
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        iconColor: entry.isFavorite
                            ? AppColors.primary
                            : AppColors.textPrimary,
                        tooltip: entry.isFavorite
                            ? l10n.actionUnfavorite
                            : l10n.actionFavorite,
                        onPressed: onToggleFavorite,
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<_DetailMenuAction>(
                        key: const Key('detail_more_menu'),
                        tooltip:
                            MaterialLocalizations.of(context).showMenuTooltip,
                        color: AppColors.elevatedSurface,
                        surfaceTintColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: AppColors.border),
                        ),
                        onSelected: (action) {
                          switch (action) {
                            case _DetailMenuAction.edit:
                              onEdit();
                            case _DetailMenuAction.delete:
                              onDelete();
                          }
                        },
                        itemBuilder: (context) =>
                            <PopupMenuEntry<_DetailMenuAction>>[
                              PopupMenuItem<_DetailMenuAction>(
                                value: _DetailMenuAction.edit,
                                child: Row(
                                  children: <Widget>[
                                    const Icon(Icons.edit_outlined, size: 18),
                                    const SizedBox(width: 10),
                                    Text(l10n.actionEdit),
                                  ],
                                ),
                              ),
                              PopupMenuItem<_DetailMenuAction>(
                                value: _DetailMenuAction.delete,
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: errorColor,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      l10n.actionDelete,
                                      style: TextStyle(color: errorColor),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.background.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.border.withValues(alpha: 0.85),
                            ),
                          ),
                          child: const Icon(
                            Icons.more_vert_rounded,
                            size: 20,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Container(
                        width: 108,
                        height: 162,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: AppColors.background.withValues(
                                alpha: 0.65,
                              ),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: posterFile != null
                            ? Image.file(
                                posterFile!,
                                fit: BoxFit.cover,
                                cacheWidth: AppImageCache.posterCardWidth,
                                gaplessPlayback: true,
                                filterQuality: FilterQuality.low,
                                errorBuilder: (context, error, stackTrace) =>
                                    const _PosterPlaceholder(),
                              )
                            : const _PosterPlaceholder(),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                entry.title,
                                key: const Key('detail_hero_title'),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (showOriginalTitle) ...<Widget>[
                                const SizedBox(height: 4),
                                Text(
                                  entry.originalTitle!.trim(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroGradientFallback extends StatelessWidget {
  const _HeroGradientFallback();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            AppColors.primary.withValues(alpha: 0.3),
            AppColors.elevatedSurface,
            AppColors.background,
          ],
        ),
      ),
    );
  }
}

class _PosterPlaceholder extends StatelessWidget {
  const _PosterPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.elevatedSurface,
      child: Center(
        child: Icon(
          Icons.movie_outlined,
          size: 36,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconColor = AppColors.textPrimary,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background.withValues(alpha: 0.65),
      shape: CircleBorder(
        side: BorderSide(color: AppColors.border.withValues(alpha: 0.85)),
      ),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: 20, color: iconColor),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    super.key,
    required this.child,
    required this.onTap,
    this.backgroundColor = AppColors.elevatedSurface,
    this.borderColor = AppColors.border,
  });

  final Widget child;
  final VoidCallback onTap;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: StadiumBorder(side: BorderSide(color: borderColor)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: child,
        ),
      ),
    );
  }
}

class _ExpandableSynopsis extends StatelessWidget {
  const _ExpandableSynopsis({
    required this.text,
    required this.expanded,
    required this.readMoreLabel,
    required this.showLessLabel,
    required this.onToggle,
  });

  final String text;
  final bool expanded;
  final String readMoreLabel;
  final String showLessLabel;
  final VoidCallback onToggle;

  static const TextStyle _bodyStyle = TextStyle(
    fontSize: 13.5,
    height: 1.5,
    color: AppColors.textPrimary,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: _bodyStyle),
          maxLines: 3,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final exceedsThreeLines = painter.didExceedMaxLines;
        painter.dispose();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              text,
              style: _bodyStyle,
              maxLines: expanded ? null : 3,
              overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (exceedsThreeLines)
              TextButton(
                key: const Key('detail_synopsis_toggle'),
                onPressed: onToggle,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: AppColors.primary,
                ),
                child: Text(
                  expanded ? showLessLabel : readMoreLabel,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

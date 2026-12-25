import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/confirm_delete_entry.dart';
import '../../data/db/models/media_entry.dart';
import '../../data/db/models/tag.dart';
import '../../l10n/app_localizations.dart';
import '../detail/detail_screen.dart';
import '../entry_form/entry_form_screen.dart';
import '../entry_form/tmdb_search_screen.dart';
import 'home_providers.dart';
import 'widgets/poster_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({
    super.key,
    this.onAddEntry,
    this.onEditEntry,
    this.onEntryTap,
  });

  final VoidCallback? onAddEntry;
  final ValueChanged<MediaEntry>? onEditEntry;
  final ValueChanged<MediaEntry>? onEntryTap;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const Duration _searchDebounceDuration = Duration(milliseconds: 300);

  late final TextEditingController _searchController;
  Timer? _searchDebounce;
  bool _hasSearchText = false;

  @override
  void initState() {
    super.initState();
    final initialQuery = ref.read(entryFilterProvider).query;
    _searchController = TextEditingController(text: initialQuery);
    _hasSearchText = initialQuery.isNotEmpty;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final nonEmpty = value.isNotEmpty;
    if (nonEmpty != _hasSearchText) {
      setState(() {
        _hasSearchText = nonEmpty;
      });
    }
    _searchDebounce = Timer(_searchDebounceDuration, () {
      if (!mounted) {
        return;
      }
      ref.read(entryFilterProvider.notifier).setQuery(value);
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    if (_hasSearchText) {
      setState(() {
        _hasSearchText = false;
      });
    }
    ref.read(entryFilterProvider.notifier).setQuery('');
  }

  void _resetFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    if (_hasSearchText) {
      setState(() {
        _hasSearchText = false;
      });
    }
    ref.read(entryFilterProvider.notifier).resetFilters();
  }

  void _handleAddEntry() {
    if (widget.onAddEntry != null) {
      widget.onAddEntry!();
      return;
    }
    Navigator.of(context).push<MediaEntry>(
      MaterialPageRoute<MediaEntry>(
        builder: (_) => const TmdbSearchScreen(),
      ),
    );
  }

  Future<void> _handleEditEntry(MediaEntry entry) async {
    if (widget.onEditEntry != null) {
      widget.onEditEntry!(entry);
      return;
    }
    final container = ProviderScope.containerOf(context, listen: false);
    final mediaRepo = container.read(mediaRepositoryProvider);
    final fullEntry = await mediaRepo.getById(entry.id) ?? entry;
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push<MediaEntry>(
      MaterialPageRoute<MediaEntry>(
        builder: (_) => EntryFormScreen(existingEntry: fullEntry),
      ),
    );
  }

  void _handleEntryTap(MediaEntry entry) {
    if (widget.onEntryTap != null) {
      widget.onEntryTap!(entry);
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DetailScreen(
          entryId: entry.id,
          onEditEntry: widget.onEditEntry,
        ),
      ),
    );
  }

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
    );
    if (!deleted) {
      return;
    }
    recordLocalDataMutation(container);
  }

  Future<void> _showStatusSheet(WatchStatus? currentStatus) async {
    final l10n = AppLocalizations.of(context)!;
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
        final options = <(WatchStatus?, String)>[
          (null, l10n.statusAll),
          (WatchStatus.watched, l10n.statusWatched),
          (WatchStatus.watching, l10n.statusWatching),
          (WatchStatus.wantToWatch, l10n.statusWantToWatch),
          (WatchStatus.upcoming, l10n.statusUpcoming),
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
                      color: colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                for (final (status, label) in options)
                  ListTile(
                    title: Text(
                      label,
                      style: TextStyle(
                        fontWeight: currentStatus == status
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: currentStatus == status
                            ? colors.primary
                            : colors.textPrimary,
                      ),
                    ),
                    trailing: currentStatus == status
                        ? Icon(
                            Icons.check_rounded,
                            color: colors.primary,
                            size: 20,
                          )
                        : null,
                    onTap: () {
                      ref.read(entryFilterProvider.notifier).setStatus(status);
                      Navigator.of(sheetContext).pop();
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final filter = ref.watch(entryFilterProvider);
    final entriesAsync = ref.watch(filteredEntriesProvider);
    final tagsAsync = ref.watch(allTagsProvider);

    final tags = tagsAsync.value ?? const <Tag>[];
    final activeTag = filter.tagId == null
        ? null
        : tags.cast<Tag?>().firstWhere(
              (tag) => tag?.id == filter.tagId,
              orElse: () => null,
            );
    final hasActiveFilters = _hasActiveFilters(filter);
    final totalCountAsync =
        hasActiveFilters && (entriesAsync.value?.isEmpty ?? false)
            ? ref.watch(totalEntryCountProvider)
            : null;
    final headerLabel = _buildActiveFilterLabel(l10n, filter, activeTag);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        textInputAction: TextInputAction.search,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: colors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: l10n.searchHint,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: colors.textSecondary,
                          ),
                          suffixIcon: _hasSearchText
                              ? IconButton(
                                  key: const Key('home_search_clear'),
                                  tooltip: MaterialLocalizations.of(
                                    context,
                                  ).closeButtonTooltip,
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: colors.textSecondary,
                                  ),
                                  onPressed: _clearSearch,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: Material(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        key: const Key('home_add_button'),
                        tooltip: l10n.homeAddEntry,
                        onPressed: _handleAddEntry,
                        icon: Icon(
                          Icons.add_rounded,
                          color: colors.onPrimary,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: <Widget>[
                  _FilterPill(
                    label: l10n.filterAll,
                    selected: filter.mediaType == null,
                    onTap: () => ref
                        .read(entryFilterProvider.notifier)
                        .setMediaType(null),
                  ),
                  const SizedBox(width: 6),
                  _FilterPill(
                    label: l10n.filterMovie,
                    selected: filter.mediaType == MediaType.movie,
                    onTap: () => ref
                        .read(entryFilterProvider.notifier)
                        .setMediaType(MediaType.movie),
                  ),
                  const SizedBox(width: 6),
                  _FilterPill(
                    label: l10n.filterSeries,
                    selected: filter.mediaType == MediaType.series,
                    onTap: () => ref
                        .read(entryFilterProvider.notifier)
                        .setMediaType(MediaType.series),
                  ),
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: colors.border,
                  ),
                  _FilterPill(
                    label: l10n.filterFavorites,
                    selected: filter.favoriteOnly,
                    icon: filter.favoriteOnly
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    onTap: () => ref
                        .read(entryFilterProvider.notifier)
                        .toggleFavoriteOnly(),
                  ),
                  const SizedBox(width: 6),
                  _FilterPill(
                    key: const Key('home_upcoming_filter'),
                    label: l10n.statusUpcoming,
                    icon: Icons.schedule_rounded,
                    selected: filter.status == WatchStatus.upcoming,
                    onTap: () => ref
                        .read(entryFilterProvider.notifier)
                        .toggleUpcoming(),
                  ),
                  const SizedBox(width: 6),
                  _FilterPill(
                    key: const Key('home_status_filter'),
                    label: _statusLabel(
                      l10n,
                      filter.status == WatchStatus.upcoming
                          ? null
                          : filter.status,
                    ),
                    selected:
                        filter.status != null &&
                        filter.status != WatchStatus.upcoming,
                    trailingIcon: Icons.keyboard_arrow_down_rounded,
                    onTap: () => _showStatusSheet(filter.status),
                  ),
                  const SizedBox(width: 6),
                  _SortMenuButton(
                    currentSort: filter.sortOrder,
                    l10n: l10n,
                    onSelected: (sortOrder) => ref
                        .read(entryFilterProvider.notifier)
                        .setSortOrder(sortOrder),
                  ),
                ],
              ),
            ),
            if (tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: <Widget>[
                    if (filter.tagId != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 16, right: 6),
                        child: _TagResetChip(
                          onTap: () =>
                              ref.read(entryFilterProvider.notifier).clearTag(),
                        ),
                      ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: EdgeInsets.fromLTRB(
                          filter.tagId != null ? 0 : 16,
                          0,
                          16,
                          0,
                        ),
                        child: Row(
                          children: <Widget>[
                            for (var i = 0; i < tags.length; i++) ...<Widget>[
                              if (i > 0) const SizedBox(width: 6),
                              _TagPill(
                                key: ValueKey<String>(
                                  'home_tag_${tags[i].id}',
                                ),
                                label: tags[i].name,
                                selected: filter.tagId == tags[i].id,
                                onTap: () => ref
                                    .read(entryFilterProvider.notifier)
                                    .selectTag(tags[i].id),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      headerLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (entriesAsync.hasValue)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.elevatedSurface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        '${entriesAsync.value!.length}',
                        key: const Key('home_entries_count'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _buildBody(
                context: context,
                l10n: l10n,
                entriesAsync: entriesAsync,
                totalCountAsync: totalCountAsync,
                hasActiveFilters: hasActiveFilters,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required AppLocalizations l10n,
    required AsyncValue<List<MediaEntry>> entriesAsync,
    required AsyncValue<int>? totalCountAsync,
    required bool hasActiveFilters,
  }) {
    final colors = context.scenemaColors;
    if (entriesAsync.isLoading && !entriesAsync.hasValue) {
      return Center(
        child: CircularProgressIndicator(color: colors.primary),
      );
    }

    if (entriesAsync.hasError && !entriesAsync.hasValue) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            '${entriesAsync.error}',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textSecondary),
          ),
        ),
      );
    }

    final entries = entriesAsync.value ?? const <MediaEntry>[];
    if (entries.isEmpty) {
      if (hasActiveFilters &&
          totalCountAsync != null &&
          totalCountAsync.isLoading &&
          !totalCountAsync.hasValue) {
        return Center(
          child: CircularProgressIndicator(color: colors.primary),
        );
      }
      final totalCount = totalCountAsync?.value;
      final isFilteredEmpty = hasActiveFilters && (totalCount ?? 0) > 0;
      return _EmptyState(
        icon: isFilteredEmpty
            ? Icons.search_off_rounded
            : Icons.movie_outlined,
        title: l10n.homeEmptyTitle,
        subtitle: isFilteredEmpty ? null : l10n.homeEmptySubtitle,
        addLabel: l10n.homeAddEntry,
        onAdd: _handleAddEntry,
        resetLabel: isFilteredEmpty ? l10n.filterAll : null,
        onReset: isFilteredEmpty ? _resetFilters : null,
      );
    }

    final crossAxisCount = MediaQuery.sizeOf(context).width < 360 ? 2 : 3;
    final textScaler = MediaQuery.textScalerOf(context);
    final titleHeight = textScaler.scale(12.0) * 1.25 * 2;
    final metaRowHeight = math.max(13.0, textScaler.scale(11.0) * 1.45);
    final metadataHeight = titleHeight + metaRowHeight + 26.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        const horizontalPadding = 16.0;
        const spacing = 12.0;
        final availableWidth = math.max(
          0.0,
          constraints.maxWidth - horizontalPadding * 2,
        );
        final tileWidth = math.max(
          40.0,
          (availableWidth - spacing * (crossAxisCount - 1)) / crossAxisCount,
        );
        final posterHeight = tileWidth * 1.5;

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(
            horizontalPadding,
            4,
            horizontalPadding,
            24,
          ),
          addAutomaticKeepAlives: false,
          scrollCacheExtent: const ScrollCacheExtent.pixels(300),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: posterHeight + metadataHeight,
          ),
          itemCount: entries.length + 1,
          itemBuilder: (context, index) {
            if (index == entries.length) {
              return _AddEntryDashedCard(
                label: l10n.homeAddEntry,
                onTap: _handleAddEntry,
              );
            }
            final entry = entries[index];
            return PosterCard(
              key: ValueKey<String>(entry.id),
              entry: entry,
              onTap: () => _handleEntryTap(entry),
              onEdit: () => _handleEditEntry(entry),
              onToggleFavorite: () => _toggleFavorite(entry),
              onDelete: () => _confirmAndDelete(entry),
            );
          },
        );
      },
    );
  }

  static bool _hasActiveFilters(EntryFilter filter) {
    return filter.query.trim().isNotEmpty ||
        filter.mediaType != null ||
        filter.favoriteOnly ||
        filter.status != null ||
        filter.tagId != null;
  }

  static String _buildActiveFilterLabel(
    AppLocalizations l10n,
    EntryFilter filter,
    Tag? activeTag,
  ) {
    final parts = <String>[];
    if (filter.mediaType == MediaType.movie) {
      parts.add(l10n.filterMovie);
    } else if (filter.mediaType == MediaType.series) {
      parts.add(l10n.filterSeries);
    }
    if (filter.favoriteOnly) {
      parts.add(l10n.filterFavorites);
    }
    if (filter.status != null) {
      parts.add(_statusLabel(l10n, filter.status));
    }
    if (activeTag != null) {
      parts.add(activeTag.name);
    }
    if (parts.isEmpty) {
      return l10n.filterAll;
    }
    return parts.join(' · ');
  }

  static String _statusLabel(AppLocalizations l10n, WatchStatus? status) {
    return switch (status) {
      null => l10n.statusAll,
      WatchStatus.watched => l10n.statusWatched,
      WatchStatus.watching => l10n.statusWatching,
      WatchStatus.wantToWatch => l10n.statusWantToWatch,
      WatchStatus.upcoming => l10n.statusUpcoming,
    };
  }
}

String _sortLabel(AppLocalizations l10n, SortOrder sortOrder) {
  return switch (sortOrder) {
    SortOrder.newest => l10n.sortNewest,
    SortOrder.highestRating => l10n.sortHighestRated,
    SortOrder.titleAsc => l10n.sortTitleAsc,
    SortOrder.yearDesc => l10n.sortYear,
  };
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.trailingIcon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final contentColor = selected ? colors.onPrimary : colors.textSecondary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.elevatedSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? colors.primary : colors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 14, color: contentColor),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: contentColor,
                ),
              ),
              if (trailingIcon != null) ...<Widget>[
                const SizedBox(width: 2),
                Icon(trailingIcon, size: 15, color: contentColor),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SortMenuButton extends StatelessWidget {
  const _SortMenuButton({
    required this.currentSort,
    required this.l10n,
    required this.onSelected,
  });

  final SortOrder currentSort;
  final AppLocalizations l10n;
  final ValueChanged<SortOrder> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return PopupMenuButton<SortOrder>(
      key: const Key('home_sort_menu'),
      tooltip: l10n.sortLabel,
      color: colors.elevatedSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border),
      ),
      onSelected: onSelected,
      itemBuilder: (context) => <PopupMenuEntry<SortOrder>>[
        for (final order in SortOrder.values)
          PopupMenuItem<SortOrder>(
            value: order,
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: currentSort == order
                      ? colors.primary
                      : Colors.transparent,
                ),
                const SizedBox(width: 8),
                Text(
                  _sortLabel(l10n, order),
                  style: TextStyle(
                    fontWeight: currentSort == order
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: currentSort == order
                        ? colors.primary
                        : colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: colors.elevatedSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.sort_rounded,
              size: 14,
              color: colors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              _sortLabel(l10n, currentSort),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.elevatedSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? colors.primary : colors.border,
            ),
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? colors.onPrimary : colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TagResetChip extends StatelessWidget {
  const _TagResetChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final tooltip = MaterialLocalizations.of(context).closeButtonTooltip;
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: Material(
          color: colors.elevatedSurface,
          shape: CircleBorder(
            side: BorderSide(color: colors.primary),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('home_tag_clear'),
            onTap: onTap,
            child: SizedBox(
              width: 30,
              height: 30,
              child: Icon(
                Icons.close_rounded,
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

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.addLabel,
    required this.onAdd,
    this.resetLabel,
    this.onReset,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String addLabel;
  final VoidCallback onAdd;
  final String? resetLabel;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.border),
              ),
              child: Icon(icon, size: 30, color: colors.textSecondary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            if (subtitle != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: colors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                if (resetLabel != null && onReset != null)
                  OutlinedButton.icon(
                    onPressed: onReset,
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                    label: Text(resetLabel!),
                  ),
                ElevatedButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(addLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddEntryDashedCard extends StatelessWidget {
  const _AddEntryDashedCard({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return CustomPaint(
      painter: _DashedRoundedRectPainter(
        color: colors.border,
        radius: 12,
        strokeWidth: 1.25,
        dashWidth: 6,
        dashSpace: 4,
      ),
      child: Material(
        color: colors.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.elevatedSurface,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.border),
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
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

class _DashedRoundedRectPainter extends CustomPainter {
  const _DashedRoundedRectPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
    required this.dashWidth,
    required this.dashSpace,
  });

  final Color color;
  final double radius;
  final double strokeWidth;
  final double dashWidth;
  final double dashSpace;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(0, size.width - strokeWidth),
      math.max(0, size.height - strokeWidth),
    );
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashWidth, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.radius != radius ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.dashWidth != dashWidth ||
        oldDelegate.dashSpace != dashSpace;
  }
}

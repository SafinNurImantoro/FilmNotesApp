import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_image_cache.dart';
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
    this.filterAreaKey,
  });

  final VoidCallback? onAddEntry;
  final ValueChanged<MediaEntry>? onEditEntry;
  final ValueChanged<MediaEntry>? onEntryTap;
  final GlobalKey? filterAreaKey;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const Duration _searchDebounceDuration = Duration(milliseconds: 300);
  static const String _longPressHintPrefsKey = 'home_longpress_hint_dismissed';

  late final TextEditingController _searchController;
  Timer? _searchDebounce;
  bool _hasSearchText = false;
  late bool _longPressHintDismissed;

  @override
  void initState() {
    super.initState();
    final initialQuery = ref.read(entryFilterProvider).query;
    _searchController = TextEditingController(text: initialQuery);
    _hasSearchText = initialQuery.isNotEmpty;
    _longPressHintDismissed =
        ref.read(sharedPreferencesProvider).getBool(_longPressHintPrefsKey) ??
            false;
  }

  void _dismissLongPressHint() {
    if (_longPressHintDismissed) {
      return;
    }
    setState(() {
      _longPressHintDismissed = true;
    });
    ref
        .read(sharedPreferencesProvider)
        .setBool(_longPressHintPrefsKey, true);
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
      onUndoRestored: () => recordLocalDataMutation(container),
    );
    if (!deleted) {
      return;
    }
    recordLocalDataMutation(container);
  }

  Future<void> _showFilterSortSheet(EntryFilter filter) async {
    final l10n = AppLocalizations.of(context)!;
    final sheetColors = context.scenemaColors;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: sheetColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: sheetColors.border),
      ),
      builder: (sheetContext) {
        final colors = sheetContext.scenemaColors;
        final statusOptions = <(WatchStatus?, String)>[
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
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text(
                    l10n.homeFilterSortTitle,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
                  child: Text(
                    l10n.entryFieldStatus,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                for (final (status, label) in statusOptions)
                  ListTile(
                    dense: true,
                    leading: status == null
                        ? SizedBox(
                            width: 24,
                            height: 24,
                            child: Icon(
                              Icons.apps_rounded,
                              size: 18,
                              color: colors.textSecondary,
                            ),
                          )
                        : StatusIconBadge(status: status, l10n: l10n),
                    title: Text(
                      label,
                      style: TextStyle(
                        fontWeight: filter.status == status
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: filter.status == status
                            ? colors.primary
                            : colors.textPrimary,
                      ),
                    ),
                    trailing: filter.status == status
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
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Divider(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
                  child: Text(
                    l10n.sortLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                for (final order in SortOrder.values)
                  ListTile(
                    dense: true,
                    title: Text(
                      _sortLabel(l10n, order),
                      style: TextStyle(
                        fontWeight: filter.sortOrder == order
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: filter.sortOrder == order
                            ? colors.primary
                            : colors.textPrimary,
                      ),
                    ),
                    trailing: filter.sortOrder == order
                        ? Icon(
                            Icons.check_rounded,
                            color: colors.primary,
                            size: 20,
                          )
                        : null,
                    onTap: () {
                      ref
                          .read(entryFilterProvider.notifier)
                          .setSortOrder(order);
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
    final hasSheetFilterActive =
        (filter.status != null && filter.status != WatchStatus.upcoming) ||
            filter.sortOrder != SortOrder.newest;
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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.border),
                    ),
                    padding: const EdgeInsets.all(3),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/mascots/lumi_clapperboard.png',
                        fit: BoxFit.contain,
                        cacheWidth: AppImageCache.mascotAvatarWidth,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text.rich(
                          TextSpan(
                            text: 'SCENEMA',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              height: 1.1,
                              color: colors.textPrimary,
                            ),
                            children: <InlineSpan>[
                              TextSpan(
                                text: '.',
                                style: TextStyle(color: colors.primary),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          l10n.homeSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Material(
                        color: hasSheetFilterActive
                            ? colors.highlightContainer
                            : colors.surface,
                        shape: CircleBorder(
                          side: BorderSide(
                            color: hasSheetFilterActive
                                ? colors.primary.withValues(alpha: 0.5)
                                : colors.border,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: IconButton(
                          key: const Key('home_filter_sort_button'),
                          tooltip: l10n.homeFilterSortTitle,
                          constraints: const BoxConstraints.tightFor(
                            width: 44,
                            height: 44,
                          ),
                          onPressed: () => _showFilterSortSheet(filter),
                          icon: Icon(
                            Icons.tune_rounded,
                            size: 20,
                            color: hasSheetFilterActive
                                ? colors.primary
                                : colors.textPrimary,
                          ),
                        ),
                      ),
                      if (hasSheetFilterActive)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: IgnorePointer(
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: colors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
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
                    fillColor: colors.surface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: colors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: colors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(color: colors.primary, width: 1.5),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Container(
                key: widget.filterAreaKey,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: colors.highlightContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: <Widget>[
                          _FilterPill(
                            label: l10n.filterAll,
                            selected: filter.mediaType == null,
                            onTap: () => ref
                                .read(entryFilterProvider.notifier)
                                .setMediaType(null),
                          ),
                          const SizedBox(width: 5),
                          _FilterPill(
                            label: l10n.filterMovie,
                            selected: filter.mediaType == MediaType.movie,
                            onTap: () => ref
                                .read(entryFilterProvider.notifier)
                                .setMediaType(MediaType.movie),
                          ),
                          const SizedBox(width: 5),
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
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            color: colors.textSecondary.withValues(alpha: 0.25),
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
                          const SizedBox(width: 5),
                          _FilterPill(
                            key: const Key('home_upcoming_filter'),
                            label: l10n.statusUpcoming,
                            icon: Icons.event_rounded,
                            selected: filter.status == WatchStatus.upcoming,
                            onTap: () => ref
                                .read(entryFilterProvider.notifier)
                                .toggleUpcoming(),
                          ),
                        ],
                      ),
                    ),
                    if (tags.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          if (filter.tagId != null)
                            Padding(
                              padding:
                                  const EdgeInsets.only(left: 10, right: 6),
                              child: _TagResetChip(
                                onTap: () => ref
                                    .read(entryFilterProvider.notifier)
                                    .clearTag(),
                              ),
                            ),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding: EdgeInsets.fromLTRB(
                                filter.tagId != null ? 0 : 10,
                                0,
                                10,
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
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      headerLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (entriesAsync.hasValue)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.highlightContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${entriesAsync.value!.length}',
                        key: const Key('home_entries_count'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!_longPressHintDismissed &&
                (entriesAsync.value?.isNotEmpty ?? false))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: _LongPressHintBanner(
                  text: l10n.homeLongPressHint,
                  onDismiss: _dismissLongPressHint,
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
        useMascot: !isFilteredEmpty,
        icon: Icons.search_off_rounded,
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
    final metaRowHeight = math.max(14.0, textScaler.scale(11.0) * 1.45);
    final metadataHeight = titleHeight + metaRowHeight + 18.0;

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
            44,
          ),
          addAutomaticKeepAlives: false,
          scrollCacheExtent: const ScrollCacheExtent.pixels(300),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: spacing,
            mainAxisSpacing: 14,
            mainAxisExtent: posterHeight + metadataHeight,
          ),
          itemCount: entries.length + 1,
          itemBuilder: (context, index) {
            if (index == entries.length) {
              return _AddEntryDashedCard(
                key: const Key('home_add_card'),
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
              onLongPressOpened: _dismissLongPressHint,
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
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final contentColor = selected ? colors.onPrimary : colors.textPrimary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(20),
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
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: contentColor,
                ),
              ),
            ],
          ),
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
            color: selected ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? colors.onPrimary : colors.textPrimary,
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
          color: colors.surface,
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
                color: colors.primary,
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
    required this.useMascot,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.addLabel,
    required this.onAdd,
    this.resetLabel,
    this.onReset,
  });

  final bool useMascot;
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
        padding: const EdgeInsets.fromLTRB(32, 20, 32, 44),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (useMascot)
              Container(
                width: 118,
                height: 118,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: colors.border),
                ),
                child: Image.asset(
                  'assets/images/mascots/lumi_clapperboard.png',
                  fit: BoxFit.contain,
                  cacheWidth: AppImageCache.posterCardWidth,
                ),
              )
            else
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
                fontWeight: FontWeight.w700,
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

class _LongPressHintBanner extends StatelessWidget {
  const _LongPressHintBanner({
    required this.text,
    required this.onDismiss,
  });

  final String text;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Container(
      key: const Key('home_longpress_hint'),
      padding: const EdgeInsets.fromLTRB(12, 4, 2, 4),
      decoration: BoxDecoration(
        color: colors.highlightContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.touch_app_outlined,
            size: 16,
            color: colors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: colors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          IconButton(
            key: const Key('home_longpress_hint_dismiss'),
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: onDismiss,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.close_rounded,
              size: 16,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddEntryDashedCard extends StatelessWidget {
  const _AddEntryDashedCard({
    super.key,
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
        color: colors.primary.withValues(alpha: 0.45),
        radius: 12,
        strokeWidth: 1.25,
        dashWidth: 6,
        dashSpace: 4,
      ),
      child: Material(
        color: colors.highlightContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  Icons.add_rounded,
                  size: 26,
                  color: colors.primary,
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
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

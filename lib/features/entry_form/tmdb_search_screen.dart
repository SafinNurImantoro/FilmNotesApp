import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_image_cache.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/models/media_entry.dart';
import '../../data/tmdb/tmdb_models.dart';
import '../../l10n/app_localizations.dart';
import '../detail/detail_screen.dart';
import 'entry_form_screen.dart';

typedef _TmdbKey = (int tmdbId, MediaType mediaType);

class TmdbSearchScreen extends ConsumerStatefulWidget {
  const TmdbSearchScreen({super.key});

  @override
  ConsumerState<TmdbSearchScreen> createState() => _TmdbSearchScreenState();
}

class _TmdbSearchScreenState extends ConsumerState<TmdbSearchScreen> {
  static const Duration _debounceDuration = Duration(milliseconds: 400);

  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;
  int _searchSeq = 0;

  bool _isOffline = false;
  bool _isSearching = false;
  bool _hasError = false;
  bool _hasSearched = false;
  bool _loadingDetails = false;
  _TmdbKey? _loadingDetailsKey;

  List<TmdbSearchItem> _results = const <TmdbSearchItem>[];
  Map<_TmdbKey, String> _existingByKey = const <_TmdbKey, String>{};

  @override
  void initState() {
    super.initState();
    _checkConnectivity();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _checkConnectivity({bool retrySearchIfOnline = false}) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final check = container.read(connectivityCheckerProvider);
    final online = await check();
    if (!mounted) return;
    final wasOffline = _isOffline;
    setState(() {
      _isOffline = !online;
    });
    if (retrySearchIfOnline && online && (wasOffline || !_hasSearched)) {
      final trimmed = _searchController.text.trim();
      if (trimmed.isNotEmpty) {
        await _performSearch(trimmed);
      }
    }
  }

  void _onQueryChanged(String value) {
    _debounceTimer?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _searchSeq++;
      setState(() {
        _isSearching = false;
        _hasError = false;
        _hasSearched = false;
        _results = const <TmdbSearchItem>[];
        _existingByKey = const <_TmdbKey, String>{};
      });
      return;
    }

    setState(() {});
    _debounceTimer = Timer(_debounceDuration, () {
      _performSearch(trimmed);
    });
  }

  void _onQuerySubmitted(String value) {
    _debounceTimer?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _performSearch(trimmed);
  }

  void _clearQuery() {
    _debounceTimer?.cancel();
    _searchController.clear();
    _searchSeq++;
    setState(() {
      _isSearching = false;
      _hasError = false;
      _hasSearched = false;
      _results = const <TmdbSearchItem>[];
      _existingByKey = const <_TmdbKey, String>{};
    });
  }

  Future<void> _performSearch(String query) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final tmdbService = container.read(tmdbServiceProvider);
    final mediaRepo = container.read(mediaRepositoryProvider);
    if (!tmdbService.isConfigured || _isOffline) {
      return;
    }

    final seq = ++_searchSeq;
    final localeCode = Localizations.localeOf(context).languageCode;

    setState(() {
      _isSearching = true;
      _hasError = false;
    });

    try {
      final items = await tmdbService.searchMulti(
        query,
        localeCode: localeCode,
      );
      if (!mounted || seq != _searchSeq) {
        return;
      }

      final matches = await mediaRepo.findExistingIdsByTmdbKeys(
        items.map((item) => (item.tmdbId, item.mediaType)),
      );
      if (!mounted || seq != _searchSeq) {
        return;
      }

      setState(() {
        _results = items;
        _existingByKey = matches;
        _isSearching = false;
        _hasSearched = true;
        _hasError = false;
      });
    } catch (_) {
      if (!mounted || seq != _searchSeq) {
        return;
      }
      setState(() {
        _results = const <TmdbSearchItem>[];
        _existingByKey = const <_TmdbKey, String>{};
        _isSearching = false;
        _hasSearched = true;
        _hasError = true;
      });
    }
  }

  Future<void> _refreshDuplicates() async {
    if (_results.isEmpty) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final mediaRepo = container.read(mediaRepositoryProvider);
    final seq = _searchSeq;

    final matches = await mediaRepo.findExistingIdsByTmdbKeys(
      _results.map((item) => (item.tmdbId, item.mediaType)),
    );
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _existingByKey = matches;
    });
  }

  Future<void> _openManualForm() async {
    final saved = await Navigator.of(context).push<MediaEntry>(
      MaterialPageRoute<MediaEntry>(
        builder: (_) => const EntryFormScreen(),
      ),
    );
    if (saved != null && mounted) {
      Navigator.of(context).pop(saved);
    }
  }

  Future<void> _onResultTap(TmdbSearchItem item) async {
    final key = (item.tmdbId, item.mediaType);
    final existingId = _existingByKey[key];
    if (existingId != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => DetailScreen(entryId: existingId),
        ),
      );
      return;
    }

    if (_loadingDetails) return;
    final l10n = AppLocalizations.of(context)!;
    final localeCode = Localizations.localeOf(context).languageCode;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final tmdbService = container.read(tmdbServiceProvider);

    setState(() {
      _loadingDetails = true;
      _loadingDetailsKey = key;
    });

    try {
      final details = await tmdbService.fetchDetails(
        item.tmdbId,
        item.mediaType,
        localeCode: localeCode,
      );
      if (!mounted) return;
      setState(() {
        _loadingDetails = false;
        _loadingDetailsKey = null;
      });

      final saved = await Navigator.of(context).push<MediaEntry>(
        MaterialPageRoute<MediaEntry>(
          builder: (_) => EntryFormScreen(prefillTmdb: details),
        ),
      );
      if (saved != null && mounted) {
        Navigator.of(context).pop(saved);
      }
    } catch (_) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.entryDetailsError)),
      );
      if (mounted) {
        setState(() {
          _loadingDetails = false;
          _loadingDetailsKey = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final tmdbService = ref.watch(tmdbServiceProvider);
    final isConfigured = tmdbService.isConfigured;

    ref.listen<int>(dataVersionProvider, (_, _) {
      _refreshDuplicates();
    });

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          l10n.entryNewTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton.icon(
              key: const Key('tmdb_add_manual_button'),
              onPressed: _openManualForm,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.52,
                ),
                child: Text(
                  l10n.entryAddManual,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              style: TextButton.styleFrom(
                backgroundColor: colors.highlightContainer,
                foregroundColor: colors.textPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                key: const Key('tmdb_search_field'),
                controller: _searchController,
                enabled: isConfigured && !_isOffline,
                onChanged: _onQueryChanged,
                onSubmitted: _onQuerySubmitted,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l10n.entrySearchTmdbHint,
                  fillColor: colors.surface,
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
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          key: const Key('tmdb_search_clear'),
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).closeButtonTooltip,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: colors.textSecondary,
                          ),
                          onPressed: _clearQuery,
                        )
                      : null,
                ),
              ),
            ),
            if (!isConfigured)
              _InfoBanner(
                key: const Key('tmdb_unconfigured_banner'),
                icon: Icons.key_off_rounded,
                message: l10n.entryTmdbNotConfigured,
                actionLabel: l10n.entryAddManual,
                onAction: _openManualForm,
              )
            else if (_isOffline)
              _InfoBanner(
                key: const Key('tmdb_offline_banner'),
                icon: Icons.wifi_off_rounded,
                message: l10n.entryOfflineBanner,
                actionLabel: l10n.entryAddManual,
                onAction: _openManualForm,
                secondaryActionKey: const Key('tmdb_retry_button'),
                secondaryActionLabel: l10n.actionRetry,
                onSecondaryAction: () =>
                    _checkConnectivity(retrySearchIfOnline: true),
              ),
            Expanded(
              child: _buildBody(
                l10n: l10n,
                isConfigured: isConfigured,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required AppLocalizations l10n,
    required bool isConfigured,
  }) {
    if (!isConfigured || _isOffline) {
      return const SizedBox.shrink();
    }

    if (_isSearching) {
      final colors = context.scenemaColors;
      return Center(
        child: CircularProgressIndicator(color: colors.primary),
      );
    }

    if (_hasError) {
      return _CenteredMessageState(
        icon: Icons.cloud_off_rounded,
        message: l10n.entrySearchError,
        actionLabel: l10n.entryAddManual,
        onAction: _openManualForm,
        secondaryActionKey: const Key('tmdb_search_retry_button'),
        secondaryActionLabel: l10n.actionRetry,
        onSecondaryAction: () {
          final trimmed = _searchController.text.trim();
          if (trimmed.isNotEmpty) {
            _performSearch(trimmed);
          }
        },
      );
    }

    if (!_hasSearched) {
      return _CenteredMessageState(
        icon: Icons.movie_filter_outlined,
        message: l10n.entrySearchPrompt,
        actionLabel: l10n.entryAddManual,
        onAction: _openManualForm,
      );
    }

    if (_results.isEmpty) {
      return _CenteredMessageState(
        icon: Icons.search_off_rounded,
        message: l10n.entrySearchEmpty,
        actionLabel: l10n.entryAddManual,
        onAction: _openManualForm,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = _results[index];
        final key = (item.tmdbId, item.mediaType);
        final isDuplicate = _existingByKey.containsKey(key);
        final isLoadingThis = _loadingDetails && _loadingDetailsKey == key;

        return _TmdbResultTile(
          item: item,
          l10n: l10n,
          isDuplicate: isDuplicate,
          isLoading: isLoadingThis,
          onTap: () => _onResultTap(item),
        );
      },
    );
  }
}

class _TmdbResultTile extends StatelessWidget {
  const _TmdbResultTile({
    required this.item,
    required this.l10n,
    required this.isDuplicate,
    required this.isLoading,
    required this.onTap,
  });

  final TmdbSearchItem item;
  final AppLocalizations l10n;
  final bool isDuplicate;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final typeLabel = item.mediaType == MediaType.movie
        ? l10n.filterMovie
        : l10n.filterSeries;
    final metaParts = <String>[
      if (item.releaseYear != null) '${item.releaseYear}',
      typeLabel,
    ];

    return Card(
      key: Key('tmdb_result_${item.mediaType.dbValue}_${item.tmdbId}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 56,
                height: 84,
                decoration: BoxDecoration(
                  color: colors.elevatedSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: item.posterUrl != null
                    ? Image.network(
                        item.posterUrl!,
                        fit: BoxFit.cover,
                        cacheWidth: AppImageCache.tmdbSearchThumbWidth,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.low,
                        errorBuilder: (_, _, _) => const _MiniPosterFallback(),
                      )
                    : const _MiniPosterFallback(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      metaParts.join(' • '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        if (item.tmdbRating != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.ratingPillBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.star_rounded,
                                  size: 13,
                                  color: colors.ratingPillFg,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  item.tmdbRating!.toStringAsFixed(1),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.ratingPillFg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (isDuplicate)
                          Container(
                            key: Key(
                              'tmdb_duplicate_badge_${item.mediaType.dbValue}_${item.tmdbId}',
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.statusWatchedBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 13,
                                  color: colors.statusWatchedFg,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    l10n.entryAlreadyInCollection,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: colors.statusWatchedFg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (isLoading)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 8),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.primary,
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

class _MiniPosterFallback extends StatelessWidget {
  const _MiniPosterFallback();

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return ColoredBox(
      color: colors.elevatedSurface,
      child: Center(
        child: Icon(
          Icons.movie_outlined,
          size: 24,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({
    super.key,
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.secondaryActionKey,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final Key? secondaryActionKey;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(icon, size: 20, color: colors.textSecondary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ElevatedButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(actionLabel),
                ),
                if (secondaryActionLabel != null && onSecondaryAction != null)
                  OutlinedButton.icon(
                    key: secondaryActionKey,
                    onPressed: onSecondaryAction,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(secondaryActionLabel!),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CenteredMessageState extends StatelessWidget {
  const _CenteredMessageState({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.secondaryActionKey,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final Key? secondaryActionKey;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 40, color: colors.textSecondary),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                if (secondaryActionLabel != null && onSecondaryAction != null)
                  OutlinedButton.icon(
                    key: secondaryActionKey,
                    onPressed: onSecondaryAction,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(secondaryActionLabel!),
                  ),
                OutlinedButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(actionLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

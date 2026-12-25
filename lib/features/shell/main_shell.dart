import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/models/media_entry.dart';
import '../../l10n/app_localizations.dart';
import '../entry_form/tmdb_search_screen.dart';
import '../home/home_screen.dart';
import '../settings/manage_tags_screen.dart';
import '../settings/settings_screen.dart';
import '../stats/stats_screen.dart';
import 'widgets/scenema_tutorial_overlay.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({
    super.key,
    this.homeTab,
    this.statsTab,
    this.tagsTab,
    this.settingsTab,
    this.onAddEntry,
  });

  final Widget? homeTab;
  final Widget? statsTab;
  final Widget? tagsTab;
  final Widget? settingsTab;
  final VoidCallback? onAddEntry;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  final List<bool> _initializedTabs = <bool>[true, false, false, false];
  final GlobalKey _addButtonKey = GlobalKey();
  final GlobalKey _filterAreaKey = GlobalKey();
  final GlobalKey _bottomBarKey = GlobalKey();
  OverlayEntry? _tutorialEntry;

  bool get _hasDefaultTabs =>
      widget.homeTab == null &&
      widget.statsTab == null &&
      widget.tagsTab == null &&
      widget.settingsTab == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      if (!mounted) {
        return;
      }
      ref.read(backupCoordinatorProvider.notifier).init();
    });
    if (_hasDefaultTabs && !ref.read(tutorialCompletedProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showTutorial();
        }
      });
    }
  }

  @override
  void dispose() {
    _removeTutorialOverlay();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _removeTutorialOverlay() {
    _tutorialEntry?.remove();
    _tutorialEntry = null;
  }

  void _finishTutorial() {
    _removeTutorialOverlay();
    if (!mounted) {
      return;
    }
    ref.read(tutorialCompletedProvider.notifier).setValue(true);
  }

  void _showTutorial() {
    if (!mounted || _tutorialEntry != null) {
      return;
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      return;
    }

    _tutorialEntry = OverlayEntry(
      builder: (overlayContext) {
        final l10n = AppLocalizations.of(overlayContext)!;
        final steps = <TutorialStepData>[
          TutorialStepData(
            title: l10n.tutorialStep1Title,
            body: l10n.tutorialStep1Body,
            mascotAsset: 'assets/images/mascots/lumi_clapperboard.png',
            targetKey: _addButtonKey,
            targetBorderRadius: 18,
          ),
          TutorialStepData(
            title: l10n.tutorialStep2Title,
            body: l10n.tutorialStep2Body,
            mascotAsset: 'assets/images/mascots/lumi_search.png',
            targetKey: _filterAreaKey,
            targetBorderRadius: 20,
          ),
          TutorialStepData(
            title: l10n.tutorialStep3Title,
            body: l10n.tutorialStep3Body,
            mascotAsset: 'assets/images/mascots/lumi_tips.png',
            showStatusLegend: true,
          ),
          TutorialStepData(
            title: l10n.tutorialStep4Title,
            body: l10n.tutorialStep4Body,
            mascotAsset: 'assets/images/mascots/lumi_notes.png',
            targetKey: _bottomBarKey,
            targetBorderRadius: 16,
          ),
        ];

        return ScenemaTutorialOverlay(
          steps: steps,
          onFinish: _finishTutorial,
          onSkip: _finishTutorial,
        );
      },
    );
    overlay.insert(_tutorialEntry!);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) {
      return;
    }
    final coordinator = ref.read(backupCoordinatorProvider.notifier);
    if (state == AppLifecycleState.paused) {
      coordinator.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      coordinator.onAppResumed();
    }
  }

  @override
  void didHaveMemoryPressure() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  void _selectTab(int index) {
    if (_currentIndex == index) {
      return;
    }
    setState(() {
      _currentIndex = index;
      _initializedTabs[index] = true;
    });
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    ref.listen<int>(tutorialReplayCounterProvider, (_, _) {
      if (!mounted) {
        return;
      }
      _removeTutorialOverlay();
      setState(() {
        _currentIndex = 0;
        _initializedTabs[0] = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showTutorial();
        }
      });
    });

    return Scaffold(
      backgroundColor: colors.background,
      body: IndexedStack(
        index: _currentIndex,
        children: <Widget>[
          widget.homeTab ?? HomeScreen(filterAreaKey: _filterAreaKey),
          _initializedTabs[1]
              ? (widget.statsTab ?? StatsScreen(isActive: _currentIndex == 1))
              : const SizedBox.shrink(),
          _initializedTabs[2]
              ? (widget.tagsTab ?? const ManageTagsScreen(embedded: true))
              : const SizedBox.shrink(),
          _initializedTabs[3]
              ? (widget.settingsTab ?? const SettingsScreen())
              : const SizedBox.shrink(),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: keyboardOpen
          ? null
          : KeyedSubtree(
              key: _addButtonKey,
              child: _DiamondAddButton(
                key: const Key('shell_add_button'),
                tooltip: l10n.homeAddEntry,
                onPressed: _handleAddEntry,
              ),
            ),
      bottomNavigationBar: _ScenemaBottomBar(
        key: _bottomBarKey,
        currentIndex: _currentIndex,
        onSelect: _selectTab,
        l10n: l10n,
      ),
    );
  }
}

class _DiamondAddButton extends StatelessWidget {
  const _DiamondAddButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;

    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: SizedBox(
          width: 60,
          height: 60,
          child: Center(
            child: Transform.rotate(
              angle: math.pi / 4,
              child: Material(
                color: colors.primary,
                elevation: 4,
                shadowColor: colors.primary.withValues(alpha: 0.35),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: colors.surface, width: 2.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onPressed,
                  child: SizedBox(
                    width: 46,
                    height: 46,
                    child: Center(
                      child: Transform.rotate(
                        angle: -math.pi / 4,
                        child: Icon(
                          Icons.add_rounded,
                          color: colors.onPrimary,
                          size: 26,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScenemaBottomBar extends StatelessWidget {
  const _ScenemaBottomBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.l10n,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;

    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Material(
        color: colors.surface,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 66),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _NavTabItem(
                      icon: Icons.home_outlined,
                      selectedIcon: Icons.home_rounded,
                      label: l10n.navHome,
                      selected: currentIndex == 0,
                      onTap: () => onSelect(0),
                    ),
                  ),
                  Expanded(
                    child: _NavTabItem(
                      icon: Icons.bar_chart_outlined,
                      selectedIcon: Icons.bar_chart_rounded,
                      label: l10n.navStats,
                      selected: currentIndex == 1,
                      onTap: () => onSelect(1),
                    ),
                  ),
                  const SizedBox(width: 68),
                  Expanded(
                    child: _NavTabItem(
                      icon: Icons.local_offer_outlined,
                      selectedIcon: Icons.local_offer_rounded,
                      label: l10n.navTags,
                      selected: currentIndex == 2,
                      onTap: () => onSelect(2),
                    ),
                  ),
                  Expanded(
                    child: _NavTabItem(
                      icon: Icons.settings_outlined,
                      selectedIcon: Icons.settings_rounded,
                      label: l10n.navSettings,
                      selected: currentIndex == 3,
                      onTap: () => onSelect(3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final fg = selected ? colors.primary : colors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.highlightContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    selected ? selectedIcon : icon,
                    size: 22,
                    color: selected ? colors.textPrimary : fg,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? colors.textPrimary : fg,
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

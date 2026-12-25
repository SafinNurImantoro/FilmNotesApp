import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_image_cache.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/db/models/media_entry.dart';
import '../../../l10n/app_localizations.dart';
import '../../home/widgets/poster_card.dart';

class TutorialStepData {
  const TutorialStepData({
    required this.title,
    required this.body,
    required this.mascotAsset,
    this.targetKey,
    this.targetBorderRadius = 16,
    this.showStatusLegend = false,
  });

  final String title;
  final String body;
  final String mascotAsset;
  final GlobalKey? targetKey;
  final double targetBorderRadius;
  final bool showStatusLegend;
}

class ScenemaTutorialOverlay extends StatefulWidget {
  const ScenemaTutorialOverlay({
    super.key,
    required this.steps,
    required this.onFinish,
    required this.onSkip,
  });

  final List<TutorialStepData> steps;
  final VoidCallback onFinish;
  final VoidCallback onSkip;

  @override
  State<ScenemaTutorialOverlay> createState() => _ScenemaTutorialOverlayState();
}

class _ScenemaTutorialOverlayState extends State<ScenemaTutorialOverlay> {
  int _stepIndex = 0;

  Rect? _measureTarget(GlobalKey? targetKey) {
    final targetContext = targetKey?.currentContext;
    if (targetContext == null) {
      return null;
    }
    final renderBox = targetContext.findRenderObject();
    if (renderBox is! RenderBox || !renderBox.hasSize) {
      return null;
    }
    final topLeft = renderBox.localToGlobal(Offset.zero);
    return topLeft & renderBox.size;
  }

  void _next() {
    if (_stepIndex >= widget.steps.length - 1) {
      widget.onFinish();
      return;
    }
    setState(() => _stepIndex++);
  }

  void _back() {
    if (_stepIndex == 0) {
      return;
    }
    setState(() => _stepIndex--);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final step = widget.steps[_stepIndex];
    final targetRect = _measureTarget(step.targetKey)?.inflate(6);
    final screenSize = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final scrimColor = HSLColor.fromColor(colors.background)
        .withLightness(0.06)
        .toColor()
        .withValues(alpha: 0.72);
    final isLast = _stepIndex == widget.steps.length - 1;

    final usableTop = padding.top + 12;
    final usableBottom = screenSize.height - padding.bottom - 12;
    final spaceAbove =
        targetRect == null ? 0.0 : math.max(0.0, targetRect.top - usableTop);
    final spaceBelow = targetRect == null
        ? 0.0
        : math.max(0.0, usableBottom - targetRect.bottom);
    final maxSideSpace = math.max(spaceAbove, spaceBelow);
    final centerCard = targetRect == null || maxSideSpace < 240;
    final showBelow = !centerCard && spaceBelow >= spaceAbove;

    final card = _TutorialCard(
      step: step,
      stepIndex: _stepIndex,
      totalSteps: widget.steps.length,
      isLast: isLast,
      l10n: l10n,
      onNext: _next,
      onBack: _stepIndex > 0 ? _back : null,
      onSkip: widget.onSkip,
    );

    return Material(
      key: const Key('tutorial_overlay'),
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: CustomPaint(
              painter: _SpotlightScrimPainter(
                scrimColor: scrimColor,
                ringColor: colors.primary,
                targetRect: targetRect,
                borderRadius: step.targetBorderRadius,
              ),
            ),
          ),
          if (centerCard)
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: card,
                  ),
                ),
              ),
            )
          else if (showBelow)
            Positioned(
              left: 16,
              right: 16,
              top: (targetRect.bottom + 12).clamp(usableTop, usableBottom),
              bottom: padding.bottom + 12,
              child: Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: card,
                  ),
                ),
              ),
            )
          else
            Positioned(
              left: 16,
              right: 16,
              top: usableTop,
              bottom: (screenSize.height - targetRect.top + 12)
                  .clamp(padding.bottom + 12, screenSize.height),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: card,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TutorialCard extends StatelessWidget {
  const _TutorialCard({
    required this.step,
    required this.stepIndex,
    required this.totalSteps,
    required this.isLast,
    required this.l10n,
    required this.onNext,
    required this.onBack,
    required this.onSkip,
  });

  final TutorialStepData step;
  final int stepIndex;
  final int totalSteps;
  final bool isLast;
  final AppLocalizations l10n;
  final VoidCallback onNext;
  final VoidCallback? onBack;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    final statusLegend = <(WatchStatus, String)>[
      (WatchStatus.watched, l10n.statusWatched),
      (WatchStatus.watching, l10n.statusWatching),
      (WatchStatus.wantToWatch, l10n.statusWantToWatch),
      (WatchStatus.upcoming, l10n.statusUpcoming),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: colors.highlightContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Image.asset(
                  step.mascotAsset,
                  fit: BoxFit.contain,
                  cacheWidth: AppImageCache.mascotAvatarWidth * 2,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.highlightContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${stepIndex + 1}/$totalSteps',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const Key('tutorial_skip_button'),
                          onPressed: onSkip,
                          style: TextButton.styleFrom(
                            foregroundColor: colors.textSecondary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(l10n.tutorialSkip),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        step.title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            step.body,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: colors.textSecondary,
            ),
          ),
          if (step.showStatusLegend) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.elevatedSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: <Widget>[
                  for (final (status, label) in statusLegend)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        StatusIconBadge(status: status, l10n: l10n),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              if (onBack != null)
                TextButton(
                  key: const Key('tutorial_back_button'),
                  onPressed: onBack,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.textSecondary,
                  ),
                  child: Text(l10n.tutorialBack),
                )
              else
                const SizedBox.shrink(),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < totalSteps; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 5),
                    Container(
                      width: i == stepIndex ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == stepIndex
                            ? colors.primary
                            : colors.highlightContainer,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ],
              ),
              ElevatedButton(
                key: const Key('tutorial_next_button'),
                onPressed: onNext,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(isLast ? l10n.tutorialDone : l10n.tutorialNext),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpotlightScrimPainter extends CustomPainter {
  const _SpotlightScrimPainter({
    required this.scrimColor,
    required this.ringColor,
    required this.targetRect,
    required this.borderRadius,
  });

  final Color scrimColor;
  final Color ringColor;
  final Rect? targetRect;
  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Offset.zero & size;
    final scrimPath = Path()..addRect(fullRect);

    final rect = targetRect;
    if (rect != null) {
      final rrect = RRect.fromRectAndRadius(
        rect,
        Radius.circular(borderRadius),
      );
      scrimPath
        ..addRRect(rrect)
        ..fillType = PathFillType.evenOdd;
      canvas.drawPath(scrimPath, Paint()..color = scrimColor);
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = ringColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    } else {
      canvas.drawPath(scrimPath, Paint()..color = scrimColor);
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightScrimPainter oldDelegate) {
    return oldDelegate.scrimColor != scrimColor ||
        oldDelegate.ringColor != ringColor ||
        oldDelegate.targetRect != targetRect ||
        oldDelegate.borderRadius != borderRadius;
  }
}

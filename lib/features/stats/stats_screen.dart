import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_image_cache.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/repositories/stats_repository.dart';
import '../../l10n/app_localizations.dart';

final statsSummaryProvider = FutureProvider.family<StatsSummary, int>((
  ref,
  months,
) {
  ref.watch(dataVersionProvider);
  return ref.watch(statsRepositoryProvider).computeStats(months: months);
});

class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key, this.isActive = true});

  final bool isActive;

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  int _selectedMonths = 6;
  StatsSummary? _cachedSummary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final AsyncValue<StatsSummary> statsAsync;
    if (widget.isActive) {
      statsAsync = ref.watch(statsSummaryProvider(12));
      final loaded = statsAsync.value;
      if (loaded != null) {
        _cachedSummary = loaded;
      }
    } else {
      statsAsync = _cachedSummary != null
          ? AsyncData<StatsSummary>(_cachedSummary!)
          : const AsyncLoading<StatsSummary>();
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          l10n.navStats,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: !widget.isActive && _cachedSummary == null
            ? const SizedBox.shrink()
            : statsAsync.when(
                loading: () => Center(
                  child: CircularProgressIndicator(color: colors.primary),
                ),
                error: (error, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.error_outline_rounded,
                          color: colors.textSecondary,
                          size: 36,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          error.toString(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: () =>
                              ref.invalidate(statsSummaryProvider(12)),
                          child: Text(l10n.actionRetry),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (summary) {
                  if (summary.isEmpty) {
                    return _EmptyStatsCard(message: l10n.statsNoData);
                  }
                  final visibleMonthlyCounts =
                      _selectedMonths == 12 ||
                              summary.monthlyCounts.length <= _selectedMonths
                          ? summary.monthlyCounts
                          : summary.monthlyCounts.sublist(
                              summary.monthlyCounts.length - _selectedMonths,
                            );
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 44),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _PeriodToggle(
                          selectedMonths: _selectedMonths,
                          label6M: l10n.statsMonths6,
                          label12M: l10n.statsMonths12,
                          onSelect: (months) {
                            if (_selectedMonths != months) {
                              setState(() => _selectedMonths = months);
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        _buildSummaryGrid(colors, l10n, summary),
                        const SizedBox(height: 16),
                        _buildMonthlyActivityCard(
                          context,
                          colors,
                          l10n,
                          visibleMonthlyCounts,
                        ),
                        const SizedBox(height: 16),
                        _buildStatusAndGenresCard(
                          context,
                          colors,
                          l10n,
                          summary,
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _buildSummaryGrid(
    ScenemaColors colors,
    AppLocalizations l10n,
    StatsSummary summary,
  ) {
    final avgLabel = summary.avgUserRating != null
        ? summary.avgUserRating!.toStringAsFixed(1)
        : '—';

    return Column(
      children: <Widget>[
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: _MetricCard(
                  icon: Icons.movie_outlined,
                  iconColor: colors.primary,
                  label: l10n.statsTotalWatched,
                  value: '${summary.totalWatched}',
                  subtitle: l10n.statsMovieSeriesSplit(
                    summary.watchedMovies,
                    summary.watchedSeries,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  icon: Icons.star_rounded,
                  iconColor: colors.ratingStar,
                  label: l10n.statsAverageRating,
                  value: avgLabel,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: _MetricCard(
                  icon: Icons.favorite_rounded,
                  iconColor: colors.danger,
                  label: l10n.statsTotalFavorites,
                  value: '${summary.totalFavorites}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  icon: Icons.rate_review_outlined,
                  iconColor: colors.textSecondary,
                  label: l10n.statsTotalWithNotes,
                  value: '${summary.totalWithNotes}',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatusAndGenresCard(
    BuildContext context,
    ScenemaColors colors,
    AppLocalizations l10n,
    StatsSummary summary,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final maxCount = summary.topTags.isEmpty
        ? 1
        : summary.topTags.map((tag) => tag.count).reduce(math.max);

    final donutWidget = _StatusDonut(
      colors: colors,
      l10n: l10n,
      summary: summary,
    );
    final legendWidget = Wrap(
      spacing: 12,
      runSpacing: 8,
      children: <Widget>[
        _LegendItem(
          color: colors.statusWatched,
          label: l10n.statusWatched,
          count: summary.countWatched,
        ),
        _LegendItem(
          color: colors.statusWatching,
          label: l10n.statusWatching,
          count: summary.countWatching,
        ),
        _LegendItem(
          color: colors.statusWantToWatch,
          label: l10n.statusWantToWatch,
          count: summary.countWantToWatch,
        ),
        _LegendItem(
          color: colors.statusUpcoming,
          label: l10n.statusUpcoming,
          count: summary.countUpcoming,
        ),
      ],
    );
    final topGenresWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.statsTopGenres,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        if (summary.topTagsFallbackToAll) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            l10n.statsTopGenresAllFallback,
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (summary.topTags.isEmpty)
          Text(
            l10n.statsNoTagsYet,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 13,
            ),
          )
        else
          Column(
            children: <Widget>[
              for (var i = 0; i < summary.topTags.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 10),
                _TagRankRow(
                  rank: i + 1,
                  stat: summary.topTags[i],
                  ratio: summary.topTags[i].count / maxCount,
                ),
              ],
            ],
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionCard(
          title: l10n.statsStatusDistribution,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final sideBySide =
                  constraints.maxWidth >= 420 && textScale < 1.35;
              if (sideBySide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    donutWidget,
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[legendWidget],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  donutWidget,
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: legendWidget,
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
          ),
          child: topGenresWidget,
        ),
      ],
    );
  }

  Widget _buildMonthlyActivityCard(
    BuildContext context,
    ScenemaColors colors,
    AppLocalizations l10n,
    List<MonthlyWatchCount> monthlyCounts,
  ) {
    final maxCount = monthlyCounts.isEmpty
        ? 0
        : monthlyCounts.map((m) => m.count).reduce(math.max);
    final interval = _computeYAxisInterval(maxCount);
    final maxY = maxCount == 0
        ? 1.0
        : ((maxCount + interval - 1) ~/ interval) * interval.toDouble();
    final localeName = Localizations.localeOf(context).languageCode;
    final barWidth = monthlyCounts.length <= 6 ? 20.0 : 12.0;

    return _SectionCard(
      title: l10n.statsMonthlyActivity,
      child: maxCount == 0
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: <Widget>[
                  Icon(
                    Icons.bar_chart_rounded,
                    color: colors.textSecondary,
                    size: 28,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.statsNoMonthlyData,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            )
          : SizedBox(
              height: 190,
              child: Padding(
                padding: const EdgeInsets.only(top: 10, right: 6),
                child: BarChart(
                  BarChartData(
                    minY: 0,
                    maxY: maxY,
                    alignment: BarChartAlignment.spaceAround,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: interval.toDouble(),
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: colors.border.withValues(alpha: 0.55),
                        strokeWidth: 1,
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => colors.elevatedSurface,
                        tooltipBorder: BorderSide(color: colors.border),
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          if (groupIndex < 0 ||
                              groupIndex >= monthlyCounts.length) {
                            return null;
                          }
                          final item = monthlyCounts[groupIndex];
                          return BarTooltipItem(
                            '${item.yearMonth}\n${item.count}',
                            TextStyle(
                              fontFamily: AppTheme.fontFamily,
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          );
                        },
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: interval.toDouble(),
                          getTitlesWidget: (value, meta) {
                            if (value != value.roundToDouble() ||
                                value < 0 ||
                                value > maxY) {
                              return const SizedBox.shrink();
                            }
                            return SideTitleWidget(
                              meta: meta,
                              space: 6,
                              child: Text(
                                '${value.toInt()}',
                                style: TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  color: colors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (index < 0 || index >= monthlyCounts.length) {
                              return const SizedBox.shrink();
                            }
                            final showLabel =
                                monthlyCounts.length <= 6 || index.isOdd;
                            if (!showLabel) {
                              return const SizedBox.shrink();
                            }
                            final ym = monthlyCounts[index].yearMonth;
                            return SideTitleWidget(
                              meta: meta,
                              space: 8,
                              child: Text(
                                _formatMonthShort(ym, localeName),
                                style: TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  color: colors.textSecondary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: <BarChartGroupData>[
                      for (var i = 0; i < monthlyCounts.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: <BarChartRodData>[
                            BarChartRodData(
                              toY: monthlyCounts[i].count.toDouble(),
                              width: barWidth,
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(6),
                              backDrawRodData: BackgroundBarChartRodData(
                                show: true,
                                toY: maxY,
                                color: colors.highlightContainer.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  static int _computeYAxisInterval(int maxCount) {
    if (maxCount <= 4) return 1;
    if (maxCount <= 10) return 2;
    return (maxCount / 4).ceil();
  }

  static String _formatMonthShort(String yearMonth, String localeName) {
    final parts = yearMonth.split('-');
    if (parts.length != 2) return yearMonth;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null || month < 1 || month > 12) {
      return yearMonth;
    }
    final date = DateTime(year, month, 1);
    try {
      return DateFormat.MMM(localeName).format(date);
    } catch (_) {
      return DateFormat.MMM('en').format(date);
    }
  }
}

class _PeriodToggle extends StatelessWidget {
  const _PeriodToggle({
    required this.selectedMonths,
    required this.label6M,
    required this.label12M,
    required this.onSelect,
  });

  final int selectedMonths;
  final String label6M;
  final String label12M;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.highlightContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _SegmentItem(
              label: label6M,
              selected: selectedMonths == 6,
              onTap: () => onSelect(6),
            ),
          ),
          Expanded(
            child: _SegmentItem(
              label: label12M,
              selected: selectedMonths == 12,
              onTap: () => onSelect(12),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentItem extends StatelessWidget {
  const _SegmentItem({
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
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected ? colors.onPrimary : colors.textPrimary,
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

class _StatusDonut extends StatelessWidget {
  const _StatusDonut({
    required this.colors,
    required this.l10n,
    required this.summary,
  });

  final ScenemaColors colors;
  final AppLocalizations l10n;
  final StatsSummary summary;

  @override
  Widget build(BuildContext context) {
    const size = 128.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          PieChart(
            PieChartData(
              startDegreeOffset: -90,
              sectionsSpace: 2,
              centerSpaceRadius: 42,
              sections: <PieChartSectionData>[
                PieChartSectionData(
                  value: summary.countWatched.toDouble(),
                  color: colors.statusWatched,
                  radius: 15,
                  showTitle: false,
                ),
                PieChartSectionData(
                  value: summary.countWatching.toDouble(),
                  color: colors.statusWatching,
                  radius: 15,
                  showTitle: false,
                ),
                PieChartSectionData(
                  value: summary.countWantToWatch.toDouble(),
                  color: colors.statusWantToWatch,
                  radius: 15,
                  showTitle: false,
                ),
                PieChartSectionData(
                  value: summary.countUpcoming.toDouble(),
                  color: colors.statusUpcoming,
                  radius: 15,
                  showTitle: false,
                ),
              ],
            ),
          ),
          SizedBox(
            width: 72,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '${summary.totalWatched}/${summary.totalEntries}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    l10n.statusWatched,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStatsCard extends StatelessWidget {
  const _EmptyStatsCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 44),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 112,
                height: 112,
                child: Image.asset(
                  'assets/images/mascots/lumi_star.png',
                  fit: BoxFit.contain,
                  cacheWidth: AppImageCache.posterCardWidth,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
              height: 1.1,
            ),
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    required this.count,
  });

  final Color color;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '$label ($count)',
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _TagRankRow extends StatelessWidget {
  const _TagRankRow({
    required this.rank,
    required this.stat,
    required this.ratio,
  });

  final int rank;
  final TagStat stat;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            SizedBox(
              width: 24,
              child: Text(
                '#$rank',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: colors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                stat.name,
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
            Text(
              '${stat.count}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: colors.highlightContainer.withValues(alpha: 0.5),
            color: colors.primary,
          ),
        ),
      ],
    );
  }
}

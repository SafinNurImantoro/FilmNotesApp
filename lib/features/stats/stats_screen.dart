import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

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
  static const Color _favoritesAccent = Color(0xFFFF6B81);

  int _selectedMonths = 6;
  StatsSummary? _cachedSummary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          l10n.navStats,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: !widget.isActive && _cachedSummary == null
            ? const SizedBox.shrink()
            : statsAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.textSecondary,
                    size: 36,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    error.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildSummaryGrid(l10n, summary),
                  const SizedBox(height: 16),
                  _buildStatusDistributionCard(l10n, summary),
                  const SizedBox(height: 16),
                  _buildTopTagsCard(l10n, summary),
                  const SizedBox(height: 16),
                  _buildMonthlyActivityCard(
                    context,
                    l10n,
                    visibleMonthlyCounts,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSummaryGrid(AppLocalizations l10n, StatsSummary summary) {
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
                  iconColor: AppColors.primary,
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
                  iconColor: AppColors.ratingStar,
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
                  iconColor: _favoritesAccent,
                  label: l10n.statsTotalFavorites,
                  value: '${summary.totalFavorites}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  icon: Icons.notes_rounded,
                  iconColor: AppColors.textSecondary,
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

  Widget _buildStatusDistributionCard(
    AppLocalizations l10n,
    StatsSummary summary,
  ) {
    return _SectionCard(
      title: l10n.statsStatusDistribution,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(
                children: <Widget>[
                  if (summary.countWatched > 0)
                    Expanded(
                      flex: summary.countWatched,
                      child: const ColoredBox(color: AppColors.statusWatched),
                    ),
                  if (summary.countWatching > 0)
                    Expanded(
                      flex: summary.countWatching,
                      child: const ColoredBox(color: AppColors.statusWatching),
                    ),
                  if (summary.countWantToWatch > 0)
                    Expanded(
                      flex: summary.countWantToWatch,
                      child: const ColoredBox(
                        color: AppColors.statusWantToWatch,
                      ),
                    ),
                  if (summary.countUpcoming > 0)
                    Expanded(
                      flex: summary.countUpcoming,
                      child: const ColoredBox(color: AppColors.statusUpcoming),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: <Widget>[
              _LegendItem(
                color: AppColors.statusWatched,
                label: l10n.statusWatched,
                count: summary.countWatched,
              ),
              _LegendItem(
                color: AppColors.statusWatching,
                label: l10n.statusWatching,
                count: summary.countWatching,
              ),
              _LegendItem(
                color: AppColors.statusWantToWatch,
                label: l10n.statusWantToWatch,
                count: summary.countWantToWatch,
              ),
              _LegendItem(
                color: AppColors.statusUpcoming,
                label: l10n.statusUpcoming,
                count: summary.countUpcoming,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopTagsCard(AppLocalizations l10n, StatsSummary summary) {
    final maxCount = summary.topTags.isEmpty
        ? 1
        : summary.topTags.map((tag) => tag.count).reduce(math.max);

    return _SectionCard(
      title: l10n.statsTopGenres,
      subtitle: summary.topTagsFallbackToAll
          ? l10n.statsTopGenresAllFallback
          : null,
      child: summary.topTags.isEmpty
          ? Text(
              l10n.statsNoTagsYet,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            )
          : Column(
              children: <Widget>[
                for (var i = 0; i < summary.topTags.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: 12),
                  _TagRankRow(
                    rank: i + 1,
                    stat: summary.topTags[i],
                    ratio: summary.topTags[i].count / maxCount,
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildMonthlyActivityCard(
    BuildContext context,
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
      trailing: Wrap(
        spacing: 6,
        children: <Widget>[
          ChoiceChip(
            label: Text(l10n.statsMonths6),
            selected: _selectedMonths == 6,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (_) {
              if (_selectedMonths != 6) {
                setState(() => _selectedMonths = 6);
              }
            },
          ),
          ChoiceChip(
            label: Text(l10n.statsMonths12),
            selected: _selectedMonths == 12,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (_) {
              if (_selectedMonths != 12) {
                setState(() => _selectedMonths = 12);
              }
            },
          ),
        ],
      ),
      child: maxCount == 0
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: <Widget>[
                  const Icon(
                    Icons.bar_chart_rounded,
                    color: AppColors.textSecondary,
                    size: 28,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.statsNoMonthlyData,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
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
                      getDrawingHorizontalLine: (_) => const FlLine(
                        color: AppColors.border,
                        strokeWidth: 1,
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => AppColors.elevatedSurface,
                        tooltipBorder:
                            const BorderSide(color: AppColors.border),
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          if (groupIndex < 0 ||
                              groupIndex >= monthlyCounts.length) {
                            return null;
                          }
                          final item = monthlyCounts[groupIndex];
                          return BarTooltipItem(
                            '${item.yearMonth}\n${item.count}',
                            const TextStyle(
                              fontFamily: AppTheme.fontFamily,
                              color: AppColors.textPrimary,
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
                                style: const TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  color: AppColors.textSecondary,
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
                                style: const TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  color: AppColors.textSecondary,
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
                              color: AppColors.primary,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6),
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

class _EmptyStatsCard extends StatelessWidget {
  const _EmptyStatsCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.elevatedSurface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  size: 30,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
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
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.1,
            ),
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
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
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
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
        Text(
          '$label ($count)',
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            SizedBox(
              width: 24,
              child: Text(
                '#$rank',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                stat.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${stat.count}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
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
            backgroundColor: AppColors.elevatedSurface,
            color: AppColors.primary,
          ),
        ),
      ],
    );
  }
}

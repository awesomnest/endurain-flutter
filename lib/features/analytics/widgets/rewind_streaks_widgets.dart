import 'dart:math' as math;

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Displays Calendar active days, streak KPIs, and a 12-month activity bar
/// strip for [selectedYear].
class RewindCalendarCard extends StatelessWidget {
  const RewindCalendarCard({
    super.key,
    required this.selectedYear,
    required this.data,
  });

  final int selectedYear;
  final CalendarData? data;

  @override
  Widget build(BuildContext context) {
    final calendar = data;
    if (calendar == null) {
      return AnalyticsCard(
        child: AdaptiveEmptyStateText(
          message: 'No calendar streak data available for $selectedYear.',
        ),
      );
    }

    final brand = BrandColors.of(context);
    final monthCounts = List<int>.filled(12, 0);
    CalendarDaySummary? topDay;
    for (final day in calendar.days) {
      final parts = day.date.split('-');
      if (parts.length >= 2) {
        final month = int.tryParse(parts[1]);
        if (month != null && month >= 1 && month <= 12) {
          monthCounts[month - 1] += day.activityCount;
        }
      }
      if (topDay == null || day.distanceM > topDay.distanceM) {
        topDay = day;
      }
    }
    final maxMonthCount = monthCounts.fold<int>(1, math.max);

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Calendar Streaks · ${calendar.year} '
            '(${formatSportLabel(calendar.sportCategory)})',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeItem,
              fontWeight: FontWeight.w700,
              color: analyticsTextColor(context),
            ),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Row(
            children: [
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Active Days',
                  value: '${calendar.activeDays}',
                  accentColor: brand.brand,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Longest Streak',
                  value: '${calendar.longestStreakDays}d',
                  accentColor: brand.goal,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Current Streak',
                  value: '${calendar.currentStreakDays}d',
                  accentColor: brand.effort,
                ),
              ),
            ],
          ),
          if (calendar.days.isNotEmpty) ...[
            const SizedBox(height: UIConstants.paddingMedium),
            _MonthlyBarStrip(
              monthCounts: monthCounts,
              maxMonthCount: maxMonthCount,
              brand: brand,
            ),
            if (topDay != null) ...[
              const SizedBox(height: UIConstants.paddingCompact),
              Text(
                'Top day ${topDay.date}: ${topDay.activityCount}x '
                '(${topDay.sports.map(formatSportLabel).join(', ')}) · '
                '${formatAnalyticsDistance(topDay.distanceM)} · '
                '${formatAnalyticsDuration(topDay.movingTimeS)} · '
                '+${formatAnalyticsElevation(topDay.elevationGainM)} · '
                '${topDay.stressScore.round()} TSS',
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  color: analyticsMutedColor(context),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Displays the athlete's Eddington number, next milestone gap, and histogram
/// progress bars.
class RewindEddingtonCard extends StatelessWidget {
  const RewindEddingtonCard({super.key, required this.data});

  final EddingtonData? data;

  @override
  Widget build(BuildContext context) {
    final eddington = data;
    if (eddington == null ||
        (eddington.totalActiveDays == 0 && eddington.histogram.isEmpty)) {
      return const AnalyticsCard(
        child: AdaptiveEmptyStateText(
          message: 'No Eddington distance history available yet.',
        ),
      );
    }

    final brand = BrandColors.of(context);
    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Eddington Number · ${formatSportLabel(eddington.sportCategory)}',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const TrainingMetricInfoButton(
                topic: TrainingMetricInfoTopic.eddingtonRewind,
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Row(
            children: [
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Eddington (E)',
                  value: 'E${eddington.eddingtonNumber}',
                  accentColor: brand.brand,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Next E${eddington.eddingtonNumber + 1}',
                  value: '${eddington.daysNeededForNext}d',
                  accentColor: brand.effort,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Active Days',
                  value: '${eddington.totalActiveDays}',
                  accentColor: brand.info,
                ),
              ),
            ],
          ),
          if (eddington.histogram.isNotEmpty) ...[
            const SizedBox(height: UIConstants.paddingMedium),
            for (var i = 0; i < eddington.histogram.length; i++) ...[
              _EddingtonBinRow(
                bin: eddington.histogram[i],
                isAchieved: eddington.histogram[i].daysNeeded == 0,
                brand: brand,
              ),
              if (i < eddington.histogram.length - 1)
                const SizedBox(height: UIConstants.paddingCompact),
            ],
          ],
        ],
      ),
    );
  }
}

class _MonthlyBarStrip extends StatelessWidget {
  const _MonthlyBarStrip({
    required this.monthCounts,
    required this.maxMonthCount,
    required this.brand,
  });

  final List<int> monthCounts;
  final int maxMonthCount;
  final BrandColors brand;

  @override
  Widget build(BuildContext context) {
    final muted = analyticsMutedColor(context);
    return SizedBox(
      height: 54,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var m = 0; m < 12; m++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: monthCounts[m] == 0
                              ? 0.08
                              : (monthCounts[m] / maxMonthCount).clamp(
                                  0.15,
                                  1.0,
                                ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: monthCounts[m] == 0
                                  ? brand.hairline
                                  : brand.brand,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatMonthShort(m + 1)[0],
                      style: TextStyle(fontSize: 10, color: muted),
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

class _EddingtonBinRow extends StatelessWidget {
  const _EddingtonBinRow({
    required this.bin,
    required this.isAchieved,
    required this.brand,
  });

  final EddingtonHistogramBin bin;
  final bool isAchieved;
  final BrandColors brand;

  @override
  Widget build(BuildContext context) {
    final target = math.max(1, bin.distanceKm);
    final fraction = (bin.daysCompleted / target).clamp(0.0, 1.0);
    final barColor = isAchieved ? brand.brand : brand.effort;
    final status = bin.daysNeeded > 0
        ? '${bin.daysCompleted}/$target d (+${bin.daysNeeded})'
        : '${bin.daysCompleted}/$target d';

    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            '${bin.distanceKm} km',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              fontWeight: FontWeight.w700,
              color: analyticsTextColor(context),
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
            child: SizedBox(
              height: 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: barColor.withValues(alpha: 0.16)),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fraction,
                    child: ColoredBox(color: barColor),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: UIConstants.paddingCompact),
        SizedBox(
          width: 96,
          child: Text(
            status,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
              color: analyticsMutedColor(context),
            ),
          ),
        ),
      ],
    );
  }
}

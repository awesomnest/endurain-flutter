import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/rewind_streaks_widgets.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Displays Year selector, Year-in-Review KPIs & sport breakdown, Calendar
/// streaks, and Eddington number + histogram bars.
class RewindPanelWidget extends StatelessWidget {
  const RewindPanelWidget({
    super.key,
    required this.selectedYear,
    required this.onYearChanged,
    required this.eddington,
    required this.calendar,
    required this.rewind,
    this.maxYear,
  });

  final int selectedYear;
  final ValueChanged<int> onYearChanged;
  final EddingtonData? eddington;
  final CalendarData? calendar;
  final RewindData? rewind;
  final int? maxYear;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final upperYear = maxYear ?? DateTime.now().year;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _YearSelectorCard(
          selectedYear: selectedYear,
          maxYear: upperYear,
          onYearChanged: onYearChanged,
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        _buildRewindCard(context, brand),
        const SizedBox(height: UIConstants.paddingMedium),
        RewindCalendarCard(selectedYear: selectedYear, data: calendar),
        const SizedBox(height: UIConstants.paddingMedium),
        RewindEddingtonCard(data: eddington),
      ],
    );
  }

  Widget _buildRewindCard(BuildContext context, BrandColors brand) {
    final data = rewind;
    if (data == null || data.totalActivities == 0) {
      return AnalyticsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Year in Review · $selectedYear',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
                const SizedBox(width: 4),
                const TrainingMetricInfoButton(
                  topic: TrainingMetricInfoTopic.eddingtonRewind,
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingSmall),
            AdaptiveEmptyStateText(
              message:
                  'No Year-in-Review activities recorded for $selectedYear.',
            ),
          ],
        ),
      );
    }

    final textColor = analyticsTextColor(context);
    final muted = analyticsMutedColor(context);
    final totalSportDistance = data.bySport.fold<double>(
      0,
      (sum, item) => sum + item.distanceM,
    );

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Year in Review · ${data.year}',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const TrainingMetricInfoButton(
                topic: TrainingMetricInfoTopic.eddingtonRewind,
              ),
              const Spacer(),
              if (data.mostActiveMonth != null)
                Text(
                  'Peak: ${formatMonthShort(data.mostActiveMonth!)}',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                    color: brand.brand,
                  ),
                ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Row(
            children: [
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Activities',
                  value: '${data.totalActivities}',
                  accentColor: brand.brand,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Distance',
                  value: formatAnalyticsDistance(data.totalDistanceM),
                  accentColor: brand.info,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Time',
                  value: formatAnalyticsDuration(data.totalMovingTimeS),
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Row(
            children: [
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Elevation',
                  value: formatAnalyticsElevation(data.totalElevationGainM),
                  accentColor: brand.goal,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Stress',
                  value: '${data.totalStressScore.round()} TSS',
                  accentColor: brand.effort,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Peak CTL',
                  value: data.peakCtl.toStringAsFixed(1),
                  accentColor: brand.hr,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Text(
            '${data.activeDays} active days · '
            '${data.longestStreakDays}d longest streak · '
            '${data.personalRecordsCount} PRs · '
            'E-Run ${data.eddingtonRunKm} / E-Ride ${data.eddingtonRideKm}',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              color: muted,
            ),
          ),
          if (data.longestDistanceActivity != null ||
              data.biggestClimbActivity != null ||
              data.hardestEffortActivity != null) ...[
            const SizedBox(height: UIConstants.paddingMedium),
            _SectionDivider(color: brand.hairline),
            const SizedBox(height: UIConstants.paddingCompact),
            Text(
              'Highlights',
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeBody,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            if (data.longestDistanceActivity != null)
              _HighlightRow(
                label: 'Longest',
                highlight: data.longestDistanceActivity!,
                formattedValue: formatAnalyticsDistance(
                  data.longestDistanceActivity!.value,
                ),
                accentColor: brand.info,
              ),
            if (data.biggestClimbActivity != null)
              _HighlightRow(
                label: 'Biggest Climb',
                highlight: data.biggestClimbActivity!,
                formattedValue: formatAnalyticsElevation(
                  data.biggestClimbActivity!.value,
                ),
                accentColor: brand.goal,
              ),
            if (data.hardestEffortActivity != null)
              _HighlightRow(
                label: 'Hardest Effort',
                highlight: data.hardestEffortActivity!,
                formattedValue:
                    '${data.hardestEffortActivity!.value.round()} TSS',
                accentColor: brand.hr,
              ),
          ],
          if (data.bySport.isNotEmpty) ...[
            const SizedBox(height: UIConstants.paddingMedium),
            _SectionDivider(color: brand.hairline),
            const SizedBox(height: UIConstants.paddingCompact),
            Text(
              'Sport Breakdown',
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeBody,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            for (var i = 0; i < data.bySport.length; i++) ...[
              _SportBreakdownRow(
                item: data.bySport[i],
                fraction: totalSportDistance > 0
                    ? (data.bySport[i].distanceM / totalSportDistance).clamp(
                        0.0,
                        1.0,
                      )
                    : (data.bySport[i].activityCount /
                              math.max(1, data.totalActivities))
                          .clamp(0.0, 1.0),
                barColor: _sportColor(data.bySport[i].sportCategory, brand),
              ),
              if (i < data.bySport.length - 1)
                const SizedBox(height: UIConstants.paddingCompact),
            ],
          ],
        ],
      ),
    );
  }

  static Color _sportColor(String sportCategory, BrandColors brand) {
    return switch (sportCategory) {
      'run' => brand.hr,
      'ride' => brand.brand,
      'swim' => brand.info,
      'walk' => brand.goal,
      _ => brand.effort,
    };
  }
}

class _YearSelectorCard extends StatelessWidget {
  const _YearSelectorCard({
    required this.selectedYear,
    required this.maxYear,
    required this.onYearChanged,
  });

  final int selectedYear;
  final int maxYear;
  final ValueChanged<int> onYearChanged;

  @override
  Widget build(BuildContext context) {
    return AnalyticsCard(
      padding: const EdgeInsets.symmetric(
        horizontal: UIConstants.paddingCompact,
        vertical: UIConstants.paddingSmall,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          AdaptiveButton(
            key: const ValueKey<String>('rewind-prev-year'),
            label: '${selectedYear - 1}',
            variant: AdaptiveButtonVariant.secondary,
            icon: const AdaptiveIcon(
              materialIcon: Icons.chevron_left,
              cupertinoIcon: CupertinoIcons.chevron_left,
              size: 18,
            ),
            onPressed: () => onYearChanged(selectedYear - 1),
          ),
          Text(
            '$selectedYear',
            key: const ValueKey<String>('rewind-selected-year'),
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeSection,
              fontWeight: FontWeight.w700,
              color: analyticsTextColor(context),
            ),
          ),
          AdaptiveButton(
            key: const ValueKey<String>('rewind-next-year'),
            label: '${selectedYear + 1}',
            variant: AdaptiveButtonVariant.secondary,
            icon: const AdaptiveIcon(
              materialIcon: Icons.chevron_right,
              cupertinoIcon: CupertinoIcons.chevron_right,
              size: 18,
            ),
            onPressed: selectedYear < maxYear
                ? () => onYearChanged(selectedYear + 1)
                : null,
          ),
        ],
      ),
    );
  }
}

class _HighlightRow extends StatelessWidget {
  const _HighlightRow({
    required this.label,
    required this.highlight,
    required this.formattedValue,
    required this.accentColor,
  });

  final String label;
  final RewindHighlight highlight;
  final String formattedValue;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: UIConstants.paddingSmall),
      child: Semantics(
        label: '$label ${highlight.activityId}',
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$label · ${formatSportLabel(highlight.sportCategory)} '
                '(${highlight.activityDate})',
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  color: analyticsMutedColor(context),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: UIConstants.paddingCompact),
            Text(
              formattedValue,
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeBody,
                fontWeight: FontWeight.w700,
                color: accentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SportBreakdownRow extends StatelessWidget {
  const _SportBreakdownRow({
    required this.item,
    required this.fraction,
    required this.barColor,
  });

  final RewindSportBreakdown item;
  final double fraction;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${formatSportLabel(item.sportCategory)} · '
                '${item.activityCount}x',
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeBody,
                  fontWeight: FontWeight.w600,
                  color: analyticsTextColor(context),
                ),
              ),
            ),
            Text(
              '${formatAnalyticsDistance(item.distanceM)} · '
              '${formatAnalyticsDuration(item.movingTimeS)}',
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
                color: analyticsTextColor(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '+${formatAnalyticsElevation(item.elevationGainM)} · '
          '${item.stressScore.round()} TSS',
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            color: analyticsMutedColor(context),
          ),
        ),
        const SizedBox(height: UIConstants.paddingSmall),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
          child: SizedBox(
            height: 8,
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
      ],
    );
  }
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: color),
      child: const SizedBox(height: 1, width: double.infinity),
    );
  }
}

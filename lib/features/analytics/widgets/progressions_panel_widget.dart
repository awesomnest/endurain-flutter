import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/progressions_chart_widget.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Displays touch-scrubbable multi-year cumulative progression curves across
/// all 8 metrics alongside all-time Personal Records / Best Efforts.
class ProgressionsPanelWidget extends StatelessWidget {
  const ProgressionsPanelWidget({
    super.key,
    required this.progressions,
    required this.bestEfforts,
    required this.selectedMetric,
    required this.onMetricChanged,
  });

  final YearProgressionsData? progressions;
  final BestEffortsData? bestEfforts;
  final AnalyticsProgressionMetric selectedMetric;
  final ValueChanged<AnalyticsProgressionMetric> onMetricChanged;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final seriesPalette = <Color>[
      brand.brand,
      brand.info,
      brand.effort,
      brand.hr,
      brand.goal,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricChipRow(selected: selectedMetric, onChanged: onMetricChanged),
        const SizedBox(height: UIConstants.paddingMedium),
        ProgressionsChartWidget(data: progressions, palette: seriesPalette),
        const SizedBox(height: UIConstants.paddingMedium),
        _buildBestEffortsCard(context, brand),
      ],
    );
  }

  Widget _buildBestEffortsCard(BuildContext context, BrandColors brand) {
    final data = bestEfforts;
    if (data == null || data.records.isEmpty) {
      return AnalyticsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Personal Records',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
                const SizedBox(width: 4),
                const TrainingMetricInfoButton(
                  topic: TrainingMetricInfoTopic.bestEfforts,
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingSmall),
            const AdaptiveEmptyStateText(
              message: 'No personal records recorded for this sport filter.',
            ),
          ],
        ),
      );
    }

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Personal Records · ${formatSportLabel(data.sportCategory)}',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const TrainingMetricInfoButton(
                topic: TrainingMetricInfoTopic.bestEfforts,
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          for (var i = 0; i < data.records.length; i++) ...[
            _BestEffortRow(record: data.records[i], brand: brand),
            if (i < data.records.length - 1)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: UIConstants.paddingCompact,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: brand.hairline),
                  child: const SizedBox(height: 1, width: double.infinity),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _MetricChipRow extends StatelessWidget {
  const _MetricChipRow({required this.selected, required this.onChanged});

  final AnalyticsProgressionMetric selected;
  final ValueChanged<AnalyticsProgressionMetric> onChanged;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final metric in AnalyticsProgressionMetric.values) ...[
            Padding(
              padding: const EdgeInsets.only(right: UIConstants.paddingCompact),
              child: ChoiceChip(
                key: ValueKey<String>(
                  'progression-metric-${metric.apiValue}',
                ),
                label: Text(formatProgressionMetricLabel(metric)),
                selected: metric == selected,
                selectedColor: brand.brand.withValues(alpha: 0.18),
                onSelected: (_) => onChanged(metric),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BestEffortRow extends StatelessWidget {
  const _BestEffortRow({required this.record, required this.brand});

  final BestEffortRecord record;
  final BrandColors brand;

  @override
  Widget build(BuildContext context) {
    final best = record.best;
    final primaryMetric = best.averagePower != null
        ? '${best.averagePower!.round()} W'
        : formatAnalyticsDuration(best.elapsedSeconds);
    final secondaryDetails = <String>[
      formatSportLabel(record.sportCategory),
      if (best.distanceM > 0) formatAnalyticsDistance(best.distanceM),
      formatAnalyticsDate(best.achievedAt),
      if (record.history.length > 1) '${record.history.length} efforts',
    ].join(' · ');

    return Semantics(
      label:
          '${formatEffortKey(record.effortKey)} ${best.effortKey} '
          '${best.sportCategory} ${best.activityId}',
      child: Row(
        key: ValueKey<String>('best-effort-${best.id}'),
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatEffortKey(record.effortKey),
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeBody,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  secondaryDetails,
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeCaption,
                    color: analyticsMutedColor(context),
                  ),
                ),
              ],
            ),
          ),
          Text(
            primaryMetric,
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeItem,
              fontWeight: FontWeight.w700,
              color: brand.goal,
            ),
          ),
        ],
      ),
    );
  }
}

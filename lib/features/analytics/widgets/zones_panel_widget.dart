import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Displays HR, Power, or Pace training zone time distribution with horizontal
/// proportional progress bars.
class ZonesPanelWidget extends StatelessWidget {
  const ZonesPanelWidget({
    super.key,
    required this.data,
    required this.selectedMetric,
    required this.onMetricChanged,
  });

  final ZoneDistributionData? data;
  final AnalyticsZoneMetric selectedMetric;
  final ValueChanged<AnalyticsZoneMetric> onMetricChanged;

  static const Map<AnalyticsZoneMetric, String> _metricLabels =
      <AnalyticsZoneMetric, String>{
        AnalyticsZoneMetric.hr: 'HR',
        AnalyticsZoneMetric.power: 'Power',
        AnalyticsZoneMetric.pace: 'Pace',
      };

  static TrainingMetricInfoTopic _infoTopicFor(AnalyticsZoneMetric metric) {
    return switch (metric) {
      AnalyticsZoneMetric.hr => TrainingMetricInfoTopic.hrZones,
      AnalyticsZoneMetric.power => TrainingMetricInfoTopic.powerZones,
      AnalyticsZoneMetric.pace => TrainingMetricInfoTopic.paceZones,
    };
  }

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final distribution = data;
    final infoTopic = _infoTopicFor(selectedMetric);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptiveSegmentedControl<AnalyticsZoneMetric>(
          labels: _metricLabels,
          selected: selectedMetric,
          onChanged: onMetricChanged,
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        if (distribution == null ||
            distribution.zones.isEmpty ||
            distribution.totalSeconds <= 0)
          AnalyticsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      '${_metricLabels[selectedMetric]} Zones',
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeItem,
                        fontWeight: FontWeight.w700,
                        color: analyticsTextColor(context),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TrainingMetricInfoButton(topic: infoTopic),
                  ],
                ),
                const SizedBox(height: UIConstants.paddingSmall),
                const AdaptiveEmptyStateText(
                  message:
                      'No zone distribution data recorded for this metric.',
                ),
              ],
            ),
          )
        else
          AnalyticsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${_metricLabels[distribution.metric]} Zones · '
                        '${formatSportLabel(distribution.sportCategory)}',
                        style: TextStyle(
                          fontSize: AppThemeTokens.fontSizeItem,
                          fontWeight: FontWeight.w700,
                          color: analyticsTextColor(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TrainingMetricInfoButton(
                      topic: _infoTopicFor(distribution.metric),
                    ),
                    const Spacer(),
                    Text(
                      '${distribution.days}d · '
                      '${formatAnalyticsDuration(distribution.totalSeconds)}',
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeCaption,
                        color: analyticsMutedColor(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                for (var i = 0; i < distribution.zones.length; i++) ...[
                  _ZoneBarRow(
                    bucket: distribution.zones[i],
                    metric: distribution.metric,
                    barColor: _zoneColor(
                      distribution.zones[i].zone,
                      distribution.zones.length,
                      brand,
                    ),
                  ),
                  if (i < distribution.zones.length - 1)
                    const SizedBox(height: UIConstants.paddingMedium),
                ],
              ],
            ),
          ),
      ],
    );
  }

  static Color _zoneColor(int zone, int totalZones, BrandColors brand) {
    final ratio = totalZones <= 1 ? 0.5 : (zone - 1) / (totalZones - 1);
    if (ratio < 0.25) return brand.info;
    if (ratio < 0.5) return brand.brand;
    if (ratio < 0.7) return brand.goal;
    if (ratio < 0.85) return brand.effort;
    return brand.hr;
  }
}

class _ZoneBarRow extends StatelessWidget {
  const _ZoneBarRow({
    required this.bucket,
    required this.metric,
    required this.barColor,
  });

  final ZoneDistributionBucket bucket;
  final AnalyticsZoneMetric metric;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final textColor = analyticsTextColor(context);
    final mutedColor = analyticsMutedColor(context);
    final fraction = (bucket.percentage / 100.0).clamp(0.0, 1.0);
    final rangeText = _formatBounds(bucket.minValue, bucket.maxValue, metric);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Z${bucket.zone} · ${bucket.label}',
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeBody,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: UIConstants.paddingCompact),
            Text(
              '${formatAnalyticsDuration(bucket.seconds)} '
              '(${bucket.percentage.toStringAsFixed(1)}%)',
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
        if (rangeText != null) ...[
          const SizedBox(height: 2),
          Text(
            rangeText,
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              color: mutedColor,
            ),
          ),
        ],
        const SizedBox(height: UIConstants.paddingSmall),
        ClipRRect(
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
      ],
    );
  }

  static String? _formatBounds(
    double? minValue,
    double? maxValue,
    AnalyticsZoneMetric metric,
  ) {
    if (minValue == null && maxValue == null) return null;

    String fmt(double v) => switch (metric) {
      AnalyticsZoneMetric.hr => '${v.round()} bpm',
      AnalyticsZoneMetric.power => '${v.round()} W',
      AnalyticsZoneMetric.pace => formatAnalyticsPace(v),
    };

    if (minValue != null && maxValue != null) {
      return '${fmt(minValue)} – ${fmt(maxValue)}';
    }
    if (minValue != null) {
      return '≥ ${fmt(minValue)}';
    }
    return '< ${fmt(maxValue!)}';
  }
}

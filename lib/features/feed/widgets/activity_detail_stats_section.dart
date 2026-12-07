import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/activity_elevate_card.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:material_ui/material_ui.dart';

/// Full activity metrics grid and Elevate Training Load / Zone distribution
/// cards for `ServerActivityDetailScreen`.
class ActivityDetailStatsSection extends StatelessWidget {
  const ActivityDetailStatsSection({
    super.key,
    required this.activity,
    this.analytics,
    this.measurementSystem,
  });

  final ServerActivitySummary activity;
  final ServerActivityAnalytics? analytics;
  final MeasurementSystem? measurementSystem;

  @override
  Widget build(BuildContext context) {
    final system = measurementSystem ?? feedMeasurementSystemOf(context);
    final brand = BrandColors.of(context);
    final metrics = _buildMetrics(system, brand);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (metrics.isNotEmpty) _MetricsGridCard(metrics: metrics),
        if (analytics != null) ...[
          const SizedBox(height: UIConstants.paddingMedium),
          ActivityElevateCard(analytics: analytics!),
        ],
      ],
    );
  }

  List<_DetailMetric> _buildMetrics(
    MeasurementSystem system,
    BrandColors brand,
  ) {
    final sport = presentFeedSport(activity.activityType);
    final cadUnit = sport.isRunning ? 'spm' : 'rpm';
    final items = <_DetailMetric>[];

    if (activity.distance > 0) {
      items.add(
        _DetailMetric(
          label: 'Distance',
          value: formatFeedDistance(activity.distance, system),
        ),
      );
    }
    if (activity.totalTimerTime != null && activity.totalTimerTime! > 0) {
      items.add(
        _DetailMetric(
          label: 'Moving Time',
          value: formatFeedDuration(activity.totalTimerTime!),
        ),
      );
    }
    if (activity.totalElapsedTime != null &&
        activity.totalElapsedTime! > 0 &&
        (activity.totalTimerTime == null ||
            (activity.totalElapsedTime! - activity.totalTimerTime!).abs() >=
                10)) {
      items.add(
        _DetailMetric(
          label: 'Elapsed Time',
          value: formatFeedDuration(activity.totalElapsedTime!),
        ),
      );
    }
    if (!activity.hideElevation &&
        activity.elevationGain != null &&
        activity.elevationGain! > 0) {
      items.add(
        _DetailMetric(
          label: 'Elevation Gain',
          value: formatFeedElevation(activity.elevationGain!, system),
        ),
      );
    }
    if (!activity.hideElevation &&
        activity.elevationLoss != null &&
        activity.elevationLoss! > 0) {
      items.add(
        _DetailMetric(
          label: 'Elevation Loss',
          value: formatFeedElevation(activity.elevationLoss!, system),
        ),
      );
    }

    final primarySpeedOrPace = formatPrimarySpeedOrPace(activity, system);
    if (primarySpeedOrPace != null) {
      items.add(
        _DetailMetric(
          label: sport.isPacePrimary && !activity.hidePace
              ? 'Avg Pace'
              : 'Avg Speed',
          value: primarySpeedOrPace,
          accent: brand.info,
        ),
      );
    }
    if (!activity.hideSpeed &&
        activity.maxSpeed != null &&
        activity.maxSpeed! > 0) {
      items.add(
        _DetailMetric(
          label: 'Max Speed',
          value: formatFeedSpeed(activity.maxSpeed!, system),
        ),
      );
    }
    if (!activity.hideHr &&
        activity.averageHr != null &&
        activity.averageHr! > 0) {
      items.add(
        _DetailMetric(
          label: 'Avg Heart Rate',
          value: '${activity.averageHr} bpm',
          accent: brand.hr,
        ),
      );
    }
    if (!activity.hideHr && activity.maxHr != null && activity.maxHr! > 0) {
      items.add(
        _DetailMetric(
          label: 'Max Heart Rate',
          value: '${activity.maxHr} bpm',
          accent: brand.hr,
        ),
      );
    }
    if (!activity.hidePower &&
        activity.averagePower != null &&
        activity.averagePower! > 0) {
      items.add(
        _DetailMetric(
          label: 'Avg Power',
          value: '${activity.averagePower} W',
          accent: brand.effort,
        ),
      );
    }
    if (!activity.hidePower &&
        activity.normalizedPower != null &&
        activity.normalizedPower! > 0) {
      items.add(
        _DetailMetric(
          label: 'Normalized Power',
          value: '${activity.normalizedPower} W',
          accent: brand.effort,
        ),
      );
    }
    if (!activity.hidePower &&
        activity.maxPower != null &&
        activity.maxPower! > 0) {
      items.add(
        _DetailMetric(label: 'Max Power', value: '${activity.maxPower} W'),
      );
    }
    if (!activity.hideCadence &&
        activity.averageCad != null &&
        activity.averageCad! > 0) {
      items.add(
        _DetailMetric(
          label: 'Avg Cadence',
          value: '${activity.averageCad} $cadUnit',
        ),
      );
    }
    if (!activity.hideCadence &&
        activity.maxCad != null &&
        activity.maxCad! > 0) {
      items.add(
        _DetailMetric(
          label: 'Max Cadence',
          value: '${activity.maxCad} $cadUnit',
        ),
      );
    }
    if (activity.calories != null && activity.calories! > 0) {
      items.add(
        _DetailMetric(label: 'Calories', value: '${activity.calories} kcal'),
      );
    }
    if (activity.workoutFeeling != null) {
      items.add(
        _DetailMetric(
          label: 'Feeling',
          value: _formatFeeling(activity.workoutFeeling!),
        ),
      );
    }
    if (activity.workoutRpe != null) {
      final rpe = activity.workoutRpe! / 10.0;
      items.add(
        _DetailMetric(
          label: 'Perceived Effort',
          value: '${rpe.toStringAsFixed(rpe % 1 == 0 ? 0 : 1)} / 10',
        ),
      );
    }

    return items;
  }

  static String _formatFeeling(int feeling) {
    if (feeling >= 80) return 'Strong ($feeling%)';
    if (feeling >= 60) return 'Good ($feeling%)';
    if (feeling >= 40) return 'Normal ($feeling%)';
    if (feeling >= 20) return 'Tired ($feeling%)';
    return 'Weak ($feeling%)';
  }
}

class _DetailMetric {
  const _DetailMetric({required this.label, required this.value, this.accent});

  final String label;
  final String value;
  final Color? accent;
}

class _MetricsGridCard extends StatelessWidget {
  const _MetricsGridCard({required this.metrics});

  final List<_DetailMetric> metrics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);

    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingStandard),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        border: Border.all(color: brand.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Activity Metrics',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 460 ? 3 : 2;
              const spacing = UIConstants.paddingMedium;
              final itemWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: UIConstants.paddingMedium,
                children: [
                  for (final metric in metrics)
                    SizedBox(
                      width: itemWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            metric.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            metric.value,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color:
                                  metric.accent ?? theme.colorScheme.onSurface,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/activity_stream_painter.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:material_ui/material_ui.dart';

/// Min / Avg / Max summary statistics for one telemetry stream.
@immutable
class StreamMetricStats {
  const StreamMetricStats({
    required this.min,
    required this.avg,
    required this.max,
  });

  final double min;
  final double avg;
  final double max;
}

String streamMetricLabel(ActivityStreamMetric metric) {
  return switch (metric) {
    ActivityStreamMetric.elevation => 'Elevation',
    ActivityStreamMetric.heartRate => 'Heart Rate',
    ActivityStreamMetric.power => 'Power',
    ActivityStreamMetric.speed => 'Speed',
    ActivityStreamMetric.pace => 'Pace',
    ActivityStreamMetric.cadence => 'Cadence',
    ActivityStreamMetric.temperature => 'Temp',
  };
}

Color streamMetricColor(ActivityStreamMetric metric, BrandColors brand) {
  return switch (metric) {
    ActivityStreamMetric.elevation => brand.brand,
    ActivityStreamMetric.heartRate => brand.hr,
    ActivityStreamMetric.power => brand.effort,
    ActivityStreamMetric.speed => brand.info,
    ActivityStreamMetric.pace => brand.info,
    ActivityStreamMetric.cadence => brand.accent,
    ActivityStreamMetric.temperature => brand.goal,
  };
}

String formatStreamAxisTick(
  ActivityStreamMetric metric,
  double value,
  MeasurementSystem system,
) {
  return switch (metric) {
    ActivityStreamMetric.elevation =>
      system == MeasurementSystem.imperial
          ? '${UnitConversions.metersToFeet(value).round()}ft'
          : '${value.round()}m',
    ActivityStreamMetric.heartRate => '${value.round()}',
    ActivityStreamMetric.power => '${value.round()}W',
    ActivityStreamMetric.speed =>
      system == MeasurementSystem.imperial
          ? (value * 3600.0 / UnitConversions.metersPerMile).toStringAsFixed(0)
          : (value * 3.6).toStringAsFixed(0),
    ActivityStreamMetric.pace => _formatCompactPace(value, system),
    ActivityStreamMetric.cadence => '${value.round()}',
    ActivityStreamMetric.temperature =>
      system == MeasurementSystem.imperial
          ? '${(value * 9 / 5 + 32).round()}°'
          : '${value.round()}°',
  };
}

String _formatCompactPace(double spm, MeasurementSystem system) {
  if (!spm.isFinite || spm <= 0) {
    return '—';
  }
  final unitMeters = system == MeasurementSystem.imperial
      ? UnitConversions.metersPerMile
      : UnitConversions.metersPerKilometer;
  final totalSecs = (spm * unitMeters).round();
  if (totalSecs <= 0 || totalSecs > 36000) {
    return '—';
  }
  final m = totalSecs ~/ 60;
  final s = (totalSecs % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

String formatStreamMetricValue(
  ActivityStreamMetric metric,
  double value,
  MeasurementSystem system,
) {
  return switch (metric) {
    ActivityStreamMetric.elevation => formatFeedElevation(value, system),
    ActivityStreamMetric.heartRate => '${value.round()} bpm',
    ActivityStreamMetric.power => '${value.round()} W',
    ActivityStreamMetric.speed => formatFeedSpeed(value, system),
    ActivityStreamMetric.pace => formatFeedPace(value, system),
    ActivityStreamMetric.cadence => '${value.round()} rpm',
    ActivityStreamMetric.temperature =>
      system == MeasurementSystem.imperial
          ? '${(value * 9 / 5 + 32).toStringAsFixed(1)} °F'
          : '${value.toStringAsFixed(1)} °C',
  };
}

/// Compact Time | Distance segmented toggle for `ActivityStreamChart`.
class StreamXAxisModeToggle extends StatelessWidget {
  const StreamXAxisModeToggle({
    super.key,
    required this.mode,
    required this.distanceAvailable,
    required this.onChanged,
  });

  final StreamXAxisMode mode;
  final bool distanceAvailable;
  final ValueChanged<StreamXAxisMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: brand.hairline),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TogglePill(
            label: 'Time',
            selected: mode == StreamXAxisMode.time,
            enabled: true,
            onTap: () => onChanged(StreamXAxisMode.time),
          ),
          _TogglePill(
            label: 'Distance',
            selected: mode == StreamXAxisMode.distance,
            enabled: distanceAvailable,
            onTap: distanceAvailable
                ? () => onChanged(StreamXAxisMode.distance)
                : null,
          ),
        ],
      ),
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? brand.brand : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? theme.colorScheme.onPrimary
                : enabled
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}

/// Multi-select telemetry metric pill chip with color indicator and check mark.
class StreamMetricChip extends StatelessWidget {
  const StreamMetricChip({
    super.key,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return Material(
      color: selected ? accent.withValues(alpha: 0.16) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: selected ? accent : brand.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected ? accent : theme.colorScheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 4),
                Icon(Icons.check_rounded, size: 14, color: accent),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact Min / Avg / Max summary rows for all overlaid telemetry series.
class StreamMultiSeriesLegend extends StatelessWidget {
  const StreamMultiSeriesLegend({
    super.key,
    required this.series,
    required this.statsByMetric,
    required this.system,
  });

  final List<ChartSeriesData> series;
  final Map<ActivityStreamMetric, StreamMetricStats> statsByMetric;
  final MeasurementSystem system;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < series.length; i++) ...[
          Builder(
            builder: (context) {
              final item = series[i];
              final stats = statsByMetric[item.metric];
              if (stats == null) {
                return const SizedBox.shrink();
              }
              return Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: item.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${streamMetricLabel(item.metric)} · '
                      'Min ${formatStreamMetricValue(item.metric, stats.min, system)} · '
                      'Avg ${formatStreamMetricValue(item.metric, stats.avg, system)} · '
                      'Max ${formatStreamMetricValue(item.metric, stats.max, system)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          if (i < series.length - 1) const SizedBox(height: 4),
        ],
      ],
    );
  }
}

/// Live readout pills showing the scrubbed X coordinate and every overlaid
/// metric's exact value at [fraction].
class StreamMultiScrubReadout extends StatelessWidget {
  const StreamMultiScrubReadout({
    super.key,
    required this.xLabel,
    required this.series,
    required this.fraction,
    required this.system,
  });

  final String xLabel;
  final List<ChartSeriesData> series;
  final double fraction;
  final MeasurementSystem system;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            xLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
        for (final item in series)
          if (item.samples.isNotEmpty)
            Builder(
              builder: (context) {
                final idx = item.samples.length == 1
                    ? 0
                    : (fraction * (item.samples.length - 1)).round().clamp(
                        0,
                        item.samples.length - 1,
                      );
                final valText = formatStreamMetricValue(
                  item.metric,
                  item.samples[idx].value,
                  system,
                );
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: item.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: item.color.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    valText,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: item.color,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                );
              },
            ),
      ],
    );
  }
}

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/activity_stream_painter.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive zero-dependency `CustomPainter` telemetry chart supporting
/// metric switching, Min/Avg/Max summary, and touch scrubbing.
class ActivityStreamChart extends StatefulWidget {
  const ActivityStreamChart({
    super.key,
    required this.streams,
    required this.selectedMetric,
    required this.onSelectMetric,
    this.measurementSystem,
  });

  final ServerActivityStreams streams;
  final ActivityStreamMetric? selectedMetric;
  final ValueChanged<ActivityStreamMetric> onSelectMetric;
  final MeasurementSystem? measurementSystem;

  @override
  State<ActivityStreamChart> createState() => _ActivityStreamChartState();
}

class _ActivityStreamChartState extends State<ActivityStreamChart> {
  int? _scrubIndex;

  @override
  void didUpdateWidget(covariant ActivityStreamChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMetric != widget.selectedMetric ||
        oldWidget.streams != widget.streams) {
      _scrubIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.streams.availableMetrics;
    if (available.isEmpty) {
      return const SizedBox.shrink();
    }

    final metric =
        (widget.selectedMetric != null &&
            available.contains(widget.selectedMetric))
        ? widget.selectedMetric!
        : available.first;

    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final system = widget.measurementSystem ?? feedMeasurementSystemOf(context);
    final rawSamples = widget.streams.samplesFor(metric);
    final samples = _downsample(rawSamples, maxPoints: 240);
    final accent = _metricColor(metric, brand);
    final stats = _computeStats(metric, rawSamples);
    final activeSample =
        _scrubIndex != null &&
            _scrubIndex! >= 0 &&
            _scrubIndex! < samples.length
        ? samples[_scrubIndex!]
        : null;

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
          Row(
            children: [
              Expanded(
                child: Text(
                  'Telemetry Streams',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (activeSample != null)
                _ScrubBadge(
                  valueText: _formatMetricValue(
                    metric,
                    activeSample.value,
                    system,
                  ),
                  timeText: activeSample.elapsedSeconds != null
                      ? formatFeedDuration(activeSample.elapsedSeconds!)
                      : '#${activeSample.index + 1}',
                  accent: accent,
                ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in available) ...[
                  _MetricChip(
                    label: _metricLabel(item),
                    selected: item == metric,
                    accent: _metricColor(item, brand),
                    onTap: () => widget.onSelectMetric(item),
                  ),
                  const SizedBox(width: UIConstants.paddingCompact),
                ],
              ],
            ),
          ),
          if (stats != null) ...[
            const SizedBox(height: UIConstants.paddingMedium),
            Row(
              children: [
                _SummaryStat(
                  label: 'Min',
                  value: _formatMetricValue(metric, stats.min, system),
                ),
                const SizedBox(width: UIConstants.paddingStandard),
                _SummaryStat(
                  label: 'Avg',
                  value: _formatMetricValue(metric, stats.avg, system),
                  accent: accent,
                ),
                const SizedBox(width: UIConstants.paddingStandard),
                _SummaryStat(
                  label: 'Max',
                  value: _formatMetricValue(metric, stats.max, system),
                ),
              ],
            ),
          ],
          const SizedBox(height: UIConstants.paddingMedium),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              void updateScrub(double dx) {
                if (samples.length < 2 || width <= 0) {
                  return;
                }
                final fraction = (dx / width).clamp(0.0, 1.0);
                final index = (fraction * (samples.length - 1)).round();
                if (index != _scrubIndex) {
                  setState(() => _scrubIndex = index);
                }
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) => updateScrub(details.localPosition.dx),
                onHorizontalDragDown: (details) =>
                    updateScrub(details.localPosition.dx),
                onHorizontalDragUpdate: (details) =>
                    updateScrub(details.localPosition.dx),
                onHorizontalDragEnd: (_) => setState(() => _scrubIndex = null),
                onHorizontalDragCancel: () =>
                    setState(() => _scrubIndex = null),
                child: SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: ActivityStreamAreaPainter(
                      samples: samples,
                      color: accent,
                      gridColor: brand.hairline,
                      scrubIndex: _scrubIndex,
                      invertY: metric == ActivityStreamMetric.pace,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Text(
            'Touch or drag chart to inspect values',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: AppThemeTokens.fontSizeCaption,
            ),
          ),
        ],
      ),
    );
  }

  static String _metricLabel(ActivityStreamMetric metric) {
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

  static Color _metricColor(ActivityStreamMetric metric, BrandColors brand) {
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

  static String _formatMetricValue(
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

  static _StreamStats? _computeStats(
    ActivityStreamMetric metric,
    List<StreamSample> samples,
  ) {
    final values = <double>[
      for (final sample in samples)
        if (metric != ActivityStreamMetric.pace || sample.value > 0)
          sample.value,
    ];
    if (values.isEmpty) {
      return null;
    }
    var min = values.first;
    var max = values.first;
    var sum = 0.0;
    for (final v in values) {
      if (v < min) min = v;
      if (v > max) max = v;
      sum += v;
    }
    return _StreamStats(min: min, avg: sum / values.length, max: max);
  }

  static List<StreamSample> _downsample(
    List<StreamSample> samples, {
    required int maxPoints,
  }) {
    if (samples.length <= maxPoints) {
      return samples;
    }
    final step = (samples.length - 1) / (maxPoints - 1);
    return <StreamSample>[
      for (var i = 0; i < maxPoints; i++) samples[(i * step).round()],
    ];
  }
}

class _StreamStats {
  const _StreamStats({required this.min, required this.avg, required this.max});

  final double min;
  final double avg;
  final double max;
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? accent : theme.colorScheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.label, required this.value, this.accent});

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: accent ?? theme.colorScheme.onSurface,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ScrubBadge extends StatelessWidget {
  const _ScrubBadge({
    required this.valueText,
    required this.timeText,
    required this.accent,
  });

  final String valueText;
  final String timeText;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Text(
        '$valueText · $timeText',
        style: theme.textTheme.labelSmall?.copyWith(
          color: accent,
          fontWeight: FontWeight.w700,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

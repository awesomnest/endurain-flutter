import 'dart:math' as math;

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/activity_stream_chart_controls.dart';
import 'package:endurain/features/feed/widgets/activity_stream_painter.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive zero-dependency `CustomPainter` telemetry chart supporting
/// up to 3 overlaid metrics simultaneously, Time/Distance X-axis switching,
/// X/Y axis ticks, Min/Avg/Max legends, and unified multi-metric scrubbing.
class ActivityStreamChart extends StatefulWidget {
  const ActivityStreamChart({
    super.key,
    required this.streams,
    required this.selectedMetrics,
    required this.onToggleMetric,
    required this.xAxisMode,
    required this.onXAxisModeChanged,
    this.totalDistanceMeters,
    this.measurementSystem,
  });

  final ServerActivityStreams streams;
  final List<ActivityStreamMetric> selectedMetrics;
  final ValueChanged<ActivityStreamMetric> onToggleMetric;
  final StreamXAxisMode xAxisMode;
  final ValueChanged<StreamXAxisMode> onXAxisModeChanged;
  final double? totalDistanceMeters;
  final MeasurementSystem? measurementSystem;

  @override
  State<ActivityStreamChart> createState() => _ActivityStreamChartState();
}

class _ActivityStreamChartState extends State<ActivityStreamChart> {
  double? _scrubFraction;

  @override
  void didUpdateWidget(covariant ActivityStreamChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streams != widget.streams ||
        oldWidget.xAxisMode != widget.xAxisMode) {
      _scrubFraction = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.streams.availableMetrics;
    if (available.isEmpty) {
      return const SizedBox.shrink();
    }

    final activeMetrics = <ActivityStreamMetric>[
      for (final m in widget.selectedMetrics)
        if (available.contains(m)) m,
    ];
    if (activeMetrics.isEmpty) {
      activeMetrics.add(available.first);
    }

    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final system = widget.measurementSystem ?? feedMeasurementSystemOf(context);

    final distanceAvailable = _hasDistanceDomain();
    final effectiveXMode =
        widget.xAxisMode == StreamXAxisMode.distance && distanceAvailable
        ? StreamXAxisMode.distance
        : StreamXAxisMode.time;

    final builtSeries = <ChartSeriesData>[];
    final statsByMetric = <ActivityStreamMetric, StreamMetricStats>{};
    for (final metric in activeMetrics) {
      final raw = widget.streams.samplesFor(metric);
      final stats = _computeStats(metric, raw);
      if (stats == null) {
        continue;
      }
      final rawXValues = effectiveXMode == StreamXAxisMode.distance
          ? computeCumulativeDistances(
              mapPoints: widget.streams.mapPoints,
              speedSamples: widget.streams.speed,
              sampleCount: raw.length,
              totalDistanceMeters: widget.totalDistanceMeters,
            )
          : _computeTimeXValues(raw);
      final effectiveRawX = rawXValues.length == raw.length
          ? rawXValues
          : _computeTimeXValues(raw);
      final downsampled = _downsamplePairs(raw, effectiveRawX, maxPoints: 240);
      statsByMetric[metric] = stats;
      final filled =
          metric == ActivityStreamMetric.elevation || activeMetrics.length == 1;
      builtSeries.add(
        ChartSeriesData(
          metric: metric,
          samples: downsampled.samples,
          xValues: downsampled.xValues,
          color: streamMetricColor(metric, brand),
          minVal: stats.min,
          maxVal: stats.max,
          invertY: metric == ActivityStreamMetric.pace,
          filledArea: filled,
          formatAxisTick: (v) => formatStreamAxisTick(metric, v, system),
        ),
      );
    }

    if (builtSeries.isEmpty) {
      return const SizedBox.shrink();
    }

    final primary = builtSeries.first;
    final hasTimestamps = primary.samples.any((s) => s.elapsedSeconds != null);
    var xMin = primary.xValues.first;
    var xMax = primary.xValues.last;
    for (final item in builtSeries.skip(1)) {
      if (item.xValues.isEmpty) continue;
      xMin = math.min(xMin, item.xValues.first);
      xMax = math.max(xMax, item.xValues.last);
    }

    final xTicks = _buildXTickLabels(
      mode: effectiveXMode,
      xMin: xMin,
      xMax: xMax,
      hasTimestamps: hasTimestamps,
      system: system,
    );
    final scrubTargetX = _scrubFraction == null
        ? null
        : xMin + _scrubFraction!.clamp(0.0, 1.0) * (xMax - xMin);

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Telemetry Streams',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap metrics to overlay (up to 3)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: AppThemeTokens.fontSizeCaption,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StreamXAxisModeToggle(
                mode: widget.xAxisMode,
                distanceAvailable: distanceAvailable,
                onChanged: widget.onXAxisModeChanged,
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in available) ...[
                  StreamMetricChip(
                    label: streamMetricLabel(item),
                    selected: activeMetrics.contains(item),
                    accent: streamMetricColor(item, brand),
                    onTap: () => widget.onToggleMetric(item),
                  ),
                  const SizedBox(width: UIConstants.paddingCompact),
                ],
              ],
            ),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          if (scrubTargetX != null)
            StreamMultiScrubReadout(
              xLabel: _formatScrubX(
                targetX: scrubTargetX,
                mode: effectiveXMode,
                primary: primary,
                hasTimestamps: hasTimestamps,
                system: system,
              ),
              series: builtSeries,
              targetX: scrubTargetX,
              system: system,
            )
          else
            StreamMultiSeriesLegend(
              series: builtSeries,
              statsByMetric: statsByMetric,
              system: system,
            ),
          const SizedBox(height: UIConstants.paddingMedium),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              const leftAxis = ActivityStreamAreaPainter.leftAxisWidth;
              final rightAxis = ActivityStreamAreaPainter.rightAxisWidthFor(
                builtSeries.length,
              );
              final plotWidth = (width - leftAxis - rightAxis).clamp(
                1.0,
                double.infinity,
              );

              void updateScrub(double dx) {
                if (primary.samples.length < 2 || width <= 0) {
                  return;
                }
                final fraction = ((dx - leftAxis) / plotWidth).clamp(0.0, 1.0);
                if (_scrubFraction == null ||
                    (fraction - _scrubFraction!).abs() > 1e-4) {
                  setState(() => _scrubFraction = fraction);
                }
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) => updateScrub(details.localPosition.dx),
                onHorizontalDragDown: (details) =>
                    updateScrub(details.localPosition.dx),
                onHorizontalDragUpdate: (details) =>
                    updateScrub(details.localPosition.dx),
                onHorizontalDragEnd: (_) =>
                    setState(() => _scrubFraction = null),
                onHorizontalDragCancel: () =>
                    setState(() => _scrubFraction = null),
                child: SizedBox(
                  height: 204,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: ActivityStreamAreaPainter(
                      series: builtSeries,
                      xMin: xMin,
                      xMax: xMax,
                      gridColor: brand.hairline,
                      axisTextColor: theme.colorScheme.onSurfaceVariant,
                      xTickLabels: xTicks,
                      scrubFraction: _scrubFraction,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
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

  bool _hasDistanceDomain() {
    if (widget.streams.mapPoints.length >= 2) return true;
    if (widget.streams.speed.length >= 2) return true;
    final total = widget.totalDistanceMeters;
    return total != null && total.isFinite && total > 0;
  }

  static List<double> _computeTimeXValues(List<StreamSample> samples) {
    if (samples.isEmpty) {
      return const <double>[];
    }
    final hasElapsed = samples.any((s) => s.elapsedSeconds != null);
    if (!hasElapsed) {
      return <double>[for (var i = 0; i < samples.length; i++) i.toDouble()];
    }
    final result = <double>[];
    var last = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final elapsed = samples[i].elapsedSeconds;
      final value = elapsed != null && elapsed.isFinite
          ? math.max(last, elapsed)
          : (i == 0 ? 0.0 : last + 1.0);
      last = value;
      result.add(value);
    }
    return result;
  }

  static List<String> _buildXTickLabels({
    required StreamXAxisMode mode,
    required double xMin,
    required double xMax,
    required bool hasTimestamps,
    required MeasurementSystem system,
  }) {
    final xRange = xMax - xMin;
    final labels = <String>[];
    for (var i = 0; i <= 4; i++) {
      final tickX = xMin + (i / 4.0) * xRange;
      if (mode == StreamXAxisMode.distance) {
        labels.add(_formatDistanceTick(tickX, system, isLast: i == 4));
      } else if (hasTimestamps) {
        labels.add(formatFeedDuration(tickX));
      } else {
        labels.add('#${tickX.round() + 1}');
      }
    }
    return labels;
  }

  static String _formatDistanceTick(
    double meters,
    MeasurementSystem system, {
    required bool isLast,
  }) {
    final unit = system == MeasurementSystem.imperial ? 'mi' : 'km';
    final value = system == MeasurementSystem.imperial
        ? UnitConversions.metersToMiles(meters)
        : UnitConversions.metersToKilometers(meters);
    final numText = value == 0
        ? '0'
        : value >= 10
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
    return isLast ? '$numText $unit' : numText;
  }

  static String _formatScrubX({
    required double targetX,
    required StreamXAxisMode mode,
    required ChartSeriesData primary,
    required bool hasTimestamps,
    required MeasurementSystem system,
  }) {
    if (mode == StreamXAxisMode.distance) {
      return formatFeedDistance(targetX, system);
    }
    if (hasTimestamps) {
      return formatFeedDuration(targetX);
    }
    final idx = primary.nearestIndexForX(targetX);
    return '#${primary.samples[idx].index + 1}';
  }

  static StreamMetricStats? _computeStats(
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
    return StreamMetricStats(min: min, avg: sum / values.length, max: max);
  }

  static ({List<StreamSample> samples, List<double> xValues}) _downsamplePairs(
    List<StreamSample> samples,
    List<double> xValues, {
    required int maxPoints,
  }) {
    if (samples.length <= maxPoints) {
      return (samples: samples, xValues: xValues);
    }
    final step = (samples.length - 1) / (maxPoints - 1);
    final sampled = <StreamSample>[];
    final sampledX = <double>[];
    for (var i = 0; i < maxPoints; i++) {
      final idx = (i * step).round();
      sampled.add(samples[idx]);
      sampledX.add(xValues[idx]);
    }
    return (samples: sampled, xValues: sampledX);
  }
}

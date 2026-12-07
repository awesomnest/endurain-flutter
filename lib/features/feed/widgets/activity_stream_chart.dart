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

    final builtSeries = <ChartSeriesData>[];
    final statsByMetric = <ActivityStreamMetric, StreamMetricStats>{};
    for (final metric in activeMetrics) {
      final raw = widget.streams.samplesFor(metric);
      final samples = _downsample(raw, maxPoints: 240);
      final stats = _computeStats(metric, raw);
      if (stats == null) {
        continue;
      }
      statsByMetric[metric] = stats;
      final filled =
          metric == ActivityStreamMetric.elevation || activeMetrics.length == 1;
      builtSeries.add(
        ChartSeriesData(
          metric: metric,
          samples: samples,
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

    final primarySamples = builtSeries.first.samples;
    final distances = computeCumulativeDistances(
      mapPoints: widget.streams.mapPoints,
      speedSamples: widget.streams.speed,
      sampleCount: primarySamples.length,
      totalDistanceMeters: widget.totalDistanceMeters,
    );
    final effectiveXMode =
        widget.xAxisMode == StreamXAxisMode.distance && distances.isNotEmpty
        ? StreamXAxisMode.distance
        : StreamXAxisMode.time;
    final xTicks = _buildXTickLabels(
      mode: effectiveXMode,
      samples: primarySamples,
      distances: distances,
      system: system,
    );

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
                distanceAvailable: distances.isNotEmpty,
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
          if (_scrubFraction != null)
            StreamMultiScrubReadout(
              xLabel: _formatScrubX(
                fraction: _scrubFraction!,
                mode: effectiveXMode,
                samples: primarySamples,
                distances: distances,
                system: system,
              ),
              series: builtSeries,
              fraction: _scrubFraction!,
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
                if (primarySamples.length < 2 || width <= 0) {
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

  static List<String> _buildXTickLabels({
    required StreamXAxisMode mode,
    required List<StreamSample> samples,
    required List<double> distances,
    required MeasurementSystem system,
  }) {
    if (samples.isEmpty) {
      return const <String>[];
    }
    final labels = <String>[];
    for (var i = 0; i <= 4; i++) {
      final frac = i / 4.0;
      if (mode == StreamXAxisMode.distance && distances.isNotEmpty) {
        final idx = (frac * (distances.length - 1)).round().clamp(
          0,
          distances.length - 1,
        );
        labels.add(_formatDistanceTick(distances[idx], system, isLast: i == 4));
      } else {
        final idx = (frac * (samples.length - 1)).round().clamp(
          0,
          samples.length - 1,
        );
        final elapsed = samples[idx].elapsedSeconds;
        labels.add(
          elapsed != null
              ? formatFeedDuration(elapsed)
              : '#${samples[idx].index + 1}',
        );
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
    required double fraction,
    required StreamXAxisMode mode,
    required List<StreamSample> samples,
    required List<double> distances,
    required MeasurementSystem system,
  }) {
    if (mode == StreamXAxisMode.distance && distances.isNotEmpty) {
      final idx = (fraction * (distances.length - 1)).round().clamp(
        0,
        distances.length - 1,
      );
      return formatFeedDistance(distances[idx], system);
    }
    final idx = (fraction * (samples.length - 1)).round().clamp(
      0,
      samples.length - 1,
    );
    final elapsed = samples[idx].elapsedSeconds;
    return elapsed != null
        ? formatFeedDuration(elapsed)
        : '#${samples[idx].index + 1}';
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

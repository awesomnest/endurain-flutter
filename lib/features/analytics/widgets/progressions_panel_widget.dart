import 'dart:math' as math;

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Displays multi-year cumulative progression curves alongside all-time
/// Personal Records / Best Efforts.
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

  static const Map<AnalyticsProgressionMetric, String> _metricLabels =
      <AnalyticsProgressionMetric, String>{
        AnalyticsProgressionMetric.distance: 'Distance',
        AnalyticsProgressionMetric.time: 'Time',
        AnalyticsProgressionMetric.elevation: 'Climb',
        AnalyticsProgressionMetric.count: 'Count',
        AnalyticsProgressionMetric.stress: 'Stress',
      };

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
        _MetricChipRow(
          selected: selectedMetric,
          labels: _metricLabels,
          onChanged: onMetricChanged,
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        _buildProgressionsCard(context, brand, seriesPalette),
        const SizedBox(height: UIConstants.paddingMedium),
        _buildBestEffortsCard(context, brand),
      ],
    );
  }

  Widget _buildProgressionsCard(
    BuildContext context,
    BrandColors brand,
    List<Color> palette,
  ) {
    final data = progressions;
    if (data == null || data.years.isEmpty) {
      return AnalyticsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Year Progressions',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
                const SizedBox(width: 4),
                const TrainingMetricInfoButton(
                  topic: TrainingMetricInfoTopic.progressions,
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingSmall),
            const AdaptiveEmptyStateText(
              message: 'No yearly progression data available yet.',
            ),
          ],
        ),
      );
    }

    final muted = analyticsMutedColor(context);
    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Year Progressions · ${_metricLabels[data.metric]} '
                  '(${formatSportLabel(data.sportCategory)})',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const TrainingMetricInfoButton(
                topic: TrainingMetricInfoTopic.progressions,
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Wrap(
            spacing: UIConstants.paddingMedium,
            runSpacing: UIConstants.paddingSmall,
            children: [
              for (var i = 0; i < data.years.length; i++)
                _YearLegendItem(
                  year: data.years[i].year,
                  totalLabel: _formatMetricValue(
                    data.metric,
                    data.years[i].totalValue,
                  ),
                  color: palette[i % palette.length],
                ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          SizedBox(
            height: 190,
            child: CustomPaint(
              painter: _YearProgressionsPainter(
                series: data.years,
                palette: palette,
                gridColor: brand.hairline,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final month in const ['Jan', 'Apr', 'Jul', 'Oct', 'Dec'])
                Text(
                  month,
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeCaption,
                    color: muted,
                  ),
                ),
            ],
          ),
        ],
      ),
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

  static String _formatMetricValue(
    AnalyticsProgressionMetric metric,
    double value,
  ) {
    return switch (metric) {
      AnalyticsProgressionMetric.distance => formatAnalyticsDistance(value),
      AnalyticsProgressionMetric.time => formatAnalyticsDuration(value),
      AnalyticsProgressionMetric.elevation => formatAnalyticsElevation(value),
      AnalyticsProgressionMetric.count => '${value.round()}',
      AnalyticsProgressionMetric.stress => '${value.round()} TSS',
    };
  }
}

class _MetricChipRow extends StatelessWidget {
  const _MetricChipRow({
    required this.selected,
    required this.labels,
    required this.onChanged,
  });

  final AnalyticsProgressionMetric selected;
  final Map<AnalyticsProgressionMetric, String> labels;
  final ValueChanged<AnalyticsProgressionMetric> onChanged;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in labels.entries) ...[
            Padding(
              padding: const EdgeInsets.only(right: UIConstants.paddingCompact),
              child: ChoiceChip(
                label: Text(entry.value),
                selected: entry.key == selected,
                selectedColor: brand.brand.withValues(alpha: 0.18),
                onSelected: (_) => onChanged(entry.key),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _YearLegendItem extends StatelessWidget {
  const _YearLegendItem({
    required this.year,
    required this.totalLabel,
    required this.color,
  });

  final int year;
  final String totalLabel;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$year ($totalLabel)',
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
            color: analyticsTextColor(context),
          ),
        ),
      ],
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

class _YearProgressionsPainter extends CustomPainter {
  _YearProgressionsPainter({
    required this.series,
    required this.palette,
    required this.gridColor,
  });

  final List<YearProgressionSeries> series;
  final List<Color> palette;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.isEmpty || size.width <= 0 || size.height <= 0) return;

    var maxValue = 1.0;
    for (final yearSeries in series) {
      for (final pt in yearSeries.points) {
        maxValue = math.max(maxValue, pt.cumulativeValue);
      }
    }

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var step = 0; step <= 4; step++) {
      final y = (size.height / 4) * step;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    double xFor(int dayOfYear) =>
        ((dayOfYear - 1).clamp(0, 365) / 365.0) * size.width;
    double yFor(double value) =>
        size.height - (value / (maxValue * 1.05)) * size.height;

    for (var i = 0; i < series.length; i++) {
      final points = series[i].points;
      if (points.isEmpty) continue;
      final color = palette[i % palette.length];
      final paint = Paint()
        ..color = color
        ..strokeWidth = i == series.length - 1 ? 2.6 : 1.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      if (points.length == 1) {
        canvas.drawCircle(
          Offset(
            xFor(points.first.dayOfYear),
            yFor(points.first.cumulativeValue),
          ),
          3.5,
          Paint()..color = color,
        );
        continue;
      }

      final path = Path();
      for (var j = 0; j < points.length; j++) {
        final x = xFor(points[j].dayOfYear);
        final y = yFor(points[j].cumulativeValue);
        if (j == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _YearProgressionsPainter oldDelegate) {
    return oldDelegate.series != series || oldDelegate.gridColor != gridColor;
  }
}

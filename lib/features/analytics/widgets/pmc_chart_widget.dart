import 'dart:math' as math;

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/pmc_chart_controls.dart';
import 'package:endurain/features/analytics/widgets/pmc_chart_painter.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Performance Management Chart (CTL / ATL / TSB) panel with KPI summary,
/// Elevate Form Zone badge, `30d | 90d | 180d | 1y | All` window selector,
/// interactive touch/drag scrubbing, and contextual metric explanation.
class PmcChartWidget extends StatefulWidget {
  const PmcChartWidget({
    super.key,
    required this.data,
    required this.selectedDays,
    required this.onDaysChanged,
  });

  final FitnessTrendData? data;
  final int selectedDays;
  final ValueChanged<int> onDaysChanged;

  static const Map<int, String> windowLabels = <int, String>{
    30: '30d',
    90: '90d',
    180: '180d',
    365: '1y',
    0: 'All',
  };

  @override
  State<PmcChartWidget> createState() => _PmcChartWidgetState();
}

class _PmcChartWidgetState extends State<PmcChartWidget> {
  int? _scrubIndex;
  bool _isDragging = false;

  @override
  void didUpdateWidget(covariant PmcChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data ||
        oldWidget.selectedDays != widget.selectedDays) {
      _scrubIndex = null;
      _isDragging = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final trend = widget.data;
    final activeDays =
        PmcChartWidget.windowLabels.containsKey(widget.selectedDays)
        ? widget.selectedDays
        : 180;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PmcWindowSelectorRow(
          labels: PmcChartWidget.windowLabels,
          selectedDays: activeDays,
          onChanged: widget.onDaysChanged,
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        if (trend == null || trend.points.isEmpty)
          AnalyticsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Fitness & Form',
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeItem,
                        fontWeight: FontWeight.w700,
                        color: analyticsTextColor(context),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const TrainingMetricInfoButton(
                      topic: TrainingMetricInfoTopic.fitnessPmc,
                    ),
                  ],
                ),
                const SizedBox(height: UIConstants.paddingSmall),
                const AdaptiveEmptyStateText(
                  message:
                      'No fitness trend data available for this selection.',
                ),
              ],
            ),
          )
        else ...[
          _buildKpiCard(context, trend, brand),
          const SizedBox(height: UIConstants.paddingMedium),
          _buildChartCard(context, trend, brand),
        ],
      ],
    );
  }

  Widget _buildKpiCard(
    BuildContext context,
    FitnessTrendData trend,
    BrandColors brand,
  ) {
    final zoneColor = pmcFormZoneColor(trend.currentFormZone, brand);
    final peakStress = trend.points.fold<double>(
      0,
      (maxVal, p) => math.max(maxVal, p.stressScore),
    );
    final activeDays = trend.points.where((p) => p.stressScore > 0).length;

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Fitness & Form · ${formatSportLabel(trend.sportCategory)}',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const TrainingMetricInfoButton(
                topic: TrainingMetricInfoTopic.fitnessPmc,
              ),
              const Spacer(),
              PmcFormZoneBadge(zone: trend.currentFormZone, color: zoneColor),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Row(
            children: [
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Fitness (CTL)',
                  value: trend.currentCtl.toStringAsFixed(1),
                  accentColor: brand.info,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Fatigue (ATL)',
                  value: trend.currentAtl.toStringAsFixed(1),
                  accentColor: brand.hr,
                ),
              ),
              Expanded(
                child: AnalyticsKpiTile(
                  label: 'Form (TSB)',
                  value: formatPmcSigned(trend.currentTsb),
                  accentColor: zoneColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Text(
            '$activeDays active days · Peak daily stress ${peakStress.toStringAsFixed(0)} · '
            'Latest ${trend.points.last.date} (${pmcFormZoneLabel(trend.points.last.formZone)})',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              color: analyticsMutedColor(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard(
    BuildContext context,
    FitnessTrendData trend,
    BrandColors brand,
  ) {
    final muted = analyticsMutedColor(context);
    final points = trend.points;
    final scrubbed = _scrubIndex != null && _scrubIndex! < points.length
        ? points[_scrubIndex!]
        : null;

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (scrubbed != null)
            PmcScrubReadout(point: scrubbed, brand: brand)
          else
            Wrap(
              spacing: UIConstants.paddingMedium,
              runSpacing: UIConstants.paddingSmall,
              children: [
                PmcLegendDot(label: 'CTL (Left)', color: brand.info),
                PmcLegendDot(label: 'ATL (Left)', color: brand.hr),
                PmcLegendDot(label: 'TSB (Right)', color: brand.effort),
              ],
            ),
          const SizedBox(height: UIConstants.paddingMedium),
          LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, 212);
              final plotRect = PmcChartPainter.computePlotRect(size);

              int indexForDx(double dx) {
                if (points.length <= 1) return 0;
                final frac = ((dx - plotRect.left) / plotRect.width).clamp(
                  0.0,
                  1.0,
                );
                return (frac * (points.length - 1)).round().clamp(
                  0,
                  points.length - 1,
                );
              }

              void setScrub(double dx, {bool toggleIfSame = false}) {
                final next = indexForDx(dx);
                if (toggleIfSame && _scrubIndex == next) {
                  setState(() => _scrubIndex = null);
                  return;
                }
                if (_scrubIndex != next) {
                  setState(() => _scrubIndex = next);
                }
              }

              return GestureDetector(
                key: const ValueKey<String>('pmc-chart-gesture-area'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) =>
                    setScrub(d.localPosition.dx, toggleIfSame: true),
                onHorizontalDragStart: (d) {
                  _isDragging = true;
                  setScrub(d.localPosition.dx);
                },
                onHorizontalDragUpdate: (d) => setScrub(d.localPosition.dx),
                onHorizontalDragEnd: (_) {
                  _isDragging = false;
                  setState(() => _scrubIndex = null);
                },
                onHorizontalDragCancel: () {
                  if (_isDragging) {
                    _isDragging = false;
                    setState(() => _scrubIndex = null);
                  }
                },
                child: SizedBox(
                  height: 212,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: PmcChartPainter(
                      points: points,
                      ctlColor: brand.info,
                      atlColor: brand.hr,
                      tsbColor: brand.effort,
                      gridColor: brand.hairline,
                      axisTextColor: muted,
                      scrubIndex: _scrubIndex,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Text(
            scrubbed == null
                ? '${trend.startDate} – ${trend.endDate} · Touch or drag to inspect'
                : 'Tap again or release drag to return to latest values',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Performance Management Chart (CTL / ATL / TSB) panel with KPI summary,
/// Elevate Form Zone badge, and trailing timeframe selector.
class PmcChartWidget extends StatelessWidget {
  const PmcChartWidget({
    super.key,
    required this.data,
    required this.selectedDays,
    required this.onDaysChanged,
  });

  final FitnessTrendData? data;
  final int selectedDays;
  final ValueChanged<int> onDaysChanged;

  static const Map<int, String> _windowLabels = <int, String>{
    90: '90d',
    180: '180d',
    365: '365d',
  };

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final trend = data;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptiveSegmentedControl<int>(
          labels: _windowLabels,
          selected: _windowLabels.containsKey(selectedDays)
              ? selectedDays
              : 180,
          onChanged: onDaysChanged,
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        if (trend == null || trend.points.isEmpty)
          const AnalyticsCard(
            child: AdaptiveEmptyStateText(
              message: 'No fitness trend data available for this selection.',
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
    final zoneColor = _formZoneColor(trend.currentFormZone, brand);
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
              Expanded(
                child: Text(
                  'Fitness & Form · ${formatSportLabel(trend.sportCategory)}',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
              ),
              _FormZoneBadge(zone: trend.currentFormZone, color: zoneColor),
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
                  value: _formatSigned(trend.currentTsb),
                  accentColor: zoneColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Text(
            '$activeDays active days · Peak daily stress ${peakStress.toStringAsFixed(0)} · '
            'Latest ${trend.points.last.date} (${_formZoneLabel(trend.points.last.formZone)})',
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
    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: UIConstants.paddingMedium,
            runSpacing: UIConstants.paddingSmall,
            children: [
              _LegendDot(label: 'CTL', color: brand.info),
              _LegendDot(label: 'ATL', color: brand.hr),
              _LegendDot(label: 'TSB', color: brand.effort),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          SizedBox(
            height: 200,
            child: CustomPaint(
              painter: _PmcChartPainter(
                points: trend.points,
                ctlColor: brand.info,
                atlColor: brand.hr,
                tsbColor: brand.effort,
                gridColor: brand.hairline,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                trend.startDate,
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  color: muted,
                ),
              ),
              Text(
                trend.endDate,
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

  static String _formatSigned(double value) {
    final prefix = value > 0 ? '+' : '';
    return '$prefix${value.toStringAsFixed(1)}';
  }

  static Color _formZoneColor(AnalyticsFormZone zone, BrandColors brand) {
    return switch (zone) {
      AnalyticsFormZone.overload => brand.hr,
      AnalyticsFormZone.optimal => brand.brand,
      AnalyticsFormZone.neutral => brand.info,
      AnalyticsFormZone.fresh => brand.goal,
      AnalyticsFormZone.transition => brand.effort,
    };
  }

  static String _formZoneLabel(AnalyticsFormZone zone) {
    return switch (zone) {
      AnalyticsFormZone.overload => 'Overload',
      AnalyticsFormZone.optimal => 'Optimal',
      AnalyticsFormZone.neutral => 'Neutral',
      AnalyticsFormZone.fresh => 'Fresh',
      AnalyticsFormZone.transition => 'Transition',
    };
  }
}

class _FormZoneBadge extends StatelessWidget {
  const _FormZoneBadge({required this.zone, required this.color});

  final AnalyticsFormZone zone;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: UIConstants.paddingCompact,
          vertical: UIConstants.paddingSmall,
        ),
        child: Text(
          PmcChartWidget._formZoneLabel(zone),
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.label, required this.color});

  final String label;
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
          label,
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
            color: analyticsMutedColor(context),
          ),
        ),
      ],
    );
  }
}

class _PmcChartPainter extends CustomPainter {
  _PmcChartPainter({
    required this.points,
    required this.ctlColor,
    required this.atlColor,
    required this.tsbColor,
    required this.gridColor,
  });

  final List<FitnessTrendPoint> points;
  final Color ctlColor;
  final Color atlColor;
  final Color tsbColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width <= 0 || size.height <= 0) return;

    var minVal = 0.0;
    var maxVal = 10.0;
    for (final p in points) {
      minVal = math.min(minVal, math.min(p.tsb, math.min(p.ctl, p.atl)));
      maxVal = math.max(maxVal, math.max(p.tsb, math.max(p.ctl, p.atl)));
    }
    final padding = (maxVal - minVal) * 0.1 + 1.0;
    minVal -= padding;
    maxVal += padding;
    final range = (maxVal - minVal).abs() < 1e-6 ? 1.0 : maxVal - minVal;

    double yFor(double v) => size.height - ((v - minVal) / range) * size.height;
    double xFor(int index) {
      if (points.length == 1) return size.width / 2;
      return (index / (points.length - 1)) * size.width;
    }

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var step = 0; step <= 4; step++) {
      final y = (size.height / 4) * step;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final zeroY = yFor(0).clamp(0.0, size.height);
    final zeroPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.4)
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), zeroPaint);

    _drawTsbArea(canvas, xFor, yFor, zeroY);
    _drawLine(canvas, (p) => p.tsb, tsbColor, 1.5, xFor, yFor);
    _drawLine(canvas, (p) => p.atl, atlColor, 2.0, xFor, yFor);
    _drawLine(canvas, (p) => p.ctl, ctlColor, 2.5, xFor, yFor);
  }

  void _drawTsbArea(
    Canvas canvas,
    double Function(int) xFor,
    double Function(double) yFor,
    double zeroY,
  ) {
    if (points.length < 2) return;
    final path = Path()..moveTo(xFor(0), zeroY);
    for (var i = 0; i < points.length; i++) {
      path.lineTo(xFor(i), yFor(points[i].tsb));
    }
    path
      ..lineTo(xFor(points.length - 1), zeroY)
      ..close();
    canvas.drawPath(path, Paint()..color = tsbColor.withValues(alpha: 0.14));
  }

  void _drawLine(
    Canvas canvas,
    double Function(FitnessTrendPoint) selector,
    Color color,
    double strokeWidth,
    double Function(int) xFor,
    double Function(double) yFor,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (points.length == 1) {
      canvas.drawCircle(
        Offset(xFor(0), yFor(selector(points.first))),
        strokeWidth * 1.5,
        Paint()..color = color,
      );
      return;
    }

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = xFor(i);
      final y = yFor(selector(points[i]));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PmcChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.ctlColor != ctlColor ||
        oldDelegate.atlColor != atlColor ||
        oldDelegate.tsbColor != tsbColor ||
        oldDelegate.gridColor != gridColor;
  }
}

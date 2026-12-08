import 'dart:math' as math;

import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:material_ui/material_ui.dart';

/// Returns the step-interpolated cumulative value for [series] on [dayOfYear].
///
/// Cumulative series start at `0` on January 1 before the year's first activity
/// and hold the most recent cumulative total on or before [dayOfYear].
double interpolateProgressionValue(
  YearProgressionSeries series,
  int dayOfYear,
) {
  var latest = 0.0;
  for (final pt in series.points) {
    if (pt.dayOfYear <= dayOfYear) {
      latest = pt.cumulativeValue;
    } else {
      break;
    }
  }
  return latest;
}

/// CustomPainter for multi-year cumulative progression curves with left Y-axis
/// labels, calendar month X-axis ticks (`Jan`, `Mar`, `May`, `Jul`, `Sep`,
/// `Nov`), and an interactive vertical scrub crosshair with step-interpolated
/// per-year dots.
class ProgressionsChartPainter extends CustomPainter {
  const ProgressionsChartPainter({
    required this.series,
    required this.colors,
    required this.metric,
    required this.gridColor,
    required this.axisTextColor,
    this.scrubDayOfYear,
  });

  static const double leftAxisWidth = 48.0;
  static const double rightPad = 10.0;
  static const double topPad = 10.0;
  static const double bottomAxisHeight = 22.0;

  static const List<(int dayOfYear, String label)> _monthTicks =
      <(int, String)>[
        (1, 'Jan'),
        (60, 'Mar'),
        (121, 'May'),
        (182, 'Jul'),
        (244, 'Sep'),
        (305, 'Nov'),
      ];

  final List<YearProgressionSeries> series;
  final List<Color> colors;
  final AnalyticsProgressionMetric metric;
  final Color gridColor;
  final Color axisTextColor;
  final int? scrubDayOfYear;

  /// Computes the drawable plot rectangle inside [size].
  static Rect computePlotRect(Size size) {
    final plotRight = math.max(leftAxisWidth + 1.0, size.width - rightPad);
    final plotBottom = math.max(topPad + 1.0, size.height - bottomAxisHeight);
    return Rect.fromLTRB(leftAxisWidth, topPad, plotRight, plotBottom);
  }

  /// Maps a horizontal pointer coordinate [dx] inside [plotRect] to a snapped
  /// 1-based calendar day of year (`1..366`).
  static int dayOfYearForDx(double dx, Rect plotRect) {
    if (plotRect.width <= 0) return 1;
    final frac = ((dx - plotRect.left) / plotRect.width).clamp(0.0, 1.0);
    return (1 + (frac * 365).round()).clamp(1, 366);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (series.isEmpty || size.width <= 0 || size.height <= 0) return;

    final plotRect = computePlotRect(size);
    var rawMax = 0.0;
    for (final yearSeries in series) {
      for (final pt in yearSeries.points) {
        rawMax = math.max(rawMax, pt.cumulativeValue);
      }
      rawMax = math.max(rawMax, yearSeries.totalValue);
    }
    final maxValue = rawMax <= 0 ? 1.0 : rawMax * 1.08;

    double xFor(int dayOfYear) {
      final frac = ((dayOfYear - 1).clamp(0, 365)) / 365.0;
      return plotRect.left + frac * plotRect.width;
    }

    double yFor(double value) {
      final norm = (value / maxValue).clamp(0.0, 1.0);
      return plotRect.bottom - norm * plotRect.height;
    }

    _paintGridAndYAxis(canvas, plotRect, maxValue);
    _paintXAxis(canvas, plotRect, size.width, xFor);

    for (var i = 0; i < series.length; i++) {
      final points = series[i].points;
      if (points.isEmpty) continue;
      final color = colors[i % colors.length];
      final isNewest = i == series.length - 1;
      final strokePaint = Paint()
        ..color = color
        ..strokeWidth = isNewest ? 2.6 : 1.8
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
      canvas.drawPath(path, strokePaint);
    }

    if (scrubDayOfYear != null) {
      final day = scrubDayOfYear!.clamp(1, 366);
      final x = xFor(day);
      canvas.drawLine(
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        Paint()
          ..color = axisTextColor.withValues(alpha: 0.55)
          ..strokeWidth = 1.25,
      );

      for (var i = 0; i < series.length; i++) {
        final val = interpolateProgressionValue(series[i], day);
        final center = Offset(x, yFor(val));
        final color = colors[i % colors.length];
        canvas.drawCircle(center, 4.5, Paint()..color = color);
        canvas.drawCircle(
          center,
          4.5,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8,
        );
      }
    }
  }

  void _paintGridAndYAxis(Canvas canvas, Rect plotRect, double maxValue) {
    final hPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    final labelStyle = TextStyle(
      color: axisTextColor,
      fontSize: 10,
      fontWeight: FontWeight.w500,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    for (var step = 0; step <= 4; step++) {
      final fracFromTop = step / 4.0;
      final y = plotRect.top + plotRect.height * fracFromTop;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        hPaint,
      );

      final value = maxValue * (1.0 - fracFromTop);
      final text = formatProgressionAxisTick(metric, value);
      final tp = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: leftAxisWidth - 6);
      final dx = math.max(0.0, plotRect.left - tp.width - 6);
      tp.paint(canvas, Offset(dx, y - tp.height / 2));
    }
  }

  void _paintXAxis(
    Canvas canvas,
    Rect plotRect,
    double totalWidth,
    double Function(int dayOfYear) xFor,
  ) {
    final vPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.5)
      ..strokeWidth = 0.8;
    final labelStyle = TextStyle(
      color: axisTextColor,
      fontSize: 10,
      fontWeight: FontWeight.w500,
    );

    for (var i = 0; i < _monthTicks.length; i++) {
      final (day, label) = _monthTicks[i];
      final x = xFor(day);
      canvas.drawLine(
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        vPaint,
      );
      final tp = TextPainter(
        text: TextSpan(text: label, style: labelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final dx = i == 0
          ? plotRect.left
          : (x - tp.width / 2).clamp(plotRect.left, totalWidth - tp.width);
      tp.paint(canvas, Offset(dx, plotRect.bottom + 5));
    }
  }

  @override
  bool shouldRepaint(covariant ProgressionsChartPainter oldDelegate) {
    return oldDelegate.series != series ||
        oldDelegate.colors != colors ||
        oldDelegate.metric != metric ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.axisTextColor != axisTextColor ||
        oldDelegate.scrubDayOfYear != scrubDayOfYear;
  }
}

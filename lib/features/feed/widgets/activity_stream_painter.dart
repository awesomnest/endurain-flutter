import 'dart:math' as math;

import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:material_ui/material_ui.dart';

/// One telemetry metric series rendered on [ActivityStreamAreaPainter].
@immutable
class ChartSeriesData {
  const ChartSeriesData({
    required this.metric,
    required this.samples,
    required this.xValues,
    required this.color,
    required this.minVal,
    required this.maxVal,
    required this.invertY,
    required this.filledArea,
    required this.formatAxisTick,
  }) : assert(
         samples.length == xValues.length,
         'xValues must match samples length.',
       );

  final ActivityStreamMetric metric;
  final List<StreamSample> samples;

  /// Horizontal domain coordinates matching [samples] 1:1 (elapsed seconds in
  /// Time mode, cumulative distance in meters in Distance mode).
  final List<double> xValues;
  final Color color;
  final double minVal;
  final double maxVal;
  final bool invertY;
  final bool filledArea;
  final String Function(double value) formatAxisTick;

  /// Binary-searches monotonic [xValues] for the index nearest [targetX].
  int nearestIndexForX(double targetX) {
    final count = xValues.length;
    if (count <= 1) {
      return 0;
    }
    if (targetX <= xValues.first) {
      return 0;
    }
    if (targetX >= xValues.last) {
      return count - 1;
    }
    var low = 0;
    var high = count - 1;
    while (low + 1 < high) {
      final mid = (low + high) >> 1;
      if (xValues[mid] < targetX) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final distLow = (targetX - xValues[low]).abs();
    final distHigh = (xValues[high] - targetX).abs();
    return distLow <= distHigh ? low : high;
  }
}

/// CustomPainter rendering up to 3 overlaid telemetry series with X/Y axis
/// tick labels, horizontal & vertical grid lines, dual Y-axes when 2+ series
/// are active, and a unified multi-series scrub crosshair.
class ActivityStreamAreaPainter extends CustomPainter {
  const ActivityStreamAreaPainter({
    required this.series,
    required this.xMin,
    required this.xMax,
    required this.gridColor,
    required this.axisTextColor,
    required this.xTickLabels,
    this.scrubFraction,
  });

  static const double leftAxisWidth = 46.0;
  static const double topPad = 10.0;
  static const double bottomAxisHeight = 22.0;

  static double rightAxisWidthFor(int seriesCount) =>
      seriesCount >= 2 ? 46.0 : 12.0;

  final List<ChartSeriesData> series;
  final double xMin;
  final double xMax;
  final Color gridColor;
  final Color axisTextColor;
  final List<String> xTickLabels;
  final double? scrubFraction;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.isEmpty || size.width <= 0 || size.height <= 0) {
      return;
    }

    final rightAxisWidth = rightAxisWidthFor(series.length);
    const plotLeft = leftAxisWidth;
    final plotRight = math.max(plotLeft + 1.0, size.width - rightAxisWidth);
    const plotTop = topPad;
    final plotBottom = math.max(plotTop + 1.0, size.height - bottomAxisHeight);
    final plotRect = Rect.fromLTRB(plotLeft, plotTop, plotRight, plotBottom);

    _paintGrid(canvas, plotRect);
    _paintYAxisLabels(canvas, plotRect, series.first, isRight: false);
    if (series.length >= 2) {
      _paintYAxisLabels(canvas, plotRect, series[1], isRight: true);
    }
    _paintXAxisLabels(canvas, plotRect, size.width);

    // Draw filled terrain/area series first so overlay lines stay crisp on top.
    final ordered = <ChartSeriesData>[
      for (final item in series)
        if (item.filledArea) item,
      for (final item in series)
        if (!item.filledArea) item,
    ];
    for (final item in ordered) {
      _paintSeries(canvas, plotRect, item);
    }

    if (scrubFraction != null) {
      _paintScrubCrosshair(canvas, plotRect, scrubFraction!.clamp(0.0, 1.0));
    }
  }

  void _paintGrid(Canvas canvas, Rect plotRect) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    // 4 horizontal levels (top, 1/3, 2/3, bottom).
    for (var i = 0; i <= 3; i++) {
      final y = plotRect.top + (plotRect.height * i / 3);
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
    }

    // 4 vertical intervals (5 vertical lines at 0%, 25%, 50%, 75%, 100%).
    final verticalGridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.65)
      ..strokeWidth = 0.8;
    for (var i = 0; i <= 4; i++) {
      final x = plotRect.left + (plotRect.width * i / 4);
      canvas.drawLine(
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        verticalGridPaint,
      );
    }
  }

  void _paintYAxisLabels(
    Canvas canvas,
    Rect plotRect,
    ChartSeriesData item, {
    required bool isRight,
  }) {
    final range = (item.maxVal - item.minVal).abs();
    final effectiveRange = range < 1e-6 ? 1.0 : range;
    final style = TextStyle(
      color: item.color,
      fontSize: 10,
      fontWeight: FontWeight.w600,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    for (var i = 0; i <= 3; i++) {
      final fracFromTop = i / 3.0;
      final value = item.invertY
          ? item.minVal + fracFromTop * effectiveRange
          : item.maxVal - fracFromTop * effectiveRange;
      final label = item.formatAxisTick(value);
      final tp = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: leftAxisWidth - 6);

      final y = plotRect.top + (plotRect.height * fracFromTop) - tp.height / 2;
      final dx = isRight
          ? plotRect.right + 5
          : math.max(0.0, plotRect.left - tp.width - 5);
      tp.paint(canvas, Offset(dx, y));
    }
  }

  void _paintXAxisLabels(Canvas canvas, Rect plotRect, double totalWidth) {
    if (xTickLabels.isEmpty) {
      return;
    }
    final style = TextStyle(
      color: axisTextColor,
      fontSize: 10,
      fontWeight: FontWeight.w500,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final count = xTickLabels.length;
    for (var i = 0; i < count; i++) {
      final label = xTickLabels[i];
      if (label.isEmpty) {
        continue;
      }
      final frac = count == 1 ? 0.5 : i / (count - 1);
      final anchorX = plotRect.left + plotRect.width * frac;
      final tp = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

      double dx;
      if (i == 0) {
        dx = plotRect.left;
      } else if (i == count - 1) {
        dx = math.min(totalWidth - tp.width, plotRect.right - tp.width);
      } else {
        dx = (anchorX - tp.width / 2).clamp(0.0, totalWidth - tp.width);
      }
      tp.paint(canvas, Offset(dx, plotRect.bottom + 5));
    }
  }

  void _paintSeries(Canvas canvas, Rect plotRect, ChartSeriesData item) {
    final samples = item.samples;
    if (samples.isEmpty) {
      return;
    }

    final linePath = Path();
    final fillPath = Path();
    for (var i = 0; i < samples.length; i++) {
      final pt = pointForIndex(plotRect, item, i);
      if (i == 0) {
        linePath.moveTo(pt.dx, pt.dy);
        if (item.filledArea) {
          fillPath
            ..moveTo(pt.dx, plotRect.bottom)
            ..lineTo(pt.dx, pt.dy);
        }
      } else {
        linePath.lineTo(pt.dx, pt.dy);
        if (item.filledArea) {
          fillPath.lineTo(pt.dx, pt.dy);
        }
      }
    }

    if (item.filledArea) {
      final lastPt = pointForIndex(plotRect, item, samples.length - 1);
      fillPath
        ..lineTo(lastPt.dx, plotRect.bottom)
        ..close();

      final alphaTop = series.length > 1 ? 0.22 : 0.30;
      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            item.color.withValues(alpha: alphaTop),
            item.color.withValues(alpha: 0.02),
          ],
        ).createShader(plotRect);
      canvas.drawPath(fillPath, fillPaint);
    }

    final strokeWidth = item.filledArea && series.length > 1 ? 1.8 : 2.2;
    final linePaint = Paint()
      ..color = item.color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, linePaint);
  }

  void _paintScrubCrosshair(Canvas canvas, Rect plotRect, double fraction) {
    final x = plotRect.left + fraction * plotRect.width;
    final cursorPaint = Paint()
      ..color = axisTextColor.withValues(alpha: 0.55)
      ..strokeWidth = 1.25;
    canvas.drawLine(
      Offset(x, plotRect.top),
      Offset(x, plotRect.bottom),
      cursorPaint,
    );

    final targetX = xMin + fraction * (xMax - xMin);
    for (final item in series) {
      if (item.samples.isEmpty) {
        continue;
      }
      final idx = item.nearestIndexForX(targetX);
      final pt = pointForIndex(plotRect, item, idx);
      canvas.drawCircle(pt, 4.5, Paint()..color = item.color);
      canvas.drawCircle(
        pt,
        4.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
  }

  /// Computes the canvas coordinate for sample [index] of [item] using its
  /// true horizontal coordinate `xValues[index]` mapped onto `[xMin, xMax]`.
  Offset pointForIndex(Rect plotRect, ChartSeriesData item, int index) {
    final xRange = xMax - xMin;
    final double xFraction;
    if (xRange <= 1e-6) {
      xFraction = item.samples.length <= 1
          ? 0.5
          : index / (item.samples.length - 1);
    } else {
      xFraction = ((item.xValues[index] - xMin) / xRange).clamp(0.0, 1.0);
    }
    final x = plotRect.left + xFraction * plotRect.width;

    final value = item.samples[index].value;
    final range = (item.maxVal - item.minVal).abs();
    final effectiveRange = range < 1e-6 ? 1.0 : range;
    final clamped = item.invertY && value <= 0 ? item.maxVal : value;
    final normalized = ((clamped - item.minVal) / effectiveRange).clamp(
      0.0,
      1.0,
    );
    final yFraction = item.invertY ? normalized : (1.0 - normalized);
    final y = plotRect.top + yFraction * plotRect.height;
    return Offset(x, y);
  }

  @override
  bool shouldRepaint(covariant ActivityStreamAreaPainter oldDelegate) {
    return oldDelegate.series != series ||
        oldDelegate.xMin != xMin ||
        oldDelegate.xMax != xMax ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.axisTextColor != axisTextColor ||
        oldDelegate.scrubFraction != scrubFraction ||
        oldDelegate.xTickLabels != xTickLabels;
  }
}

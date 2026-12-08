import 'dart:math' as math;

import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:material_ui/material_ui.dart';

/// CustomPainter rendering the Performance Management Chart (CTL / ATL / TSB)
/// with dual Y-axes (CTL/ATL left, TSB right), auto-formatted X-axis date
/// ticks, horizontal & vertical grid lines, a highlighted TSB zero line, and an
/// interactive vertical scrub crosshair with highlighted series dots.
class PmcChartPainter extends CustomPainter {
  const PmcChartPainter({
    required this.points,
    required this.ctlColor,
    required this.atlColor,
    required this.tsbColor,
    required this.gridColor,
    required this.axisTextColor,
    this.scrubIndex,
  });

  static const double leftAxisWidth = 38.0;
  static const double rightAxisWidth = 38.0;
  static const double topPad = 10.0;
  static const double bottomAxisHeight = 22.0;

  final List<FitnessTrendPoint> points;
  final Color ctlColor;
  final Color atlColor;
  final Color tsbColor;
  final Color gridColor;
  final Color axisTextColor;
  final int? scrubIndex;

  /// Formats an ISO date string (`YYYY-MM-DD`) into a concise X-axis tick,
  /// including a 2-digit year when [includeYear] is true (spans > 180 days).
  static String formatPmcDateTick(String isoDate, {required bool includeYear}) {
    final parts = isoDate.split('-');
    if (parts.length < 3) return isoDate;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return isoDate;
    final monthLabel = formatMonthShort(month);
    if (includeYear) {
      final shortYear = (year % 100).toString().padLeft(2, '0');
      return '$monthLabel $shortYear';
    }
    return '$monthLabel $day';
  }

  /// Computes the horizontal plot rect inside [size].
  static Rect computePlotRect(Size size) {
    final plotRight = math.max(
      leftAxisWidth + 1.0,
      size.width - rightAxisWidth,
    );
    final plotBottom = math.max(topPad + 1.0, size.height - bottomAxisHeight);
    return Rect.fromLTRB(leftAxisWidth, topPad, plotRight, plotBottom);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width <= 0 || size.height <= 0) {
      return;
    }

    final plotRect = computePlotRect(size);

    // Left scale: CTL & ATL (always >= 0).
    var maxLoad = 10.0;
    // Right scale: TSB / Form (always spans 0).
    var minTsb = -10.0;
    var maxTsb = 10.0;
    for (final p in points) {
      maxLoad = math.max(maxLoad, math.max(p.ctl, p.atl));
      minTsb = math.min(minTsb, p.tsb);
      maxTsb = math.max(maxTsb, p.tsb);
    }
    final loadMax = _ceilNice(maxLoad * 1.12);
    const loadMin = 0.0;
    final tsbPad = math.max(4.0, (maxTsb - minTsb) * 0.12);
    final tsbMin = -_ceilNice((minTsb - tsbPad).abs());
    final tsbMax = _ceilNice(math.max(0.0, maxTsb + tsbPad));
    final tsbRange = (tsbMax - tsbMin).abs() < 1e-6 ? 1.0 : tsbMax - tsbMin;

    double xFor(int index) {
      if (points.length <= 1) return plotRect.center.dx;
      return plotRect.left + (index / (points.length - 1)) * plotRect.width;
    }

    double yForLoad(double value) {
      final norm = ((value - loadMin) / loadMax).clamp(0.0, 1.0);
      return plotRect.bottom - norm * plotRect.height;
    }

    double yForTsb(double value) {
      final norm = ((value - tsbMin) / tsbRange).clamp(0.0, 1.0);
      return plotRect.bottom - norm * plotRect.height;
    }

    _paintGrid(canvas, plotRect);
    _paintLeftAxis(canvas, plotRect, loadMin, loadMax);
    _paintRightAxis(canvas, plotRect, tsbMin, tsbMax);
    _paintXAxis(canvas, plotRect, size.width);

    // Highlighted TSB zero line.
    final zeroY = yForTsb(0).clamp(plotRect.top, plotRect.bottom);
    canvas.drawLine(
      Offset(plotRect.left, zeroY),
      Offset(plotRect.right, zeroY),
      Paint()
        ..color = tsbColor.withValues(alpha: 0.45)
        ..strokeWidth = 1.3,
    );

    _drawTsbArea(canvas, xFor, yForTsb, zeroY);
    _drawLine(canvas, (p) => p.tsb, tsbColor, 1.6, xFor, yForTsb);
    _drawLine(canvas, (p) => p.atl, atlColor, 2.0, xFor, yForLoad);
    _drawLine(canvas, (p) => p.ctl, ctlColor, 2.5, xFor, yForLoad);

    if (scrubIndex != null) {
      final idx = scrubIndex!.clamp(0, points.length - 1);
      _paintScrubCrosshair(canvas, plotRect, idx, xFor, yForLoad, yForTsb);
    }
  }

  void _paintGrid(Canvas canvas, Rect plotRect) {
    final hPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    for (var step = 0; step <= 3; step++) {
      final y = plotRect.top + (plotRect.height * step / 3);
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        hPaint,
      );
    }

    final vPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.65)
      ..strokeWidth = 0.8;
    for (var step = 0; step <= 4; step++) {
      final x = plotRect.left + (plotRect.width * step / 4);
      canvas.drawLine(
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        vPaint,
      );
    }
  }

  void _paintLeftAxis(
    Canvas canvas,
    Rect plotRect,
    double loadMin,
    double loadMax,
  ) {
    final style = TextStyle(
      color: ctlColor,
      fontSize: 10,
      fontWeight: FontWeight.w600,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    for (var i = 0; i <= 3; i++) {
      final fracFromTop = i / 3.0;
      final val = loadMax - fracFromTop * (loadMax - loadMin);
      final tp = TextPainter(
        text: TextSpan(text: val.round().toString(), style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: leftAxisWidth - 5);
      final y = plotRect.top + plotRect.height * fracFromTop - tp.height / 2;
      final dx = math.max(0.0, plotRect.left - tp.width - 5);
      tp.paint(canvas, Offset(dx, y));
    }
  }

  void _paintRightAxis(
    Canvas canvas,
    Rect plotRect,
    double tsbMin,
    double tsbMax,
  ) {
    final style = TextStyle(
      color: tsbColor,
      fontSize: 10,
      fontWeight: FontWeight.w600,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    for (var i = 0; i <= 3; i++) {
      final fracFromTop = i / 3.0;
      final val = tsbMax - fracFromTop * (tsbMax - tsbMin);
      final rounded = val.round();
      final label = rounded > 0 ? '+$rounded' : '$rounded';
      final tp = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: rightAxisWidth - 5);
      final y = plotRect.top + plotRect.height * fracFromTop - tp.height / 2;
      tp.paint(canvas, Offset(plotRect.right + 5, y));
    }
  }

  void _paintXAxis(Canvas canvas, Rect plotRect, double totalWidth) {
    final style = TextStyle(
      color: axisTextColor,
      fontSize: 10,
      fontWeight: FontWeight.w500,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final includeYear = _spansLongWindow(points);
    final tickCount = points.length >= 5 ? 5 : points.length;
    for (var i = 0; i < tickCount; i++) {
      final frac = tickCount == 1 ? 0.5 : i / (tickCount - 1);
      final ptIndex = (frac * (points.length - 1)).round().clamp(
        0,
        points.length - 1,
      );
      final label = formatPmcDateTick(
        points[ptIndex].date,
        includeYear: includeYear,
      );
      final tp = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final anchorX = plotRect.left + plotRect.width * frac;
      final double dx;
      if (i == 0) {
        dx = plotRect.left;
      } else if (i == tickCount - 1) {
        dx = math.min(totalWidth - tp.width, plotRect.right - tp.width);
      } else {
        dx = (anchorX - tp.width / 2).clamp(0.0, totalWidth - tp.width);
      }
      tp.paint(canvas, Offset(dx, plotRect.bottom + 5));
    }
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

  void _paintScrubCrosshair(
    Canvas canvas,
    Rect plotRect,
    int index,
    double Function(int) xFor,
    double Function(double) yForLoad,
    double Function(double) yForTsb,
  ) {
    final pt = points[index];
    final x = xFor(index);
    canvas.drawLine(
      Offset(x, plotRect.top),
      Offset(x, plotRect.bottom),
      Paint()
        ..color = axisTextColor.withValues(alpha: 0.55)
        ..strokeWidth = 1.25,
    );

    void drawDot(double y, Color color) {
      final center = Offset(x, y);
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

    drawDot(yForTsb(pt.tsb), tsbColor);
    drawDot(yForLoad(pt.atl), atlColor);
    drawDot(yForLoad(pt.ctl), ctlColor);
  }

  static bool _spansLongWindow(List<FitnessTrendPoint> points) {
    if (points.length > 180) return true;
    final first = DateTime.tryParse(points.first.date);
    final last = DateTime.tryParse(points.last.date);
    if (first == null || last == null) return false;
    return last.difference(first).inDays > 180 || first.year != last.year;
  }

  static double _ceilNice(double raw) {
    if (!raw.isFinite || raw <= 10) return 10;
    final step = raw <= 30
        ? 5.0
        : raw <= 120
        ? 10.0
        : raw <= 300
        ? 25.0
        : 50.0;
    return (raw / step).ceil() * step;
  }

  @override
  bool shouldRepaint(covariant PmcChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.ctlColor != ctlColor ||
        oldDelegate.atlColor != atlColor ||
        oldDelegate.tsbColor != tsbColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.axisTextColor != axisTextColor ||
        oldDelegate.scrubIndex != scrubIndex;
  }
}

import 'dart:math' as math;

import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:material_ui/material_ui.dart';

/// CustomPainter rendering an area + line curve with horizontal hairlines and
/// an optional interactive scrub cursor for telemetry streams.
class ActivityStreamAreaPainter extends CustomPainter {
  const ActivityStreamAreaPainter({
    required this.samples,
    required this.color,
    required this.gridColor,
    required this.scrubIndex,
    required this.invertY,
  });

  final List<StreamSample> samples;
  final Color color;
  final Color gridColor;
  final int? scrubIndex;
  final bool invertY;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty || size.width <= 0 || size.height <= 0) {
      return;
    }

    const topPad = 8.0;
    const bottomPad = 8.0;
    final chartHeight = math.max(1.0, size.height - topPad - bottomPad);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    for (var i = 0; i <= 3; i++) {
      final y = topPad + (chartHeight * i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    var minVal = double.infinity;
    var maxVal = double.negativeInfinity;
    for (final sample in samples) {
      if (invertY && sample.value <= 0) {
        continue;
      }
      if (sample.value < minVal) minVal = sample.value;
      if (sample.value > maxVal) maxVal = sample.value;
    }
    if (!minVal.isFinite || !maxVal.isFinite) {
      minVal = 0;
      maxVal = 1;
    }
    final range = (maxVal - minVal).abs();
    final effectiveRange = range < 1e-6 ? 1.0 : range;

    Offset pointFor(int index) {
      final x = samples.length == 1
          ? size.width / 2
          : (index / (samples.length - 1)) * size.width;
      final value = samples[index].value;
      final clamped = invertY && value <= 0 ? maxVal : value;
      final normalized = ((clamped - minVal) / effectiveRange).clamp(0.0, 1.0);
      final yFraction = invertY ? normalized : (1.0 - normalized);
      final y = topPad + yFraction * chartHeight;
      return Offset(x, y);
    }

    final linePath = Path();
    final fillPath = Path();
    for (var i = 0; i < samples.length; i++) {
      final pt = pointFor(i);
      if (i == 0) {
        linePath.moveTo(pt.dx, pt.dy);
        fillPath
          ..moveTo(pt.dx, size.height - bottomPad)
          ..lineTo(pt.dx, pt.dy);
      } else {
        linePath.lineTo(pt.dx, pt.dy);
        fillPath.lineTo(pt.dx, pt.dy);
      }
    }
    final lastPt = pointFor(samples.length - 1);
    fillPath
      ..lineTo(lastPt.dx, size.height - bottomPad)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          color.withValues(alpha: 0.30),
          color.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, topPad, size.width, chartHeight));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, linePaint);

    if (scrubIndex != null &&
        scrubIndex! >= 0 &&
        scrubIndex! < samples.length) {
      final active = pointFor(scrubIndex!);
      final cursorPaint = Paint()
        ..color = color.withValues(alpha: 0.65)
        ..strokeWidth = 1.25;
      canvas.drawLine(
        Offset(active.dx, topPad),
        Offset(active.dx, size.height - bottomPad),
        cursorPaint,
      );
      canvas.drawCircle(active, 5, Paint()..color = color);
      canvas.drawCircle(
        active,
        5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ActivityStreamAreaPainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.color != color ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.scrubIndex != scrubIndex ||
        oldDelegate.invertY != invertY;
  }
}

import 'dart:math' as math;

import 'package:endurain/features/wellness/models/wellness_models.dart';
import 'package:endurain/features/wellness/widgets/wellness_today_cards.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive touch-scrubbable Wellness trend chart with metric and time-window
/// selectors (`7D`, `30D`, `90D`, `1Y`, `All`) and optional daily target line.
class WellnessTrendChart extends StatefulWidget {
  const WellnessTrendChart({
    super.key,
    required this.metric,
    required this.interval,
    required this.points,
    required this.targets,
    required this.isImperial,
    required this.isLoading,
    required this.onMetricChanged,
    required this.onIntervalChanged,
  });

  final WellnessMetric metric;
  final WellnessInterval interval;
  final List<WellnessChartPoint> points;
  final WellnessTargets? targets;
  final bool isImperial;
  final bool isLoading;
  final ValueChanged<WellnessMetric> onMetricChanged;
  final ValueChanged<WellnessInterval> onIntervalChanged;

  @override
  State<WellnessTrendChart> createState() => _WellnessTrendChartState();
}

class _WellnessTrendChartState extends State<WellnessTrendChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant WellnessTrendChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.metric != widget.metric ||
        oldWidget.interval != widget.interval ||
        oldWidget.points.length != widget.points.length) {
      _selectedIndex = null;
    }
  }

  double? _targetValue() {
    final t = widget.targets;
    if (t == null) return null;
    return switch (widget.metric) {
      WellnessMetric.steps => t.steps?.toDouble(),
      WellnessMetric.sleep => t.sleepSeconds?.toDouble(),
      WellnessMetric.restingHr => null,
      WellnessMetric.weight => t.weightKg,
      WellnessMetric.water => t.waterMl,
    };
  }

  String _formatValue(double raw) {
    return switch (widget.metric) {
      WellnessMetric.steps => '${raw.round()} steps',
      WellnessMetric.sleep => formatSleepHours(raw.round()),
      WellnessMetric.restingHr => '${raw.round()} bpm',
      WellnessMetric.weight =>
        widget.isImperial
            ? '${(raw * 2.20462).toStringAsFixed(1)} lb'
            : '${raw.toStringAsFixed(1)} kg',
      WellnessMetric.water => '${(raw / 1000).toStringAsFixed(2)} L',
    };
  }

  String _formatAxisValue(double raw) {
    return switch (widget.metric) {
      WellnessMetric.steps =>
        raw >= 1000
            ? '${(raw / 1000).toStringAsFixed(1)}k'
            : raw.round().toString(),
      WellnessMetric.sleep => '${(raw / 3600).toStringAsFixed(1)}h',
      WellnessMetric.restingHr => '${raw.round()}',
      WellnessMetric.weight =>
        widget.isImperial
            ? (raw * 2.20462).toStringAsFixed(0)
            : raw.toStringAsFixed(0),
      WellnessMetric.water => '${(raw / 1000).toStringAsFixed(1)}L',
    };
  }

  void _updateSelection(Offset localPos, double width) {
    final pts = widget.points;
    if (pts.isEmpty || width <= 0) return;
    const leftPad = 42.0;
    const rightPad = 12.0;
    final usable = math.max(1.0, width - leftPad - rightPad);
    final fraction = ((localPos.dx - leftPad) / usable).clamp(0.0, 1.0);
    final idx = (fraction * (pts.length - 1)).round().clamp(0, pts.length - 1);
    if (_selectedIndex != idx) {
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected =
        _selectedIndex != null && _selectedIndex! < widget.points.length
        ? widget.points[_selectedIndex!]
        : null;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Trends',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in WellnessMetric.values)
                ChoiceChip(
                  label: Text(m.label),
                  selected: widget.metric == m,
                  onSelected: (_) => widget.onMetricChanged(m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final iv in WellnessInterval.values)
                ChoiceChip(
                  label: Text(iv.label),
                  selected: widget.interval == iv,
                  onSelected: (_) => widget.onIntervalChanged(iv),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (selected != null)
            Text(
              '${selected.date} · ${_formatValue(selected.value)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            )
          else
            Text(
              'Touch or drag across the chart to inspect exact dates',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            height: 190,
            child: widget.isLoading
                ? const Center(child: AdaptiveLoadingIndicator())
                : widget.points.isEmpty
                ? Center(
                    child: Text(
                      'No ${widget.metric.label.toLowerCase()} data in this window.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      return GestureDetector(
                        onTapDown: (d) => _updateSelection(
                          d.localPosition,
                          constraints.maxWidth,
                        ),
                        onHorizontalDragUpdate: (d) => _updateSelection(
                          d.localPosition,
                          constraints.maxWidth,
                        ),
                        child: CustomPaint(
                          size: Size(
                            constraints.maxWidth,
                            constraints.maxHeight,
                          ),
                          painter: _WellnessChartPainter(
                            points: widget.points,
                            selectedIndex: _selectedIndex,
                            targetValue: _targetValue(),
                            primaryColor: scheme.primary,
                            gridColor: scheme.outlineVariant,
                            labelColor: scheme.onSurfaceVariant,
                            formatAxis: _formatAxisValue,
                            isBar:
                                widget.metric == WellnessMetric.steps ||
                                widget.metric == WellnessMetric.water ||
                                widget.metric == WellnessMetric.sleep,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      ),
    );
  }
}

class _WellnessChartPainter extends CustomPainter {
  _WellnessChartPainter({
    required this.points,
    required this.selectedIndex,
    required this.targetValue,
    required this.primaryColor,
    required this.gridColor,
    required this.labelColor,
    required this.formatAxis,
    required this.isBar,
  });

  final List<WellnessChartPoint> points;
  final int? selectedIndex;
  final double? targetValue;
  final Color primaryColor;
  final Color gridColor;
  final Color labelColor;
  final String Function(double) formatAxis;
  final bool isBar;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const leftPad = 42.0;
    const rightPad = 12.0;
    const topPad = 12.0;
    const bottomPad = 24.0;
    final chartW = math.max(1.0, size.width - leftPad - rightPad);
    final chartH = math.max(1.0, size.height - topPad - bottomPad);

    var minY = points.map((p) => p.value).reduce(math.min);
    var maxY = points.map((p) => p.value).reduce(math.max);
    if (targetValue != null) {
      maxY = math.max(maxY, targetValue!);
      minY = math.min(minY, targetValue!);
    }
    if (isBar) minY = 0;
    if ((maxY - minY).abs() < 0.001) {
      maxY = minY + 1;
    } else {
      final pad = (maxY - minY) * 0.1;
      maxY += pad;
      if (!isBar) minY = math.max(0, minY - pad);
    }

    double yFor(double v) => topPad + chartH * (1 - ((v - minY) / (maxY - minY)));
    double xFor(int i) => points.length == 1
        ? leftPad + chartW / 2
        : leftPad + (i / (points.length - 1)) * chartW;

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.45)
      ..strokeWidth = 1;

    for (var i = 0; i <= 2; i++) {
      final value = minY + (maxY - minY) * (i / 2);
      final y = yFor(value);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);
      _drawText(canvas, formatAxis(value), Offset(0, y - 6), 38);
    }

    if (targetValue != null && targetValue! >= minY && targetValue! <= maxY) {
      final ty = yFor(targetValue!);
      final targetPaint = Paint()
        ..color = primaryColor.withValues(alpha: 0.5)
        ..strokeWidth = 1.2;
      for (var x = leftPad; x < leftPad + chartW; x += 8) {
        canvas.drawLine(
          Offset(x, ty),
          Offset(math.min(x + 4, leftPad + chartW), ty),
          targetPaint,
        );
      }
    }

    if (isBar) {
      final barWidth = math.max(2.0, math.min(18.0, (chartW / points.length) * 0.65));
      for (var i = 0; i < points.length; i++) {
        final x = xFor(i);
        final y = yFor(points[i].value);
        final selected = i == selectedIndex;
        final paint = Paint()
          ..color = selected ? primaryColor : primaryColor.withValues(alpha: 0.68);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(x - barWidth / 2, y, x + barWidth / 2, topPad + chartH),
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
          ),
          paint,
        );
      }
    } else {
      final linePaint = Paint()
        ..color = primaryColor
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke;
      final path = Path();
      for (var i = 0; i < points.length; i++) {
        final pt = Offset(xFor(i), yFor(points[i].value));
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(path, linePaint);
      final dotPaint = Paint()..color = primaryColor;
      for (var i = 0; i < points.length; i++) {
        final r = i == selectedIndex ? 5.0 : 2.5;
        canvas.drawCircle(Offset(xFor(i), yFor(points[i].value)), r, dotPaint);
      }
    }

    if (selectedIndex != null && selectedIndex! < points.length) {
      final sx = xFor(selectedIndex!);
      final guide = Paint()
        ..color = primaryColor.withValues(alpha: 0.45)
        ..strokeWidth = 1.2;
      canvas.drawLine(Offset(sx, topPad), Offset(sx, topPad + chartH), guide);
    }

    // First & last date labels on X axis.
    _drawText(
      canvas,
      _shortDate(points.first.date),
      Offset(leftPad, topPad + chartH + 6),
      64,
    );
    if (points.length > 1) {
      _drawText(
        canvas,
        _shortDate(points.last.date),
        Offset(leftPad + chartW - 44, topPad + chartH + 6),
        52,
      );
    }
  }

  void _drawText(Canvas canvas, String text, Offset offset, double maxWidth) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: labelColor, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: maxWidth);
    tp.paint(canvas, offset);
  }

  String _shortDate(String iso) => iso.length >= 10 ? iso.substring(5, 10) : iso;

  @override
  bool shouldRepaint(covariant _WellnessChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.targetValue != targetValue ||
      oldDelegate.isBar != isBar;
}

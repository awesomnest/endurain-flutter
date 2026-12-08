import 'dart:math' as math;

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/summary/models/summary_models.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive tap-to-inspect bar breakdown chart for Week, Month, Year, and
/// Lifetime summaries.
class SummaryBarChart extends StatefulWidget {
  const SummaryBarChart({
    super.key,
    required this.rows,
    required this.metric,
    required this.onMetricChanged,
    this.isImperial = false,
  });

  final List<SummaryBreakdownRow> rows;
  final SummaryMetric metric;
  final ValueChanged<SummaryMetric> onMetricChanged;
  final bool isImperial;

  @override
  State<SummaryBarChart> createState() => _SummaryBarChartState();
}

class _SummaryBarChartState extends State<SummaryBarChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant SummaryBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rows != widget.rows) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brand = BrandColors.of(context);

    final maxVal = widget.rows.fold<double>(
      0,
      (prev, row) => math.max(prev, row.metrics.valueFor(widget.metric)),
    );
    final selectedRow =
        _selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < widget.rows.length
        ? widget.rows[_selectedIndex!]
        : null;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in SummaryMetric.values) ...[
                    ChoiceChip(
                      label: Text(item.label),
                      selected: widget.metric == item,
                      onSelected: (_) => widget.onMetricChanged(item),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            if (selectedRow != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: UIConstants.paddingMedium,
                  vertical: UIConstants.paddingCompact,
                ),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      selectedRow.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${formatSummaryMetricValue(widget.metric, selectedRow.metrics.valueFor(widget.metric), isImperial: widget.isImperial)} '
                      '· ${selectedRow.metrics.activityCount} '
                      '${selectedRow.metrics.activityCount == 1 ? 'activity' : 'activities'}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
            ],
            if (widget.rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: UIConstants.paddingLarge,
                ),
                child: Center(
                  child: Text(
                    'No activity data for this period.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                height: 168,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < widget.rows.length; i++)
                      Expanded(
                        child: _BarColumn(
                          row: widget.rows[i],
                          value: widget.rows[i].metrics.valueFor(widget.metric),
                          maxValue: maxVal,
                          isSelected: _selectedIndex == i,
                          activeColor: brand.accent,
                          barColor: colors.primary,
                          onTap: () => setState(
                            () => _selectedIndex = _selectedIndex == i ? null : i,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BarColumn extends StatelessWidget {
  const _BarColumn({
    required this.row,
    required this.value,
    required this.maxValue,
    required this.isSelected,
    required this.activeColor,
    required this.barColor,
    required this.onTap,
  });

  final SummaryBreakdownRow row;
  final double value;
  final double maxValue;
  final bool isSelected;
  final Color activeColor;
  final Color barColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = maxValue > 0 ? (value / maxValue).clamp(0.0, 1.0) : 0.0;
    final barHeight = value > 0 ? math.max(6.0, fraction * 124.0) : 2.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: barHeight,
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 26),
              decoration: BoxDecoration(
                color: value <= 0
                    ? theme.colorScheme.outlineVariant.withValues(alpha: 0.35)
                    : (isSelected
                          ? activeColor
                          : barColor.withValues(alpha: 0.82)),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(6),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              row.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? activeColor
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

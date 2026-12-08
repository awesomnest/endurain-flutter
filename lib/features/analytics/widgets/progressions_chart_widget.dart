import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/progressions_chart_painter.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive touch-scrubbable multi-year progression chart with tappable
/// year pills, YoY delta readout, Y/X axes, and metric explanation modal.
class ProgressionsChartWidget extends StatefulWidget {
  const ProgressionsChartWidget({
    super.key,
    required this.data,
    required this.palette,
  });

  final YearProgressionsData? data;
  final List<Color> palette;

  @override
  State<ProgressionsChartWidget> createState() =>
      _ProgressionsChartWidgetState();
}

class _ProgressionsChartWidgetState extends State<ProgressionsChartWidget> {
  int? _scrubDayOfYear;
  bool _isDragging = false;
  final Set<int> _hiddenYears = <int>{};

  @override
  void didUpdateWidget(covariant ProgressionsChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      _scrubDayOfYear = null;
      _isDragging = false;
      final validYears = widget.data?.years.map((y) => y.year).toSet() ?? {};
      _hiddenYears.removeWhere((year) => !validYears.contains(year));
    }
  }

  void _toggleYear(int year, List<YearProgressionSeries> allYears) {
    setState(() {
      if (_hiddenYears.contains(year)) {
        _hiddenYears.remove(year);
      } else {
        final visibleCount = allYears
            .where((s) => !_hiddenYears.contains(s.year))
            .length;
        if (visibleCount > 1) {
          _hiddenYears.add(year);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final brand = BrandColors.of(context);
    final muted = analyticsMutedColor(context);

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
                const _ProgressionsInfoButton(),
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

    final colorByYear = <int, Color>{
      for (var i = 0; i < data.years.length; i++)
        data.years[i].year: widget.palette[i % widget.palette.length],
    };
    final visibleSeries = <YearProgressionSeries>[
      for (final s in data.years)
        if (!_hiddenYears.contains(s.year)) s,
    ];
    final visibleColors = <Color>[
      for (final s in visibleSeries) colorByYear[s.year]!,
    ];

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Year Progressions · '
                  '${formatProgressionMetricLabel(data.metric)} '
                  '(${formatSportLabel(data.sportCategory)})',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const _ProgressionsInfoButton(),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Wrap(
            spacing: UIConstants.paddingCompact,
            runSpacing: UIConstants.paddingSmall,
            children: [
              for (final series in data.years)
                _YearTogglePill(
                  key: ValueKey<String>('progression-year-${series.year}'),
                  year: series.year,
                  totalLabel: formatProgressionMetricValue(
                    data.metric,
                    series.totalValue,
                  ),
                  color: colorByYear[series.year]!,
                  visible: !_hiddenYears.contains(series.year),
                  onTap: () => _toggleYear(series.year, data.years),
                ),
            ],
          ),
          if (_scrubDayOfYear != null && visibleSeries.isNotEmpty) ...[
            const SizedBox(height: UIConstants.paddingCompact),
            _ScrubReadoutBanner(
              dayOfYear: _scrubDayOfYear!,
              metric: data.metric,
              visibleSeries: visibleSeries,
              colorByYear: colorByYear,
              brand: brand,
            ),
          ],
          const SizedBox(height: UIConstants.paddingMedium),
          LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, 212);
              final plotRect = ProgressionsChartPainter.computePlotRect(size);

              void updateScrub(double dx, {bool toggleIfSame = false}) {
                final day = ProgressionsChartPainter.dayOfYearForDx(
                  dx,
                  plotRect,
                );
                if (toggleIfSame && _scrubDayOfYear == day) {
                  setState(() => _scrubDayOfYear = null);
                  return;
                }
                if (_scrubDayOfYear != day) {
                  setState(() => _scrubDayOfYear = day);
                }
              }

              return GestureDetector(
                key: const ValueKey<String>('progressions-chart-gesture-area'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) =>
                    updateScrub(d.localPosition.dx, toggleIfSame: true),
                onHorizontalDragStart: (d) {
                  _isDragging = true;
                  updateScrub(d.localPosition.dx);
                },
                onHorizontalDragUpdate: (d) => updateScrub(d.localPosition.dx),
                onHorizontalDragEnd: (_) {
                  _isDragging = false;
                  setState(() => _scrubDayOfYear = null);
                },
                onHorizontalDragCancel: () {
                  if (_isDragging) {
                    _isDragging = false;
                    setState(() => _scrubDayOfYear = null);
                  }
                },
                child: SizedBox(
                  height: 212,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: ProgressionsChartPainter(
                      series: visibleSeries,
                      colors: visibleColors,
                      metric: data.metric,
                      gridColor: brand.hairline,
                      axisTextColor: muted,
                      scrubDayOfYear: _scrubDayOfYear,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Text(
            _scrubDayOfYear == null
                ? 'Touch or drag to compare years on any calendar day · Tap years to toggle'
                : 'Tap again or release drag to clear inspection',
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

class _YearTogglePill extends StatelessWidget {
  const _YearTogglePill({
    super.key,
    required this.year,
    required this.totalLabel,
    required this.color,
    required this.visible,
    required this.onTap,
  });

  final int year;
  final String totalLabel;
  final Color color;
  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final muted = analyticsMutedColor(context);
    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: visible
              ? color.withValues(alpha: 0.14)
              : analyticsCardColor(context),
          borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
          border: Border.all(
            color: visible ? color.withValues(alpha: 0.6) : brand.hairline,
            width: AppThemeTokens.hairlineWidth,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: visible ? color : muted.withValues(alpha: 0.35),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$year ($totalLabel)',
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  fontWeight: visible ? FontWeight.w600 : FontWeight.w400,
                  color: visible ? analyticsTextColor(context) : muted,
                  decoration: visible ? null : TextDecoration.lineThrough,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScrubReadoutBanner extends StatelessWidget {
  const _ScrubReadoutBanner({
    required this.dayOfYear,
    required this.metric,
    required this.visibleSeries,
    required this.colorByYear,
    required this.brand,
  });

  final int dayOfYear;
  final AnalyticsProgressionMetric metric;
  final List<YearProgressionSeries> visibleSeries;
  final Map<int, Color> colorByYear;
  final BrandColors brand;

  @override
  Widget build(BuildContext context) {
    final sorted = List<YearProgressionSeries>.of(visibleSeries)
      ..sort((a, b) => b.year.compareTo(a.year));
    final dateLabel = formatDayOfYearLabel(dayOfYear);

    String? deltaLabel;
    Color? deltaColor;
    if (sorted.length >= 2) {
      final latestVal = interpolateProgressionValue(sorted[0], dayOfYear);
      final prevVal = interpolateProgressionValue(sorted[1], dayOfYear);
      final delta = latestVal - prevVal;
      deltaLabel =
          '${formatProgressionDelta(metric, delta)} vs ${sorted[1].year}';
      deltaColor = delta >= 0 ? brand.goal : brand.hr;
    }

    return Container(
      key: const ValueKey<String>('progressions-scrub-readout'),
      padding: const EdgeInsets.symmetric(
        horizontal: UIConstants.paddingMedium,
        vertical: UIConstants.paddingCompact,
      ),
      decoration: BoxDecoration(
        color: brand.brand.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(
          color: brand.hairline,
          width: AppThemeTokens.hairlineWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                dateLabel,
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeBody,
                  fontWeight: FontWeight.w700,
                  color: analyticsTextColor(context),
                ),
              ),
              if (deltaLabel != null) ...[
                const Spacer(),
                Text(
                  deltaLabel,
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeCaption,
                    fontWeight: FontWeight.w700,
                    color: deltaColor,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: UIConstants.paddingMedium,
            runSpacing: 4,
            children: [
              for (final s in sorted)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colorByYear[s.year],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${s.year}: ${formatProgressionMetricValue(metric, interpolateProgressionValue(s, dayOfYear))}',
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeCaption,
                        fontWeight: FontWeight.w600,
                        color: analyticsTextColor(context),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProgressionsInfoButton extends StatelessWidget {
  const _ProgressionsInfoButton();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'About Year Progressions',
      icon: Icon(
        Icons.info_outline,
        size: 17,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      visualDensity: VisualDensity.compact,
      splashRadius: 18,
      onPressed: () => unawaited(_showModal(context)),
    );
  }

  Future<void> _showModal(BuildContext context) async {
    const bullets = <String>[
      'Each curve plots your cumulative total from Jan 1 to Dec 31 so you can compare seasons on the exact same calendar day.',
      'Time Rode tracks moving/timer duration only, while Total Time tracks full elapsed clock time including coffee stops and pauses.',
      'Switch across all 8 metrics: Distance, Time Rode, Total Time, Climb, Descent, Activities, Load (TSS), and Calories.',
      'Touch or drag anywhere on the chart to inspect exact day-of-year totals and year-over-year delta, or tap year pills to hide/show seasons.',
    ];

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Year Progressions overlay your cumulative training volume across '
          'multiple seasons.',
        ),
        const SizedBox(height: 12),
        for (final bullet in bullets)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• '),
                Expanded(child: Text(bullet)),
              ],
            ),
          ),
      ],
    );

    if (PlatformUtils.isApplePlatform) {
      await showCupertinoDialog<void>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: const Text('Year Progressions'),
          content: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: DefaultTextStyle.merge(
              textAlign: TextAlign.start,
              child: body,
            ),
          ),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Got it'),
            ),
          ],
        ),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Year Progressions'),
        content: SingleChildScrollView(child: body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }
}

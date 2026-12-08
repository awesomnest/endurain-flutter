import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:material_ui/material_ui.dart';

/// Formats signed TSB values with an explicit `+` prefix when positive.
String formatPmcSigned(double value) {
  final prefix = value > 0 ? '+' : '';
  return '$prefix${value.toStringAsFixed(1)}';
}

/// Brand color associated with an Elevate [AnalyticsFormZone].
Color pmcFormZoneColor(AnalyticsFormZone zone, BrandColors brand) {
  return switch (zone) {
    AnalyticsFormZone.overload => brand.hr,
    AnalyticsFormZone.optimal => brand.brand,
    AnalyticsFormZone.neutral => brand.info,
    AnalyticsFormZone.fresh => brand.goal,
    AnalyticsFormZone.transition => brand.effort,
  };
}

/// Human-readable label for an Elevate [AnalyticsFormZone].
String pmcFormZoneLabel(AnalyticsFormZone zone) {
  return switch (zone) {
    AnalyticsFormZone.overload => 'Overload',
    AnalyticsFormZone.optimal => 'Optimal',
    AnalyticsFormZone.neutral => 'Neutral',
    AnalyticsFormZone.fresh => 'Fresh',
    AnalyticsFormZone.transition => 'Transition',
  };
}

/// Five-option Fitness timeframe selector (`30d | 90d | 180d | 1y | All`).
class PmcWindowSelectorRow extends StatelessWidget {
  const PmcWindowSelectorRow({
    super.key,
    required this.labels,
    required this.selectedDays,
    required this.onChanged,
  });

  final Map<int, String> labels;
  final int selectedDays;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: analyticsCardColor(context),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(
          color: brand.hairline,
          width: AppThemeTokens.hairlineWidth,
        ),
      ),
      child: Row(
        children: [
          for (final entry in labels.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: entry.key == selectedDays,
                label: entry.value,
                child: GestureDetector(
                  key: ValueKey<String>('pmc-window-${entry.key}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(entry.key),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: entry.key == selectedDays
                          ? brand.brand
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(
                        AppThemeTokens.radiusInput - 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      entry.value,
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeCaption,
                        fontWeight: entry.key == selectedDays
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: entry.key == selectedDays
                            ? theme.colorScheme.onPrimary
                            : analyticsTextColor(context),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Live scrub readout header pills showing exact date, CTL, ATL, TSB, and Form
/// Zone while touching/dragging the PMC chart.
class PmcScrubReadout extends StatelessWidget {
  const PmcScrubReadout({super.key, required this.point, required this.brand});

  final FitnessTrendPoint point;
  final BrandColors brand;

  @override
  Widget build(BuildContext context) {
    final zoneColor = pmcFormZoneColor(point.formZone, brand);
    final zoneLabel = pmcFormZoneLabel(point.formZone);
    final theme = Theme.of(context);

    return Wrap(
      key: const ValueKey<String>('pmc-scrub-readout'),
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            point.date,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
        _ScrubValuePill(
          label: 'Fitness ${point.ctl.toStringAsFixed(1)}',
          color: brand.info,
        ),
        _ScrubValuePill(
          label: 'Fatigue ${point.atl.toStringAsFixed(1)}',
          color: brand.hr,
        ),
        _ScrubValuePill(
          label: 'Form ${formatPmcSigned(point.tsb)} ($zoneLabel)',
          color: zoneColor,
        ),
      ],
    );
  }
}

/// Elevate Form Zone pill badge shown in the Fitness & Form KPI card.
class PmcFormZoneBadge extends StatelessWidget {
  const PmcFormZoneBadge({super.key, required this.zone, required this.color});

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
          pmcFormZoneLabel(zone),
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

/// Colored legend dot + label for CTL / ATL / TSB series.
class PmcLegendDot extends StatelessWidget {
  const PmcLegendDot({super.key, required this.label, required this.color});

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

class _ScrubValuePill extends StatelessWidget {
  const _ScrubValuePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/heatmap_intensity_builder.dart';
import 'package:endurain/features/analytics/widgets/analytics_chrome_widgets.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/map/map_style.dart';
import 'package:material_ui/material_ui.dart';

/// Color encoding mode for the Activity Heatmap.
enum HeatmapColorMode {
  heat('Heat'),
  sport('Sport');

  const HeatmapColorMode(this.label);

  final String label;
}

/// Filter controls for the Activity Heatmap: date presets + 2-date custom range
/// picker, Heat/Sport color mode toggle, and Auto/Dark/Light/OSM map style bar.
class HeatmapControlsWidget extends StatelessWidget {
  const HeatmapControlsWidget({
    super.key,
    required this.selectedDatePreset,
    this.customStartDate,
    this.customEndDate,
    this.onDatePresetChanged,
    this.onCustomDateRangeChanged,
    required this.colorMode,
    required this.onColorModeChanged,
    required this.mapStyle,
    required this.onMapStyleChanged,
  });

  final HeatmapDatePreset selectedDatePreset;
  final String? customStartDate;
  final String? customEndDate;
  final ValueChanged<HeatmapDatePreset>? onDatePresetChanged;
  final void Function(String startDate, String endDate)?
  onCustomDateRangeChanged;
  final HeatmapColorMode colorMode;
  final ValueChanged<HeatmapColorMode> onColorModeChanged;
  final MapStylePreference mapStyle;
  final ValueChanged<MapStylePreference> onMapStyleChanged;

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final initialStart =
        DateTime.tryParse(customStartDate ?? '') ??
        now.subtract(const Duration(days: 30));
    final initialEnd = DateTime.tryParse(customEndDate ?? '') ?? now;
    final safeStart = initialStart.isAfter(now) ? now : initialStart;
    final safeEnd = initialEnd.isBefore(safeStart)
        ? safeStart
        : (initialEnd.isAfter(now) ? now : initialEnd);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
      initialDateRange: DateTimeRange(start: safeStart, end: safeEnd),
      helpText: 'Select Heatmap Date Range',
    );
    if (picked == null) return;
    onCustomDateRangeChanged?.call(
      formatAnalyticsDate(picked.start),
      formatAnalyticsDate(picked.end),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final showDateRow =
        onDatePresetChanged != null || onCustomDateRangeChanged != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDateRow) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final preset in HeatmapDatePreset.values) ...[
                  Padding(
                    padding: const EdgeInsets.only(
                      right: UIConstants.paddingCompact,
                    ),
                    child: AnalyticsPillChip(
                      key: ValueKey<String>('heatmap-date-${preset.name}'),
                      label:
                          preset == HeatmapDatePreset.custom &&
                              selectedDatePreset == HeatmapDatePreset.custom &&
                              customStartDate != null &&
                              customEndDate != null
                          ? '$customStartDate → $customEndDate'
                          : preset.label,
                      icon: preset == HeatmapDatePreset.custom
                          ? Icons.date_range_rounded
                          : null,
                      selected: selectedDatePreset == preset,
                      accentColor: brand.brand,
                      onTap: () {
                        if (preset == HeatmapDatePreset.custom) {
                          unawaited(_pickCustomRange(context));
                        } else {
                          onDatePresetChanged?.call(preset);
                        }
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
        ],
        Wrap(
          spacing: UIConstants.paddingCompact,
          runSpacing: UIConstants.paddingCompact,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _CompactToggleGroup<HeatmapColorMode>(
              values: HeatmapColorMode.values,
              selected: colorMode,
              labelOf: (m) => m.label,
              keyPrefix: 'heatmap-color',
              accentColor: brand.accent,
              onChanged: onColorModeChanged,
            ),
            _CompactToggleGroup<MapStylePreference>(
              values: MapStylePreference.values,
              selected: mapStyle,
              labelOf: (s) => s.compactLabel,
              keyPrefix: 'heatmap-style',
              accentColor: brand.info,
              onChanged: onMapStyleChanged,
            ),
          ],
        ),
      ],
    );
  }
}

/// Visual legend bar explaining frequency intensity tiers or sport colors.
class HeatmapLegendBar extends StatelessWidget {
  const HeatmapLegendBar({
    super.key,
    required this.colorMode,
    required this.isDark,
  });

  final HeatmapColorMode colorMode;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final muted = analyticsMutedColor(context);

    switch (colorMode) {
      case HeatmapColorMode.heat:
        const tiers = <(int, String)>[
          (1, '1× Explored'),
          (2, '2–4× Familiar'),
          (3, '5–9× Frequent'),
          (4, '10+× Core'),
        ];
        return Wrap(
          key: const ValueKey<String>('heatmap-heat-legend'),
          spacing: UIConstants.paddingMedium,
          runSpacing: 6,
          children: [
            for (final (tier, label) in tiers)
              _LegendSwatch(
                color: HeatmapIntensityBuilder.heatTierColor(
                  tier,
                  isDark: isDark,
                ),
                label: label,
                textColor: muted,
                glow: tier >= 3,
              ),
          ],
        );
      case HeatmapColorMode.sport:
        const sports = <String>['ride', 'run', 'swim', 'walk', 'other'];
        return Wrap(
          key: const ValueKey<String>('heatmap-sport-legend'),
          spacing: UIConstants.paddingMedium,
          runSpacing: 6,
          children: [
            for (final sport in sports)
              _LegendSwatch(
                color: HeatmapIntensityBuilder.sportTrackColor(sport, brand),
                label: formatSportLabel(sport),
                textColor: muted,
              ),
          ],
        );
    }
  }
}

/// Adaptive info (`i`) button opening a modal explaining heatmap colors,
/// frequency tiers, date presets, and basemap styles.
class HeatmapInfoButton extends StatelessWidget {
  const HeatmapInfoButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'About Activity Heatmap',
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
      'Heat Mode groups roads into 4 frequency tiers: Explored (1× blue/cyan), Familiar (2–4× yellow/amber), Frequent (5–9× orange glow), and Core Route (10+× Maglia Rosa halo).',
      'Loops within the same activity are deduplicated per ~40 m grid cell so every repeat reflects a separate workout.',
      'Sport Mode colors each track by discipline (Ride, Run, Swim, Walk, Other).',
      'Use Date Presets or Custom to slice specific seasons, and switch between Auto, Dark, Light, or Standard OSM basemaps.',
    ];

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Your Activity Heatmap reveals which roads and trails you explore '
          'most frequently across all recorded GPS workouts.',
        ),
        const SizedBox(height: 12),
        for (final item in bullets)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• '),
                Expanded(child: Text(item)),
              ],
            ),
          ),
      ],
    );

    if (PlatformUtils.isApplePlatform) {
      await showCupertinoDialog<void>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: const Text('Activity Heatmap'),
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
        title: const Text('Activity Heatmap'),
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

class _CompactToggleGroup<T extends Object> extends StatelessWidget {
  const _CompactToggleGroup({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.keyPrefix,
    required this.accentColor,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final String keyPrefix;
  final Color accentColor;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: analyticsCardColor(context),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(
          color: brand.hairline,
          width: AppThemeTokens.hairlineWidth,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final value in values)
              GestureDetector(
                key: ValueKey<String>('$keyPrefix-${labelOf(value).toLowerCase()}'),
                onTap: () => onChanged(value),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: value == selected
                        ? accentColor.withValues(alpha: 0.18)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(
                      AppThemeTokens.radiusInput - 2,
                    ),
                  ),
                  child: Text(
                    labelOf(value),
                    style: TextStyle(
                      fontSize: AppThemeTokens.fontSizeCaption,
                      fontWeight: value == selected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: value == selected
                          ? accentColor
                          : analyticsMutedColor(context),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({
    required this.color,
    required this.label,
    required this.textColor,
    this.glow = false,
  });

  final Color color;
  final String label;
  final Color textColor;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 5,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            boxShadow: glow
                ? <BoxShadow>[
                    BoxShadow(
                      color: color.withValues(alpha: 0.55),
                      blurRadius: 4,
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            color: textColor,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

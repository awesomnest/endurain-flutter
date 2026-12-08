import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/athlete_settings_record.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Mutable text controllers backing a single editable [ZoneBoundModel] row.
class EditableZoneRow {
  EditableZoneRow({
    required this.name,
    required String minText,
    required String maxText,
  }) : minController = TextEditingController(text: minText),
       maxController = TextEditingController(text: maxText);

  factory EditableZoneRow.fromModel(
    ZoneBoundModel model, {
    required bool isPace,
  }) {
    String fmt(double? v) {
      if (v == null) return '';
      return isPace ? formatPaceInputMmSs(v) : v.round().toString();
    }

    return EditableZoneRow(
      name: model.name,
      minText: fmt(model.min),
      maxText: fmt(model.max),
    );
  }

  final String name;
  final TextEditingController minController;
  final TextEditingController maxController;

  void dispose() {
    minController.dispose();
    maxController.dispose();
  }
}

/// Which physiological zone family is active inside [AthleteZonesEditorSection].
enum AthleteZoneEditorTab { hr, power, pace }

/// Tabbed custom HR / Power / Pace zone editor card with Auto-fill and Clear
/// actions.
class AthleteZonesEditorSection extends StatelessWidget {
  const AthleteZonesEditorSection({
    super.key,
    required this.selectedTab,
    required this.onTabChanged,
    required this.hrRows,
    required this.powerRows,
    required this.paceRows,
    required this.onAutoFillHr,
    required this.onAutoFillPower,
    required this.onAutoFillPace,
    required this.onClearHr,
    required this.onClearPower,
    required this.onClearPace,
  });

  final AthleteZoneEditorTab selectedTab;
  final ValueChanged<AthleteZoneEditorTab> onTabChanged;
  final List<EditableZoneRow> hrRows;
  final List<EditableZoneRow> powerRows;
  final List<EditableZoneRow> paceRows;
  final VoidCallback onAutoFillHr;
  final VoidCallback onAutoFillPower;
  final VoidCallback onAutoFillPace;
  final VoidCallback onClearHr;
  final VoidCallback onClearPower;
  final VoidCallback onClearPace;

  static const Map<AthleteZoneEditorTab, String> _tabLabels =
      <AthleteZoneEditorTab, String>{
        AthleteZoneEditorTab.hr: 'HR (bpm)',
        AthleteZoneEditorTab.power: 'Power (W)',
        AthleteZoneEditorTab.pace: 'Pace (/km)',
      };

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final muted = analyticsMutedColor(context);
    final (
      rows,
      unitLabel,
      isPace,
      autoFillLabel,
      onAutoFill,
      onClear,
      infoTopic,
    ) = switch (selectedTab) {
      AthleteZoneEditorTab.hr => (
        hrRows,
        'bpm',
        false,
        'Auto-fill from HR',
        onAutoFillHr,
        onClearHr,
        TrainingMetricInfoTopic.hrZones,
      ),
      AthleteZoneEditorTab.power => (
        powerRows,
        'W',
        false,
        'Auto-fill from FTP',
        onAutoFillPower,
        onClearPower,
        TrainingMetricInfoTopic.powerZones,
      ),
      AthleteZoneEditorTab.pace => (
        paceRows,
        'mm:ss /km',
        true,
        'Auto-fill from Threshold Pace',
        onAutoFillPace,
        onClearPace,
        TrainingMetricInfoTopic.paceZones,
      ),
    };

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Custom Training Zones',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeSection,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              TrainingMetricInfoButton(topic: infoTopic),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Optional custom zone bounds (leave cleared to use server defaults)',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              color: muted,
            ),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          _ZoneTabBar(
            selected: selectedTab,
            hrCustom: hrRows.isNotEmpty,
            powerCustom: powerRows.isNotEmpty,
            paceCustom: paceRows.isNotEmpty,
            onChanged: onTabChanged,
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Wrap(
            spacing: UIConstants.paddingCompact,
            runSpacing: UIConstants.paddingCompact,
            children: [
              AdaptiveButton(
                key: ValueKey<String>(
                  'zones-autofill-${selectedTab.name}-button',
                ),
                label: autoFillLabel,
                variant: AdaptiveButtonVariant.secondary,
                onPressed: onAutoFill,
              ),
              if (rows.isNotEmpty)
                AdaptiveButton(
                  key: ValueKey<String>(
                    'zones-clear-${selectedTab.name}-button',
                  ),
                  label: 'Clear',
                  variant: AdaptiveButtonVariant.secondary,
                  onPressed: onClear,
                ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          if (rows.isEmpty)
            Container(
              padding: const EdgeInsets.all(UIConstants.paddingMedium),
              decoration: BoxDecoration(
                color: brand.brand.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
                border: Border.all(color: brand.hairline),
              ),
              child: Text(
                'Using automatic server defaults for '
                '${_tabLabels[selectedTab]}. Tap "$autoFillLabel" to customize '
                'every zone bound.',
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  color: muted,
                ),
              ),
            )
          else ...[
            if (isPace)
              Padding(
                padding: const EdgeInsets.only(
                  bottom: UIConstants.paddingSmall,
                ),
                child: Text(
                  'Enter pace as M:SS (e.g. 4:15) or sec/km. Lower is faster.',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeCaption,
                    color: muted,
                  ),
                ),
              ),
            for (var i = 0; i < rows.length; i++) ...[
              _ZoneRowEditor(
                keyPrefix: 'zone-${selectedTab.name}-$i',
                row: rows[i],
                unitLabel: unitLabel,
                isPace: isPace,
              ),
              if (i < rows.length - 1)
                const SizedBox(height: UIConstants.paddingCompact),
            ],
          ],
        ],
      ),
    );
  }
}

class _ZoneTabBar extends StatelessWidget {
  const _ZoneTabBar({
    required this.selected,
    required this.hrCustom,
    required this.powerCustom,
    required this.paceCustom,
    required this.onChanged,
  });

  final AthleteZoneEditorTab selected;
  final bool hrCustom;
  final bool powerCustom;
  final bool paceCustom;
  final ValueChanged<AthleteZoneEditorTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final theme = Theme.of(context);

    bool hasCustom(AthleteZoneEditorTab tab) => switch (tab) {
      AthleteZoneEditorTab.hr => hrCustom,
      AthleteZoneEditorTab.power => powerCustom,
      AthleteZoneEditorTab.pace => paceCustom,
    };

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.35,
        ),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(color: brand.hairline),
      ),
      child: Row(
        children: [
          for (final entry in AthleteZonesEditorSection._tabLabels.entries)
            Expanded(
              child: GestureDetector(
                key: ValueKey<String>('zones-tab-${entry.key.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(entry.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: entry.key == selected
                        ? brand.brand
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(
                      AppThemeTokens.radiusInput - 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          entry.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppThemeTokens.fontSizeCaption,
                            fontWeight: entry.key == selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: entry.key == selected
                                ? theme.colorScheme.onPrimary
                                : analyticsTextColor(context),
                          ),
                        ),
                      ),
                      if (hasCustom(entry.key)) ...[
                        const SizedBox(width: 4),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: entry.key == selected
                                ? theme.colorScheme.onPrimary
                                : brand.brand,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ZoneRowEditor extends StatelessWidget {
  const _ZoneRowEditor({
    required this.keyPrefix,
    required this.row,
    required this.unitLabel,
    required this.isPace,
  });

  final String keyPrefix;
  final EditableZoneRow row;
  final String unitLabel;
  final bool isPace;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          row.name,
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            fontWeight: FontWeight.w700,
            color: analyticsTextColor(context),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: AdaptiveTextFormField(
                key: ValueKey<String>('$keyPrefix-min'),
                label: isPace ? 'Faster ($unitLabel)' : 'Min ($unitLabel)',
                placeholder: 'None',
                controller: row.minController,
                keyboardType: isPace
                    ? TextInputType.text
                    : TextInputType.number,
              ),
            ),
            const SizedBox(width: UIConstants.paddingCompact),
            Expanded(
              child: AdaptiveTextFormField(
                key: ValueKey<String>('$keyPrefix-max'),
                label: isPace ? 'Slower ($unitLabel)' : 'Max ($unitLabel)',
                placeholder: 'None',
                controller: row.maxController,
                keyboardType: isPace
                    ? TextInputType.text
                    : TextInputType.number,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/athlete_settings_record.dart';
import 'package:endurain/features/analytics/screens/athlete_settings_editor_screen.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

typedef AthleteSettingsCreateCallback = Future<bool> Function({
  required String effectiveFrom,
  required int maxHr,
  required int restingHr,
  int? lthr,
  int? ftpWatts,
  int? runningThresholdPaceSecKm,
  double? weightKg,
  List<ZoneBoundModel>? hrZones,
  List<ZoneBoundModel>? powerZones,
  List<ZoneBoundModel>? paceZones,
});

typedef AthleteSettingsUpdateCallback = Future<bool> Function(
  String settingsId, {
  required String effectiveFrom,
  required int maxHr,
  required int restingHr,
  int? lthr,
  int? ftpWatts,
  int? runningThresholdPaceSecKm,
  double? weightKg,
  List<ZoneBoundModel>? hrZones,
  List<ZoneBoundModel>? powerZones,
  List<ZoneBoundModel>? paceZones,
  required int version,
});

typedef AthleteSettingsDeleteCallback = Future<bool> Function(String id);

/// Effective-dated physiological thresholds card shown inside the Analytics
/// Fitness tab and `AthleteZonesScreen`, launching the full-screen
/// [AthleteSettingsEditorScreen] to create, edit, and customize zones.
class AthleteSettingsCard extends StatelessWidget {
  const AthleteSettingsCard({
    super.key,
    required this.records,
    required this.isBusy,
    required this.onCreate,
    required this.onUpdate,
    required this.onDelete,
  });

  final List<AthleteSettingsRecord> records;
  final bool isBusy;
  final AthleteSettingsCreateCallback onCreate;
  final AthleteSettingsUpdateCallback onUpdate;
  final AthleteSettingsDeleteCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final muted = analyticsMutedColor(context);

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Athlete Settings',
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeSection,
                        fontWeight: FontWeight.w700,
                        color: analyticsTextColor(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Effective-dated HR, power, pace thresholds & custom zones',
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeCaption,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: UIConstants.paddingCompact),
              AdaptiveButton(
                key: const ValueKey<String>('athlete-settings-add-button'),
                label: 'Add',
                variant: AdaptiveButtonVariant.secondary,
                icon: const AdaptiveIcon(
                  materialIcon: Icons.add,
                  cupertinoIcon: CupertinoIcons.add,
                  size: 18,
                ),
                onPressed: isBusy ? null : () => _openEditor(context),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          if (records.isEmpty)
            Text(
              'No dated threshold profiles yet. Add your Max HR, Resting HR, '
              'LTHR, FTP, or threshold pace to personalize zones and fitness.',
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeCaption,
                color: muted,
              ),
            )
          else
            for (var i = 0; i < records.length; i++) ...[
              if (i > 0)
                Divider(
                  height: UIConstants.paddingStandard,
                  thickness: AppThemeTokens.hairlineWidth,
                  color: brand.hairline,
                ),
              _AthleteSettingsRow(
                record: records[i],
                isLatest: i == 0,
                isBusy: isBusy,
                onEdit: () => _openEditor(context, existing: records[i]),
                onDelete: () => _confirmDelete(context, records[i]),
              ),
            ],
        ],
      ),
    );
  }

  Future<void> _openEditor(
    BuildContext context, {
    AthleteSettingsRecord? existing,
  }) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AthleteSettingsEditorScreen(
          existing: existing,
          onSave: (draft) async {
            if (existing == null) {
              return onCreate(
                effectiveFrom: draft.effectiveFrom,
                maxHr: draft.maxHr,
                restingHr: draft.restingHr,
                lthr: draft.lthr,
                ftpWatts: draft.ftpWatts,
                runningThresholdPaceSecKm: draft.runningThresholdPaceSecKm,
                weightKg: draft.weightKg,
                hrZones: draft.hrZones,
                powerZones: draft.powerZones,
                paceZones: draft.paceZones,
              );
            }
            return onUpdate(
              existing.id,
              effectiveFrom: draft.effectiveFrom,
              maxHr: draft.maxHr,
              restingHr: draft.restingHr,
              lthr: draft.lthr,
              ftpWatts: draft.ftpWatts,
              runningThresholdPaceSecKm: draft.runningThresholdPaceSecKm,
              weightKg: draft.weightKg,
              hrZones: draft.hrZones,
              powerZones: draft.powerZones,
              paceZones: draft.paceZones,
              version: existing.version,
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AthleteSettingsRecord record,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete threshold profile?'),
        content: Text(
          'Remove athlete settings effective from ${record.effectiveFrom}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey<String>(
              'athlete-settings-confirm-delete-button',
            ),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      unawaited(onDelete(record.id));
    }
  }
}

class _AthleteSettingsRow extends StatelessWidget {
  const _AthleteSettingsRow({
    required this.record,
    required this.isLatest,
    required this.isBusy,
    required this.onEdit,
    required this.onDelete,
  });

  final AthleteSettingsRecord record;
  final bool isLatest;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final metrics = <String>[
      'Max HR ${record.maxHr} bpm',
      'Rest ${record.restingHr} bpm',
      if (record.lthr case final lthr?) 'LTHR $lthr bpm',
      if (record.ftpWatts case final ftp?) 'FTP $ftp W',
      if (record.runningThresholdPaceSecKm case final pace?)
        'Pace ${formatAnalyticsPace(pace.toDouble())}',
      if (record.weightKg case final weight?) '${weight.toStringAsFixed(1)} kg',
    ];
    final zoneChips = <({String label, Color color})>[
      if (record.hasCustomHrZones) (label: 'Custom HR Zones', color: brand.hr),
      if (record.hasCustomPowerZones)
        (label: 'Custom Power Zones', color: brand.effort),
      if (record.hasCustomPaceZones)
        (label: 'Custom Pace Zones', color: brand.info),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    record.effectiveFrom,
                    style: TextStyle(
                      fontSize: AppThemeTokens.fontSizeBody,
                      fontWeight: FontWeight.w700,
                      color: analyticsTextColor(context),
                    ),
                  ),
                  if (isLatest) ...[
                    const SizedBox(width: UIConstants.paddingSmall),
                    _CompactChip(label: 'Active', color: brand.brand),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                metrics.join(' · '),
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  color: analyticsMutedColor(context),
                ),
              ),
              if (zoneChips.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final chip in zoneChips)
                      _CompactChip(label: chip.label, color: chip.color),
                  ],
                ),
              ],
            ],
          ),
        ),
        IconButton(
          key: ValueKey<String>('athlete-settings-edit-${record.id}'),
          tooltip: 'Edit settings',
          onPressed: isBusy ? null : onEdit,
          icon: const AdaptiveIcon(
            materialIcon: Icons.edit_outlined,
            cupertinoIcon: CupertinoIcons.pencil,
            size: 18,
          ),
        ),
        IconButton(
          key: ValueKey<String>('athlete-settings-delete-${record.id}'),
          tooltip: 'Delete settings',
          onPressed: isBusy ? null : onDelete,
          icon: AdaptiveIcon(
            materialIcon: Icons.delete_outline,
            cupertinoIcon: CupertinoIcons.trash,
            size: 18,
            color: brand.hr,
          ),
        ),
      ],
    );
  }
}

class _CompactChip extends StatelessWidget {
  const _CompactChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/controllers/edit_activity_controller.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Gear selector dropdown showing active bikes, shoes, and other gear.
class EditActivityGearDropdown extends StatelessWidget {
  const EditActivityGearDropdown({
    super.key,
    required this.controller,
    required this.enabled,
  });

  final EditActivityController controller;
  final bool enabled;

  static IconData _iconForGearType(String type) {
    return switch (type.trim().toLowerCase()) {
      'bike' || '1' => Icons.directions_bike_rounded,
      'shoes' || '2' => Icons.directions_run_rounded,
      'ski' || '5' || 'snowboard' || '6' => Icons.downhill_skiing_rounded,
      _ => Icons.construction_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final currentId = controller.gearId;
    final gears = controller.gears
        .where((g) => g.isActive || g.id == currentId)
        .toList(growable: false);
    final hasCurrentInList =
        currentId == null || gears.any((g) => g.id == currentId);

    return DropdownButtonFormField<String?>(
      key: const ValueKey<String>('edit-activity-gear-dropdown'),
      initialValue: hasCurrentInList ? currentId : null,
      decoration: InputDecoration(
        labelText: 'Gear',
        border: const OutlineInputBorder(),
        suffixIcon: controller.isLoadingGears
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: AdaptiveLoadingIndicator(),
                ),
              )
            : null,
      ),
      items: <DropdownMenuItem<String?>>[
        const DropdownMenuItem<String?>(value: null, child: Text('None')),
        for (final gear in gears)
          DropdownMenuItem<String?>(
            value: gear.id,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_iconForGearType(gear.gearType), size: 16),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    gear.displayLabel,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
      onChanged: enabled ? controller.setGearId : null,
    );
  }
}

/// Expandable privacy toggle card for `EditActivityScreen`.
class EditActivityPrivacySection extends StatelessWidget {
  const EditActivityPrivacySection({
    super.key,
    required this.controller,
    required this.expanded,
    required this.onToggleExpanded,
  });

  final EditActivityController controller;
  final bool expanded;
  final VoidCallback onToggleExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final enabled = !controller.isBusy;

    return Material(
      color: theme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        side: BorderSide(color: brand.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            key: const ValueKey<String>('edit-activity-privacy-toggle'),
            leading: const Icon(Icons.visibility_off_outlined),
            title: const Text('Privacy Controls'),
            subtitle: const Text('Hide specific metrics or map from viewers'),
            trailing: Icon(
              expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
            ),
            onTap: onToggleExpanded,
          ),
          if (expanded) ...[
            Divider(height: 1, color: brand.hairline),
            AdaptiveSwitchListTile(
              title: 'Hide Map',
              value: controller.hideMap,
              onChanged: enabled ? controller.setHideMap : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide HR',
              value: controller.hideHr,
              onChanged: enabled ? controller.setHideHr : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Power',
              value: controller.hidePower,
              onChanged: enabled ? controller.setHidePower : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Speed',
              value: controller.hideSpeed,
              onChanged: enabled ? controller.setHideSpeed : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Pace',
              value: controller.hidePace,
              onChanged: enabled ? controller.setHidePace : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Elevation',
              value: controller.hideElevation,
              onChanged: enabled ? controller.setHideElevation : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Cadence',
              value: controller.hideCadence,
              onChanged: enabled ? controller.setHideCadence : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Location',
              value: controller.hideLocation,
              onChanged: enabled ? controller.setHideLocation : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Start Time',
              value: controller.hideStartTime,
              onChanged: enabled ? controller.setHideStartTime : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Laps',
              value: controller.hideLaps,
              onChanged: enabled ? controller.setHideLaps : null,
            ),
            AdaptiveSwitchListTile(
              title: 'Hide Gear',
              value: controller.hideGear,
              onChanged: enabled ? controller.setHideGear : null,
            ),
          ],
        ],
      ),
    );
  }
}

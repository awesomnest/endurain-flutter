import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/profile/models/profile_models.dart';
import 'package:material_ui/material_ui.dart';

/// Card for editing default activity visibility, discoverability, and hidden
/// activity telemetry fields.
class ProfilePrivacySection extends StatefulWidget {
  const ProfilePrivacySection({
    super.key,
    required this.settings,
    required this.isSaving,
    required this.onSave,
  });

  final UserPrivacySettings settings;
  final bool isSaving;
  final ValueChanged<UserPrivacySettings> onSave;

  @override
  State<ProfilePrivacySection> createState() => _ProfilePrivacySectionState();
}

class _ProfilePrivacySectionState extends State<ProfilePrivacySection> {
  late UserPrivacySettings _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.settings;
  }

  @override
  void didUpdateWidget(covariant ProfilePrivacySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.version != widget.settings.version) {
      _draft = widget.settings;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Default Activity Privacy',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            Text(
              'Default visibility for new activities',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'private', label: Text('Private')),
                ButtonSegment(value: 'followers', label: Text('Followers')),
                ButtonSegment(value: 'public', label: Text('Public')),
              ],
              selected: <String>{_draft.defaultActivityVisibility},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(
                    () => _draft = _draft.copyWith(
                      defaultActivityVisibility: selection.first,
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Discoverable in user search'),
              subtitle: const Text(
                'Allow other users to find you by username',
              ),
              value: _draft.discoverable,
              onChanged: (v) =>
                  setState(() => _draft = _draft.copyWith(discoverable: v)),
            ),
            const Divider(),
            _hideToggle(
              'Hide start time',
              _draft.hideActivityStartTime,
              (v) => _draft.copyWith(hideActivityStartTime: v),
            ),
            _hideToggle(
              'Hide location',
              _draft.hideActivityLocation,
              (v) => _draft.copyWith(hideActivityLocation: v),
            ),
            _hideToggle(
              'Hide map',
              _draft.hideActivityMap,
              (v) => _draft.copyWith(hideActivityMap: v),
            ),
            _hideToggle(
              'Hide heart rate',
              _draft.hideActivityHr,
              (v) => _draft.copyWith(hideActivityHr: v),
            ),
            _hideToggle(
              'Hide power',
              _draft.hideActivityPower,
              (v) => _draft.copyWith(hideActivityPower: v),
            ),
            _hideToggle(
              'Hide cadence',
              _draft.hideActivityCadence,
              (v) => _draft.copyWith(hideActivityCadence: v),
            ),
            _hideToggle(
              'Hide elevation',
              _draft.hideActivityElevation,
              (v) => _draft.copyWith(hideActivityElevation: v),
            ),
            _hideToggle(
              'Hide speed',
              _draft.hideActivitySpeed,
              (v) => _draft.copyWith(hideActivitySpeed: v),
            ),
            _hideToggle(
              'Hide pace',
              _draft.hideActivityPace,
              (v) => _draft.copyWith(hideActivityPace: v),
            ),
            _hideToggle(
              'Hide laps',
              _draft.hideActivityLaps,
              (v) => _draft.copyWith(hideActivityLaps: v),
            ),
            _hideToggle(
              'Hide workout sets & steps',
              _draft.hideActivityWorkoutSetsSteps,
              (v) => _draft.copyWith(hideActivityWorkoutSetsSteps: v),
            ),
            _hideToggle(
              'Hide gear',
              _draft.hideActivityGear,
              (v) => _draft.copyWith(hideActivityGear: v),
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            FilledButton(
              onPressed: widget.isSaving ? null : () => widget.onSave(_draft),
              child: Text(widget.isSaving ? 'Saving...' : 'Save Privacy'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hideToggle(
    String label,
    bool value,
    UserPrivacySettings Function(bool) updater,
  ) {
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: value,
      onChanged: (next) => setState(() => _draft = updater(next)),
    );
  }
}

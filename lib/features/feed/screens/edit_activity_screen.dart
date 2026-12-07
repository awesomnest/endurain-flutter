import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/controllers/edit_activity_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/widgets/edit_activity_sections.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Result returned when [EditActivityScreen] pops after a mutation.
@immutable
class EditActivityResult {
  const EditActivityResult._({this.updated, required this.deleted});

  const EditActivityResult.updated(ServerActivitySummary summary)
    : this._(updated: summary, deleted: false);

  const EditActivityResult.deleted() : this._(deleted: true);

  final ServerActivitySummary? updated;
  final bool deleted;
}

/// Curated sport choices matching backend `ActivityType` enum values.
const List<String> _editableActivityTypes = <String>[
  'run',
  'trail_run',
  'virtual_run',
  'track_run',
  'treadmill_run',
  'ride',
  'gravel_ride',
  'mtb_ride',
  'virtual_ride',
  'indoor_ride',
  'commuting_ride',
  'ebike_ride',
  'ebike_mountain_ride',
  'walk',
  'hike',
  'lap_swimming',
  'open_water_swimming',
  'rowing',
  'strength_training',
  'crossfit',
  'hiit',
  'yoga',
  'alpine_ski',
  'nordic_ski',
  'snowboard',
  'tennis',
  'padel',
  'soccer',
  'kayaking',
  'stand_up_paddling',
  'surf',
  'workout',
];

/// In-app activity editor supporting title, sport, visibility, gear,
/// description, private notes, privacy flags, and activity deletion.
class EditActivityScreen extends StatefulWidget {
  const EditActivityScreen({super.key, this.controller, this.createController})
    : assert(
        controller != null || createController != null,
        'Pass a controller or a factory for one.',
      );

  final EditActivityController? controller;
  final EditActivityController Function()? createController;

  @override
  State<EditActivityScreen> createState() => _EditActivityScreenState();
}

class _EditActivityScreenState extends State<EditActivityScreen>
    with OwnedControllers {
  late final EditActivityController _controller;
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _privateNotesController;
  bool _privacyExpanded = false;

  static const Map<String, String> _visibilityLabels = <String, String>{
    'public': 'Public',
    'followers': 'Followers',
    'private': 'Private',
  };

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    _nameController = TextEditingController(text: _controller.name);
    _descriptionController = TextEditingController(
      text: _controller.description,
    );
    _privateNotesController = TextEditingController(
      text: _controller.privateNotes,
    );
    unawaited(_controller.loadGears());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _privateNotesController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final updated = await _controller.save();
    if (updated != null && mounted) {
      Navigator.of(context).pop(EditActivityResult.updated(updated));
    }
  }

  Future<void> _handleDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Activity'),
        content: Text(
          'Permanently delete "${_controller.initial.name}"? '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final deleted = await _controller.delete();
    if (deleted && mounted) {
      Navigator.of(context).pop(const EditActivityResult.deleted());
    }
  }

  Future<void> _pickActivityType() async {
    final options = <String>[
      if (!_editableActivityTypes.contains(_controller.activityType))
        _controller.activityType,
      ..._editableActivityTypes,
    ];
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView.builder(
          itemCount: options.length,
          itemBuilder: (_, index) {
            final type = options[index];
            final sport = presentFeedSport(type);
            final selected = type == _controller.activityType;
            return ListTile(
              leading: Icon(sport.icon),
              title: Text(sport.label),
              trailing: selected ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(sheetContext).pop(type),
            );
          },
        ),
      ),
    );
    if (chosen != null) {
      _controller.setActivityType(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final brand = BrandColors.of(context);
        final sport = presentFeedSport(_controller.activityType);

        return AdaptiveScaffold(
          title: 'Edit Activity',
          actions: [
            TextButton(
              onPressed: _controller.isBusy ? null : _handleSave,
              child: _controller.isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: AdaptiveLoadingIndicator(),
                    )
                  : const Text('Save'),
            ),
          ],
          body: ListView(
            padding: readableContentPadding(context),
            children: [
              if (_controller.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(UIConstants.paddingMedium),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(
                      AppThemeTokens.radiusInput,
                    ),
                  ),
                  child: Text(
                    _controller.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
                const SizedBox(height: UIConstants.paddingMedium),
              ],
              _FormCard(
                children: [
                  TextField(
                    key: const ValueKey<String>('edit-activity-name-field'),
                    controller: _nameController,
                    enabled: !_controller.isBusy,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Activity Name',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: _controller.setName,
                  ),
                  const SizedBox(height: UIConstants.paddingMedium),
                  InkWell(
                    key: const ValueKey<String>('edit-activity-type-picker'),
                    borderRadius: BorderRadius.circular(
                      AppThemeTokens.radiusInput,
                    ),
                    onTap: _controller.isBusy ? null : _pickActivityType,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Activity Type',
                        border: OutlineInputBorder(),
                      ),
                      child: Row(
                        children: [
                          Icon(sport.icon, size: 18, color: brand.brand),
                          const SizedBox(width: 8),
                          Expanded(child: Text(sport.label)),
                          const Icon(Icons.keyboard_arrow_down_rounded),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: UIConstants.paddingMedium),
                  Text(
                    'Visibility',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  AdaptiveSegmentedControl<String>(
                    labels: _visibilityLabels,
                    selected: _controller.visibility,
                    onChanged: (value) {
                      if (!_controller.isBusy) {
                        _controller.setVisibility(value);
                      }
                    },
                  ),
                  const SizedBox(height: UIConstants.paddingMedium),
                  EditActivityGearDropdown(
                    controller: _controller,
                    enabled: !_controller.isBusy,
                  ),
                ],
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              _FormCard(
                children: [
                  TextField(
                    key: const ValueKey<String>(
                      'edit-activity-description-field',
                    ),
                    controller: _descriptionController,
                    enabled: !_controller.isBusy,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Add notes visible to viewers…',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: _controller.setDescription,
                  ),
                  const SizedBox(height: UIConstants.paddingMedium),
                  TextField(
                    key: const ValueKey<String>(
                      'edit-activity-private-notes-field',
                    ),
                    controller: _privateNotesController,
                    enabled: !_controller.isBusy,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Private Notes',
                      hintText: 'Only visible to you…',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: _controller.setPrivateNotes,
                  ),
                ],
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              EditActivityPrivacySection(
                controller: _controller,
                expanded: _privacyExpanded,
                onToggleExpanded: () =>
                    setState(() => _privacyExpanded = !_privacyExpanded),
              ),
              const SizedBox(height: UIConstants.paddingStandard),
              AdaptiveButton(
                label: 'Save Changes',
                expand: true,
                icon: _controller.isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: AdaptiveLoadingIndicator(),
                      )
                    : null,
                onPressed: _controller.isBusy ? null : _handleSave,
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              OutlinedButton.icon(
                key: const ValueKey<String>('edit-activity-delete-button'),
                onPressed: _controller.isBusy ? null : _handleDelete,
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  side: BorderSide(color: theme.colorScheme.error),
                ),
                icon: _controller.isDeleting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: AdaptiveLoadingIndicator(),
                      )
                    : const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete Activity'),
              ),
              const SizedBox(height: UIConstants.paddingLarge),
            ],
          ),
        );
      },
    );
  }
}

class _FormCard extends StatelessWidget {
  const _FormCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return Material(
      color: theme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        side: BorderSide(color: brand.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

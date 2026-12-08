import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/features/goals/models/goal_models.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a bottom sheet to create or edit a [UserGoal] and returns a validated
/// [UserGoalDraft], or `null` if cancelled.
Future<UserGoalDraft?> showGoalEditorSheet(
  BuildContext context, {
  UserGoal? initial,
  bool isImperial = false,
}) {
  return showModalBottomSheet<UserGoalDraft>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: _GoalEditorSheet(initial: initial, isImperial: isImperial),
    ),
  );
}

class _GoalEditorSheet extends StatefulWidget {
  const _GoalEditorSheet({this.initial, required this.isImperial});

  final UserGoal? initial;
  final bool isImperial;

  @override
  State<_GoalEditorSheet> createState() => _GoalEditorSheetState();
}

class _GoalEditorSheetState extends State<_GoalEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late GoalInterval _interval;
  late GoalActivityType _activityType;
  late GoalType _goalType;

  final _singleValueController = TextEditingController();
  final _hoursController = TextEditingController();
  final _minutesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final existing = widget.initial;
    _interval = existing?.interval ?? GoalInterval.weekly;
    _activityType = existing?.activityType ?? GoalActivityType.run;
    _goalType = existing?.goalType ?? GoalType.distance;
    _seedInitialFields(existing);
  }

  void _seedInitialFields(UserGoal? existing) {
    if (existing == null) return;
    switch (existing.goalType) {
      case GoalType.distance:
        final meters = existing.goalDistance ?? 0;
        final display = widget.isImperial
            ? UnitConversions.metersToMiles(meters.toDouble())
            : UnitConversions.metersToKilometers(meters.toDouble());
        _singleValueController.text = display.toStringAsFixed(1);
      case GoalType.duration:
        final seconds = existing.goalDuration ?? 0;
        _hoursController.text = '${seconds ~/ 3600}';
        _minutesController.text = '${(seconds % 3600) ~/ 60}';
      case GoalType.elevation:
        final meters = existing.goalElevation ?? 0;
        final display = widget.isImperial
            ? UnitConversions.metersToFeet(meters.toDouble()).round()
            : meters;
        _singleValueController.text = '$display';
      case GoalType.calories:
        _singleValueController.text = '${existing.goalCalories ?? 0}';
      case GoalType.activities:
        _singleValueController.text = '${existing.goalActivitiesNumber ?? 0}';
    }
  }

  @override
  void dispose() {
    _singleValueController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  void _onGoalTypeChanged(GoalType next) {
    if (_goalType == next) return;
    setState(() {
      _goalType = next;
      _singleValueController.clear();
      _hoursController.clear();
      _minutesController.clear();
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final draft = _buildDraft();
    if (draft == null) return;
    Navigator.of(context).pop(draft);
  }

  UserGoalDraft? _buildDraft() {
    switch (_goalType) {
      case GoalType.distance:
        final parsed = double.tryParse(_singleValueController.text.trim()) ?? 0;
        final meters = widget.isImperial
            ? (parsed * UnitConversions.metersPerMile).round()
            : (parsed * UnitConversions.metersPerKilometer).round();
        if (meters <= 0) return null;
        return UserGoalDraft(
          interval: _interval,
          activityType: _activityType,
          goalType: _goalType,
          goalDistance: meters,
        );
      case GoalType.duration:
        final hours = int.tryParse(_hoursController.text.trim()) ?? 0;
        final minutes = int.tryParse(_minutesController.text.trim()) ?? 0;
        final seconds = (hours * 3600) + (minutes * 60);
        if (seconds <= 0) return null;
        return UserGoalDraft(
          interval: _interval,
          activityType: _activityType,
          goalType: _goalType,
          goalDuration: seconds,
        );
      case GoalType.elevation:
        final parsed = double.tryParse(_singleValueController.text.trim()) ?? 0;
        final meters = widget.isImperial
            ? (parsed * UnitConversions.metersPerFoot).round()
            : parsed.round();
        if (meters <= 0) return null;
        return UserGoalDraft(
          interval: _interval,
          activityType: _activityType,
          goalType: _goalType,
          goalElevation: meters,
        );
      case GoalType.calories:
        final kcal = int.tryParse(_singleValueController.text.trim()) ?? 0;
        if (kcal <= 0) return null;
        return UserGoalDraft(
          interval: _interval,
          activityType: _activityType,
          goalType: _goalType,
          goalCalories: kcal,
        );
      case GoalType.activities:
        final count = int.tryParse(_singleValueController.text.trim()) ?? 0;
        if (count <= 0) return null;
        return UserGoalDraft(
          interval: _interval,
          activityType: _activityType,
          goalType: _goalType,
          goalActivitiesNumber: count,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEdit = widget.initial != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(UIConstants.paddingStandard),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEdit ? 'Edit Goal' : 'New Goal',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            Text('Interval', style: theme.textTheme.labelLarge),
            const SizedBox(height: UIConstants.paddingCompact),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in GoalInterval.values)
                  ChoiceChip(
                    label: Text(item.label),
                    selected: _interval == item,
                    onSelected: (_) => setState(() => _interval = item),
                  ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingStandard),
            Text('Activity', style: theme.textTheme.labelLarge),
            const SizedBox(height: UIConstants.paddingCompact),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final sport in GoalActivityType.values)
                  ChoiceChip(
                    avatar: Icon(sport.icon, size: 16),
                    label: Text(sport.label),
                    selected: _activityType == sport,
                    onSelected: (_) => setState(() => _activityType = sport),
                  ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingStandard),
            Text('Metric', style: theme.textTheme.labelLarge),
            const SizedBox(height: UIConstants.paddingCompact),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final metric in GoalType.values)
                  ChoiceChip(
                    label: Text(metric.label),
                    selected: _goalType == metric,
                    onSelected: (_) => _onGoalTypeChanged(metric),
                  ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingStandard),
            _buildTargetInputs(),
            const SizedBox(height: UIConstants.paddingLarge),
            FilledButton(
              onPressed: _submit,
              child: Text(isEdit ? 'Save Changes' : 'Create Goal'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTargetInputs() {
    if (_goalType == GoalType.duration) {
      return Row(
        children: [
          Expanded(
            child: TextFormField(
              controller: _hoursController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Hours',
                border: OutlineInputBorder(),
              ),
              validator: (_) => _validateDuration(),
            ),
          ),
          const SizedBox(width: UIConstants.paddingMedium),
          Expanded(
            child: TextFormField(
              controller: _minutesController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Minutes',
                border: OutlineInputBorder(),
              ),
              validator: (_) => _validateDuration(),
            ),
          ),
        ],
      );
    }

    final (label, suffix, allowDecimal) = switch (_goalType) {
      GoalType.distance => (
        'Target Distance',
        widget.isImperial ? 'mi' : 'km',
        true,
      ),
      GoalType.elevation => (
        'Target Elevation Gain',
        widget.isImperial ? 'ft' : 'm',
        false,
      ),
      GoalType.calories => ('Target Calories', 'kcal', false),
      GoalType.activities => ('Target Activities', 'count', false),
      GoalType.duration => ('', '', false),
    };

    return TextFormField(
      controller: _singleValueController,
      keyboardType: TextInputType.numberWithOptions(decimal: allowDecimal),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        final raw = value?.trim() ?? '';
        final parsed = allowDecimal
            ? double.tryParse(raw)
            : int.tryParse(raw)?.toDouble();
        if (parsed == null || parsed <= 0) {
          return 'Enter a value greater than 0';
        }
        return null;
      },
    );
  }

  String? _validateDuration() {
    final hours = int.tryParse(_hoursController.text.trim()) ?? 0;
    final minutes = int.tryParse(_minutesController.text.trim()) ?? 0;
    if (hours < 0 || minutes < 0 || minutes >= 60) {
      return 'Invalid time';
    }
    if ((hours * 3600) + (minutes * 60) <= 0) {
      return 'Must be > 0';
    }
    return null;
  }
}

import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/goals/controllers/goals_controller.dart';
import 'package:endurain/features/goals/models/goal_models.dart';
import 'package:endurain/features/goals/widgets/goal_editor_sheet.dart';
import 'package:endurain/features/goals/widgets/goal_progress_card.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Displays active goal progress alongside a filterable management list of all
/// configured goals.
class GoalsScreen extends StatefulWidget {
  const GoalsScreen({
    super.key,
    this.controller,
    this.createController,
    this.isImperial = false,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final GoalsController? controller;
  final GoalsController Function()? createController;
  final bool isImperial;

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> with OwnedControllers {
  late final GoalsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.load());
  }

  Future<void> _openEditor([UserGoal? existing]) async {
    final draft = await showGoalEditorSheet(
      context,
      initial: existing,
      isImperial: widget.isImperial,
    );
    if (draft == null || !mounted) return;
    final ok = existing == null
        ? await _controller.createGoal(draft)
        : await _controller.updateGoal(existing, draft);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (existing == null ? 'Goal created' : 'Goal updated')
              : 'Could not save goal',
        ),
      ),
    );
  }

  Future<void> _confirmDelete(UserGoal goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete goal?'),
        content: Text(
          'Remove ${goal.interval.label.toLowerCase()} '
          '${goal.activityType.label.toLowerCase()} '
          '${goal.goalType.label.toLowerCase()} goal?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await _controller.deleteGoal(goal);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Goal deleted' : 'Could not delete goal'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final isSaving = _controller.isSaving;
        return AdaptiveScaffold(
          title: 'Goals',
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: isSaving ? null : _controller.load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          floatingActionButton: FloatingActionButton.extended(
            onPressed: isSaving ? null : _openEditor,
            icon: const Icon(Icons.add_rounded),
            label: const Text('New Goal'),
          ),
          body: _buildBody(context),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_controller.isLoading &&
        _controller.goals.isEmpty &&
        _controller.progress.isEmpty) {
      return const Center(child: AdaptiveLoadingIndicator());
    }
    return RefreshIndicator(
      onRefresh: _controller.load,
      child: ListView(
        padding: readableContentPadding(context).copyWith(bottom: 96),
        children: [
          if (_controller.error != null) ...[
            _ErrorBanner(
              message: 'Could not load goals. Pull to retry.',
              onRetry: _controller.load,
            ),
            const SizedBox(height: UIConstants.paddingStandard),
          ],
          _buildProgressSection(context),
          const SizedBox(height: UIConstants.paddingLarge),
          _buildManageSection(context),
        ],
      ),
    );
  }

  Widget _buildProgressSection(BuildContext context) {
    final theme = Theme.of(context);
    final items = _controller.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Active Progress',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        if (items.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(UIConstants.paddingStandard),
              child: Text(
                'No active goals yet. Tap "New Goal" to set your first target.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final item in items) ...[
            GoalProgressCard(
              progress: item,
              isImperial: widget.isImperial,
            ),
            const SizedBox(height: UIConstants.paddingMedium),
          ],
      ],
    );
  }

  Widget _buildManageSection(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _controller.filteredGoals;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Manage Goals (${filtered.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (_controller.hasActiveFilters)
              TextButton(
                onPressed: _controller.clearFilters,
                child: const Text('Clear filters'),
              ),
          ],
        ),
        const SizedBox(height: UIConstants.paddingCompact),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final interval in GoalInterval.values) ...[
                FilterChip(
                  label: Text(interval.label),
                  selected: _controller.intervalFilter == interval,
                  onSelected: (selected) => _controller.setIntervalFilter(
                    selected ? interval : null,
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final sport in GoalActivityType.values) ...[
                FilterChip(
                  avatar: Icon(sport.icon, size: 16),
                  label: Text(sport.label),
                  selected: _controller.activityTypeFilter == sport,
                  onSelected: (selected) => _controller.setActivityTypeFilter(
                    selected ? sport : null,
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final metric in GoalType.values) ...[
                FilterChip(
                  label: Text(metric.label),
                  selected: _controller.goalTypeFilter == metric,
                  onSelected: (selected) => _controller.setGoalTypeFilter(
                    selected ? metric : null,
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        if (filtered.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(UIConstants.paddingStandard),
              child: Text(
                _controller.hasActiveFilters
                    ? 'No goals match the selected filters.'
                    : 'No configured goals.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < filtered.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _GoalRow(
                    goal: filtered[i],
                    isImperial: widget.isImperial,
                    onEdit: _controller.isSaving
                        ? null
                        : () => _openEditor(filtered[i]),
                    onDelete: _controller.isSaving
                        ? null
                        : () => _confirmDelete(filtered[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({
    required this.goal,
    required this.isImperial,
    required this.onEdit,
    required this.onDelete,
  });

  final UserGoal goal;
  final bool isImperial;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final targetLabel = formatGoalValue(
      goal.goalType,
      goal.targetValue,
      isImperial: isImperial,
    );
    return ListTile(
      leading: Icon(goal.activityType.icon),
      title: Text('${goal.activityType.label} · ${goal.goalType.label}'),
      subtitle: Text('${goal.interval.label} target: $targetLabel'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Edit',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.errorContainer,
      child: ListTile(
        leading: Icon(Icons.error_outline_rounded, color: colors.error),
        title: Text(message, style: TextStyle(color: colors.onErrorContainer)),
        trailing: TextButton(onPressed: onRetry, child: const Text('Retry')),
      ),
    );
  }
}

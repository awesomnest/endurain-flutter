import 'package:endurain/features/goals/models/goal_models.dart';
import 'package:endurain/features/goals/services/goals_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// State controller for user fitness goals and active period progress.
class GoalsController extends SafeNotifier {
  GoalsController({required GoalsService service}) : _service = service;

  final GoalsService _service;

  List<UserGoal> _goals = const <UserGoal>[];
  List<UserGoalProgress> _progress = const <UserGoalProgress>[];
  bool _isLoading = false;
  bool _isSaving = false;
  Object? _error;

  GoalInterval? _intervalFilter;
  GoalActivityType? _activityTypeFilter;
  GoalType? _goalTypeFilter;

  List<UserGoal> get goals => _goals;
  List<UserGoalProgress> get progress => _progress;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  Object? get error => _error;
  GoalInterval? get intervalFilter => _intervalFilter;
  GoalActivityType? get activityTypeFilter => _activityTypeFilter;
  GoalType? get goalTypeFilter => _goalTypeFilter;

  bool get hasActiveFilters =>
      _intervalFilter != null ||
      _activityTypeFilter != null ||
      _goalTypeFilter != null;

  List<UserGoal> get filteredGoals {
    return _goals.where((goal) {
      if (_intervalFilter != null && goal.interval != _intervalFilter) {
        return false;
      }
      if (_activityTypeFilter != null &&
          goal.activityType != _activityTypeFilter) {
        return false;
      }
      if (_goalTypeFilter != null && goal.goalType != _goalTypeFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notify();
    try {
      final results = await Future.wait<Object>([
        _service.listGoals(),
        _service.listGoalProgress(),
      ]);
      _goals = results[0] as List<UserGoal>;
      _progress = results[1] as List<UserGoalProgress>;
    } catch (error) {
      _error = error;
    } finally {
      _isLoading = false;
      notify();
    }
  }

  void setIntervalFilter(GoalInterval? value) {
    if (_intervalFilter == value) return;
    _intervalFilter = value;
    notify();
  }

  void setActivityTypeFilter(GoalActivityType? value) {
    if (_activityTypeFilter == value) return;
    _activityTypeFilter = value;
    notify();
  }

  void setGoalTypeFilter(GoalType? value) {
    if (_goalTypeFilter == value) return;
    _goalTypeFilter = value;
    notify();
  }

  void clearFilters() {
    if (!hasActiveFilters) return;
    _intervalFilter = null;
    _activityTypeFilter = null;
    _goalTypeFilter = null;
    notify();
  }

  Future<bool> createGoal(UserGoalDraft draft) async {
    _isSaving = true;
    _error = null;
    notify();
    try {
      final created = await _service.createGoal(draft);
      _goals = [..._goals, created];
      notify();
      await _refreshProgressQuietly();
      return true;
    } catch (error) {
      _error = error;
      notify();
      return false;
    } finally {
      _isSaving = false;
      notify();
    }
  }

  Future<bool> updateGoal(UserGoal existing, UserGoalDraft draft) async {
    _isSaving = true;
    _error = null;
    notify();
    try {
      final updated = await _service.updateGoal(
        existing.id,
        draft,
        existing.version,
      );
      _goals = [
        for (final item in _goals)
          if (item.id == updated.id) updated else item,
      ];
      notify();
      await _refreshProgressQuietly();
      return true;
    } catch (error) {
      _error = error;
      notify();
      return false;
    } finally {
      _isSaving = false;
      notify();
    }
  }

  Future<bool> deleteGoal(UserGoal goal) async {
    final previousGoals = _goals;
    final previousProgress = _progress;
    _goals = _goals.where((item) => item.id != goal.id).toList();
    _progress = _progress.where((item) => item.goalId != goal.id).toList();
    _error = null;
    notify();
    try {
      await _service.deleteGoal(goal.id, goal.version);
      return true;
    } catch (error) {
      _goals = previousGoals;
      _progress = previousProgress;
      _error = error;
      notify();
      return false;
    }
  }

  Future<void> _refreshProgressQuietly() async {
    try {
      _progress = await _service.listGoalProgress();
      notify();
    } catch (_) {
      // Keep current list; next full refresh will reconcile.
    }
  }
}

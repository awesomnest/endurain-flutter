import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/goals/controllers/goals_controller.dart';
import 'package:endurain/features/goals/models/goal_models.dart';
import 'package:endurain/features/goals/screens/goals_screen.dart';
import 'package:endurain/features/goals/services/goals_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeGoalsApiClient extends ApiClient {
  String? lastEndpoint;
  Map<String, dynamic>? lastBody;
  Map<String, String>? lastHeaders;
  String? lastMethod;

  Map<String, dynamic> Function(String method, String endpoint)? onRequest;

  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    lastMethod = 'GET';
    lastEndpoint = endpoint;
    lastHeaders = extraHeaders;
    return onRequest!('GET', endpoint);
  }

  @override
  Future<Map<String, dynamic>> postJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    lastMethod = 'POST';
    lastEndpoint = endpoint;
    lastBody = body;
    lastHeaders = extraHeaders;
    return onRequest!('POST', endpoint);
  }

  @override
  Future<Map<String, dynamic>> putJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    lastMethod = 'PUT';
    lastEndpoint = endpoint;
    lastBody = body;
    lastHeaders = extraHeaders;
    return onRequest!('PUT', endpoint);
  }

  @override
  Future<void> delete(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    lastMethod = 'DELETE';
    lastEndpoint = endpoint;
    lastHeaders = extraHeaders;
    onRequest?.call('DELETE', endpoint);
  }
}

void main() {
  group('Goal models & draft validation', () {
    test('validates matching target field > 0 and rejects mismatched fields', () {
      const valid = UserGoalDraft(
        interval: GoalInterval.weekly,
        activityType: GoalActivityType.run,
        goalType: GoalType.distance,
        goalDistance: 50000,
      );
      expect(valid.toJson(), {
        'interval': 'weekly',
        'activity_type': 'run',
        'goal_type': 'distance',
        'goal_distance': 50000,
      });

      const zeroTarget = UserGoalDraft(
        interval: GoalInterval.weekly,
        activityType: GoalActivityType.run,
        goalType: GoalType.distance,
        goalDistance: 0,
      );
      expect(() => zeroTarget.toJson(), throwsArgumentError);

      const extraTarget = UserGoalDraft(
        interval: GoalInterval.weekly,
        activityType: GoalActivityType.run,
        goalType: GoalType.distance,
        goalDistance: 10000,
        goalCalories: 500,
      );
      expect(() => extraTarget.toJson(), throwsArgumentError);
    });

    test('formats metric and imperial goal values', () {
      expect(formatGoalValue(GoalType.distance, 10000), '10.0 km');
      expect(
        formatGoalValue(GoalType.distance, 16093, isImperial: true),
        '10.0 mi',
      );
      expect(formatGoalValue(GoalType.duration, 5400), '1h 30m');
      expect(formatGoalValue(GoalType.elevation, 1000), '1000 m');
      expect(formatGoalValue(GoalType.calories, 2500), '2500 kcal');
      expect(formatGoalValue(GoalType.activities, 1), '1 activity');
    });
  });

  group('GoalsService & GoalsController', () {
    test('CRUD sends If-Match on update and delete, filters cleanly', () async {
      final api = _FakeGoalsApiClient();
      api.onRequest = (method, endpoint) {
        if (method == 'GET' && endpoint.contains('/results')) {
          return {
            'items': [
              {
                'goal_id': 'g-1',
                'interval': 'weekly',
                'activity_type': 'run',
                'goal_type': 'distance',
                'start_date': '2026-06-01',
                'end_date': '2026-06-07',
                'percentage_completed': 100,
                'total_distance': 52000,
                'goal_distance': 50000,
              },
            ],
          };
        }
        if (method == 'GET') {
          return {
            'items': [
              {
                'id': 'g-1',
                'user_id': 'u-1',
                'version': 3,
                'interval': 'weekly',
                'activity_type': 'run',
                'goal_type': 'distance',
                'goal_distance': 50000,
              },
            ],
          };
        }
        if (method == 'PUT') {
          return {
            'id': 'g-1',
            'user_id': 'u-1',
            'version': 4,
            'interval': 'weekly',
            'activity_type': 'run',
            'goal_type': 'distance',
            'goal_distance': 60000,
          };
        }
        return <String, dynamic>{};
      };

      final controller = GoalsController(service: GoalsService(apiClient: api));
      await controller.load();

      expect(controller.goals, hasLength(1));
      expect(controller.progress, hasLength(1));
      expect(controller.progress.single.isCompleted, isTrue);

      controller.setActivityTypeFilter(GoalActivityType.bike);
      expect(controller.filteredGoals, isEmpty);
      controller.clearFilters();
      expect(controller.filteredGoals, hasLength(1));

      final updated = await controller.updateGoal(
        controller.goals.single,
        const UserGoalDraft(
          interval: GoalInterval.weekly,
          activityType: GoalActivityType.run,
          goalType: GoalType.distance,
          goalDistance: 60000,
        ),
      );
      expect(updated, isTrue);
      expect(controller.goals.single.version, 4);

      final deleted = await controller.deleteGoal(controller.goals.single);
      expect(deleted, isTrue);
      expect(api.lastMethod, 'DELETE');
      expect(api.lastHeaders?['If-Match'], '"4"');
      expect(controller.goals, isEmpty);
    });
  });

  testWidgets('GoalsScreen renders active progress and management list', (
    tester,
  ) async {
    final api = _FakeGoalsApiClient()
      ..onRequest = (method, endpoint) {
        if (endpoint.contains('/results')) {
          return {
            'items': [
              {
                'goal_id': 'g-1',
                'interval': 'weekly',
                'activity_type': 'run',
                'goal_type': 'distance',
                'start_date': '2026-06-01',
                'end_date': '2026-06-07',
                'percentage_completed': 80,
                'total_distance': 40000,
                'goal_distance': 50000,
              },
            ],
          };
        }
        return {
          'items': [
            {
              'id': 'g-1',
              'user_id': 'u-1',
              'version': 1,
              'interval': 'weekly',
              'activity_type': 'run',
              'goal_type': 'distance',
              'goal_distance': 50000,
            },
          ],
        };
      };

    final controller = GoalsController(service: GoalsService(apiClient: api));
    await tester.pumpWidget(
      MaterialApp(home: GoalsScreen(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Active Progress'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('40.0 km / 50.0 km'), findsOneWidget);
    expect(find.text('Manage Goals (1)'), findsOneWidget);
  });
}

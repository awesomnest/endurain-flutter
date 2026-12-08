import 'package:endurain/core/config/api_endpoints.dart';
import 'package:endurain/core/constants/api_constants.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/goals/models/goal_models.dart';

/// Authenticated HTTP service for `/api/v1/profile/goals*`.
class GoalsService {
  GoalsService({
    required ApiClient apiClient,
    ApiEndpoints endpoints = ApiEndpoints.defaults,
  }) : _apiClient = apiClient,
       _endpoints = endpoints;

  final ApiClient _apiClient;
  final ApiEndpoints _endpoints;

  Future<List<UserGoal>> listGoals({
    GoalInterval? interval,
    GoalActivityType? activityType,
    GoalType? goalType,
    int pageNumber = 1,
    int numRecords = 100,
  }) async {
    final query = <String, String>{
      'page_number': '$pageNumber',
      'num_records': '$numRecords',
      if (interval != null) 'interval': interval.apiValue,
      if (activityType != null) 'activity_type': activityType.apiValue,
      if (goalType != null) 'goal_type': goalType.apiValue,
    };
    final endpoint = Uri(
      path: _endpoints.goalsEndpoint,
      queryParameters: query,
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, UserGoal.fromJson);
  }

  Future<List<UserGoalProgress>> listGoalProgress({
    int pageNumber = 1,
    int numRecords = 100,
  }) async {
    final endpoint = Uri(
      path: _endpoints.goalsResultsEndpoint,
      queryParameters: {
        'page_number': '$pageNumber',
        'num_records': '$numRecords',
      },
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, UserGoalProgress.fromJson);
  }

  Future<UserGoal> createGoal(UserGoalDraft draft) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.goalsEndpoint,
      body: draft.toJson(),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return UserGoal.fromJson(json);
  }

  Future<UserGoal> updateGoal(
    String goalId,
    UserGoalDraft draft,
    int version,
  ) async {
    final json = await _apiClient.putJsonObject(
      _endpoints.goalEndpoint(goalId),
      body: draft.toJson(),
      extraHeaders: {ApiConstants.ifMatchHeader: '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return UserGoal.fromJson(json);
  }

  Future<void> deleteGoal(String goalId, int version) async {
    await _apiClient.delete(
      _endpoints.goalEndpoint(goalId),
      extraHeaders: {ApiConstants.ifMatchHeader: '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  List<T> _parseItems<T>(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final rawItems = json['items'];
    if (rawItems is! List) return <T>[];
    return [
      for (final item in rawItems)
        if (item is Map<String, dynamic>)
          fromJson(item)
        else if (item is Map)
          fromJson(item.map((k, v) => MapEntry(k.toString(), v))),
    ];
  }
}

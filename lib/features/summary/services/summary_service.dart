import 'package:endurain/core/config/api_endpoints.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/summary/models/summary_models.dart';

/// Authenticated HTTP service for activity summaries and calendar range queries.
class SummaryService {
  SummaryService({
    required ApiClient apiClient,
    ApiEndpoints endpoints = ApiEndpoints.defaults,
  }) : _apiClient = apiClient,
       _endpoints = endpoints;

  final ApiClient _apiClient;
  final ApiEndpoints _endpoints;

  Future<ActivitySummaryData> getSummary({
    required SummaryPeriod period,
    DateTime? date,
    int? year,
    String? activityType,
  }) async {
    final query = <String, String>{
      'period': period.apiValue,
      if (date != null) 'date': _formatIsoDate(date),
      if (year != null) 'year': '$year',
      if (activityType != null && activityType.isNotEmpty)
        'activity_type': activityType,
    };
    final endpoint = Uri(
      path: _endpoints.activitySummariesEndpoint,
      queryParameters: query,
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return ActivitySummaryData.fromJson(period, json);
  }

  Future<List<CalendarDayActivity>> listActivitiesInRange(
    DateTime startDate,
    DateTime endDate, {
    String? activityType,
  }) async {
    final query = <String, String>{
      'start_date': _formatIsoDate(startDate),
      'end_date': _formatIsoDate(endDate),
      'num_records': '200',
      if (activityType != null && activityType.isNotEmpty)
        'activity_type': activityType,
    };
    final endpoint = Uri(
      path: _endpoints.activitiesEndpoint,
      queryParameters: query,
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final items = json['items'];
    if (items is! List) return const <CalendarDayActivity>[];
    return [
      for (final item in items)
        if (item is Map<String, dynamic>)
          CalendarDayActivity.fromJson(item)
        else if (item is Map)
          CalendarDayActivity.fromJson(
            item.map((k, v) => MapEntry(k.toString(), v)),
          ),
    ];
  }

  static String _formatIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

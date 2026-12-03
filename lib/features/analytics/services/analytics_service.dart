import 'package:endurain/core/config/app_config.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';

/// Authenticated HTTP client for the Endurain `/api/v1/analytics/*` endpoints.
class AnalyticsService {
  AnalyticsService({
    required ApiClient apiClient,
    AppConfig config = AppConfig.defaults,
  }) : _apiClient = apiClient,
       _basePath = config.apiBasePath;

  final ApiClient _apiClient;
  final String _basePath;

  /// Fetches daily CTL/ATL/TSB fitness trend points and form classification.
  Future<FitnessTrendData> getFitnessTrend({
    int days = 180,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'fitness-trend',
        queryParameters: {
          'days': '$days',
          'sport_category': sportCategory.apiValue,
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, FitnessTrendData.fromJson);
  }

  /// Fetches aggregated time spent across HR, power, or pace zones.
  Future<ZoneDistributionData> getZoneDistribution({
    int days = 90,
    AnalyticsZoneMetric metric = AnalyticsZoneMetric.hr,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'zones',
        queryParameters: {
          'days': '$days',
          'metric': metric.apiValue,
          'sport_category': sportCategory.apiValue,
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, ZoneDistributionData.fromJson);
  }

  /// Fetches multi-year cumulative day-of-year training progressions.
  Future<YearProgressionsData> getYearProgressions({
    AnalyticsProgressionMetric metric = AnalyticsProgressionMetric.distance,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'year-progressions',
        queryParameters: {
          'metric': metric.apiValue,
          'sport_category': sportCategory.apiValue,
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, YearProgressionsData.fromJson);
  }

  /// Fetches all-time personal records and top effort histories.
  Future<BestEffortsData> getBestEfforts({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'best-efforts',
        queryParameters: {'sport_category': sportCategory.apiValue},
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, BestEffortsData.fromJson);
  }

  /// Fetches simplified encoded GPS tracks for heatmap rendering.
  Future<HeatmapData> getHeatmap({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'heatmap',
        queryParameters: {'sport_category': sportCategory.apiValue},
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, HeatmapData.fromJson);
  }

  /// Lists private GPS segments owned by the signed-in athlete.
  Future<List<PrivateSegmentItem>> listSegments({
    int pageNumber = 1,
    int numRecords = 50,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'segments',
        queryParameters: {
          'page_number': '$pageNumber',
          'num_records': '$numRecords',
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, PrivateSegmentItem.fromJson);
  }

  /// Lists matched historical efforts for a private segment.
  Future<List<SegmentEffortItem>> listSegmentEfforts(
    String segmentId, {
    int pageNumber = 1,
    int numRecords = 25,
  }) async {
    final encodedId = Uri.encodeComponent(segmentId);
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'segments/$encodedId/efforts',
        queryParameters: {
          'page_number': '$pageNumber',
          'num_records': '$numRecords',
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, SegmentEffortItem.fromJson);
  }

  /// Rematches a private GPS segment across candidate historical activities.
  Future<SegmentRematchResult> rematchSegment(String segmentId) async {
    final encodedId = Uri.encodeComponent(segmentId);
    final json = await _apiClient.postJsonObject(
      _endpoint('segments/$encodedId/rematch'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, SegmentRematchResult.fromJson);
  }

  /// Fetches the athlete's Eddington number and progression histogram.
  Future<EddingtonData> getEddington({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.ride,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'eddington',
        queryParameters: {'sport_category': sportCategory.apiValue},
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, EddingtonData.fromJson);
  }

  /// Fetches yearly daily totals and activity streaks.
  Future<CalendarData> getCalendar({
    required int year,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'calendar',
        queryParameters: {
          'year': '$year',
          'sport_category': sportCategory.apiValue,
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, CalendarData.fromJson);
  }

  /// Fetches the Year-in-Review summary for [year].
  Future<RewindData> getRewind({required int year}) async {
    final json = await _apiClient.getJsonObject(
      _endpoint('rewind', queryParameters: {'year': '$year'}),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, RewindData.fromJson);
  }

  /// Recomputes analytics, best efforts, and segment matches for all activities.
  Future<RecomputeResult> recompute() async {
    final json = await _apiClient.postJsonObject(
      _endpoint('recompute'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, RecomputeResult.fromJson);
  }

  String _endpoint(String path, {Map<String, String>? queryParameters}) {
    final normalizedBase = _basePath.endsWith('/')
        ? _basePath.substring(0, _basePath.length - 1)
        : _basePath;
    return Uri(
      path: '$normalizedBase/analytics/$path',
      queryParameters: queryParameters,
    ).toString();
  }

  T _parse<T>(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parser,
  ) {
    try {
      return parser(json);
    } on FormatException catch (error) {
      throw AppException(
        AppErrorCode.unexpectedResponseFormat,
        details: error.message,
        cause: error,
      );
    }
  }

  List<T> _parseItems<T>(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parser,
  ) {
    final rawItems = json['items'];
    if (rawItems is! List<Object?>) {
      throw const AppException(
        AppErrorCode.unexpectedResponseFormat,
        details: 'Missing items list',
      );
    }
    try {
      return [
        for (final item in rawItems)
          if (item is Map<String, dynamic>)
            parser(item)
          else
            throw const FormatException('Expected object in items'),
      ];
    } on FormatException catch (error) {
      throw AppException(
        AppErrorCode.unexpectedResponseFormat,
        details: error.message,
        cause: error,
      );
    }
  }
}

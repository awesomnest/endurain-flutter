import 'package:endurain/core/config/app_config.dart';
import 'package:endurain/core/constants/api_constants.dart';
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
    String? startDate,
    String? endDate,
  }) async {
    final queryParameters = <String, String>{
      'sport_category': sportCategory.apiValue,
      if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
      if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
    };
    final json = await _apiClient.getJsonObject(
      _endpoint('heatmap', queryParameters: queryParameters),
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

  /// Carves a private GPS segment from an activity's map stream waypoints.
  Future<PrivateSegmentItem> createSegment({
    required String activityId,
    required String name,
    String? description,
    required int startIndex,
    required int endIndex,
  }) async {
    final trimmedDescription = description?.trim();
    final json = await _apiClient.postJsonObject(
      _endpoint('segments'),
      body: <String, dynamic>{
        'activity_id': activityId,
        'name': name.trim(),
        'description':
            trimmedDescription != null && trimmedDescription.isNotEmpty
            ? trimmedDescription
            : null,
        'start_index': startIndex,
        'end_index': endIndex,
      },
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, PrivateSegmentItem.fromJson);
  }

  /// Deletes a private GPS segment owned by the signed-in athlete.
  Future<void> deleteSegment(String segmentId) async {
    final encodedId = Uri.encodeComponent(segmentId);
    await _apiClient.delete(
      _endpoint('segments/$encodedId'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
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

  /// Lists effective-dated athlete threshold profiles, newest effective date
  /// first.
  Future<List<AthleteSettingsRecord>> fetchAthleteSettings({
    int pageNumber = 1,
    int numRecords = 50,
  }) async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        'athlete-settings',
        queryParameters: {
          'page_number': '$pageNumber',
          'num_records': '$numRecords',
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, AthleteSettingsRecord.fromJson);
  }

  /// Creates a new effective-dated athlete threshold profile.
  Future<AthleteSettingsRecord> createAthleteSettings({
    required String effectiveFrom,
    required int maxHr,
    required int restingHr,
    int? lthr,
    int? ftpWatts,
    int? runningThresholdPaceSecKm,
    double? weightKg,
    List<ZoneBoundModel>? hrZones,
    List<ZoneBoundModel>? powerZones,
    List<ZoneBoundModel>? paceZones,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoint('athlete-settings'),
      body: _athleteSettingsBody(
        effectiveFrom: effectiveFrom,
        maxHr: maxHr,
        restingHr: restingHr,
        lthr: lthr,
        ftpWatts: ftpWatts,
        runningThresholdPaceSecKm: runningThresholdPaceSecKm,
        weightKg: weightKg,
        hrZones: hrZones,
        powerZones: powerZones,
        paceZones: paceZones,
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, AthleteSettingsRecord.fromJson);
  }

  /// Replaces an existing athlete threshold profile with optimistic concurrency
  /// via `If-Match: "\"$version\""`.
  Future<AthleteSettingsRecord> updateAthleteSettings(
    String settingsId, {
    required String effectiveFrom,
    required int maxHr,
    required int restingHr,
    int? lthr,
    int? ftpWatts,
    int? runningThresholdPaceSecKm,
    double? weightKg,
    List<ZoneBoundModel>? hrZones,
    List<ZoneBoundModel>? powerZones,
    List<ZoneBoundModel>? paceZones,
    required int version,
  }) async {
    final encodedId = Uri.encodeComponent(settingsId);
    final json = await _apiClient.putJsonObject(
      _endpoint('athlete-settings/$encodedId'),
      body: _athleteSettingsBody(
        effectiveFrom: effectiveFrom,
        maxHr: maxHr,
        restingHr: restingHr,
        lthr: lthr,
        ftpWatts: ftpWatts,
        runningThresholdPaceSecKm: runningThresholdPaceSecKm,
        weightKg: weightKg,
        hrZones: hrZones,
        powerZones: powerZones,
        paceZones: paceZones,
      ),
      extraHeaders: {ApiConstants.ifMatchHeader: '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parse(json, AthleteSettingsRecord.fromJson);
  }

  /// Deletes an effective-dated athlete threshold profile by [settingsId].
  Future<void> deleteAthleteSettings(String settingsId) async {
    final encodedId = Uri.encodeComponent(settingsId);
    await _apiClient.delete(
      _endpoint('athlete-settings/$encodedId'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  Map<String, dynamic> _athleteSettingsBody({
    required String effectiveFrom,
    required int maxHr,
    required int restingHr,
    int? lthr,
    int? ftpWatts,
    int? runningThresholdPaceSecKm,
    double? weightKg,
    List<ZoneBoundModel>? hrZones,
    List<ZoneBoundModel>? powerZones,
    List<ZoneBoundModel>? paceZones,
  }) {
    List<Map<String, dynamic>>? serializeZones(List<ZoneBoundModel>? zones) {
      if (zones == null || zones.isEmpty) return null;
      return <Map<String, dynamic>>[for (final z in zones) z.toJson()];
    }

    return <String, dynamic>{
      'effective_from': effectiveFrom,
      'max_hr': maxHr,
      'resting_hr': restingHr,
      'lthr': lthr,
      'ftp_watts': ftpWatts,
      'running_threshold_pace_sec_km': runningThresholdPaceSecKm,
      'weight_kg': weightKg,
      'hr_zones_json': serializeZones(hrZones),
      'power_zones_json': serializeZones(powerZones),
      'pace_zones_json': serializeZones(paceZones),
    };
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

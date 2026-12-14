import 'package:endurain/core/config/api_endpoints.dart';
import 'package:endurain/core/constants/api_constants.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/wellness/models/wellness_models.dart';

/// Authenticated HTTP service for `/api/v1/health/*` endpoints, including
/// batch Wear OS health synchronization and the mobile Wellness dashboard.
class WellnessService {
  WellnessService({
    required ApiClient apiClient,
    ApiEndpoints endpoints = ApiEndpoints.defaults,
  }) : _apiClient = apiClient,
       _endpoints = endpoints;

  final ApiClient _apiClient;
  final ApiEndpoints _endpoints;

  /// Uploads one Wear OS daily health batch to `POST /api/v1/health/sync/batch`.
  Future<void> syncHealthBatch(Map<String, dynamic> batch) async {
    await _apiClient.postJsonObject(
      _endpoints.healthSyncBatchEndpoint,
      body: batch,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  Future<List<WellnessStepsRecord>> listSteps({int numRecords = 14}) async {
    final json = await _apiClient.getJsonObject(
      _paged(_endpoints.healthStepsEndpoint, numRecords),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, WellnessStepsRecord.fromJson);
  }

  Future<List<WellnessSleepRecord>> listSleep({int numRecords = 14}) async {
    final json = await _apiClient.getJsonObject(
      _paged(_endpoints.healthSleepEndpoint, numRecords),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, WellnessSleepRecord.fromJson);
  }

  Future<WellnessSleepRecord> getSleepDetail(String sleepId) async {
    final json = await _apiClient.getJsonObject(
      _endpoints.healthSleepDetailEndpoint(sleepId),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return WellnessSleepRecord.fromJson(json);
  }

  Future<List<WellnessWeightRecord>> listWeight({int numRecords = 14}) async {
    final json = await _apiClient.getJsonObject(
      _paged(_endpoints.healthWeightEndpoint, numRecords),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, WellnessWeightRecord.fromJson);
  }

  Future<List<WellnessWaterRecord>> listWater({int numRecords = 14}) async {
    final json = await _apiClient.getJsonObject(
      _paged(_endpoints.healthWaterEndpoint, numRecords),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, WellnessWaterRecord.fromJson);
  }

  Future<WellnessTargets?> getTargets() async {
    final raw = await _apiClient.getJson(
      _endpoints.healthTargetsEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    if (raw is Map<String, dynamic>) {
      return WellnessTargets.fromJson(raw);
    }
    if (raw is Map) {
      return WellnessTargets.fromJson(
        raw.map((k, v) => MapEntry(k.toString(), v)),
      );
    }
    return null;
  }

  Future<WellnessTargets> updateTargets({
    required int version,
    int? steps,
    int? sleepSeconds,
    double? weightKg,
    double? waterMl,
  }) async {
    final body = <String, Object?>{
      'steps': steps,
      'sleep_seconds': sleepSeconds,
      'weight_kg': weightKg,
      'water_ml': waterMl,
    };
    final json = await _apiClient.patchJsonObject(
      _endpoints.healthTargetsEndpoint,
      body: body,
      extraHeaders: {ApiConstants.ifMatchHeader: '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return WellnessTargets.fromJson(json);
  }

  Future<List<WellnessChartPoint>> fetchChart(
    WellnessMetric metric,
    WellnessInterval interval,
  ) async {
    final path = switch (metric) {
      WellnessMetric.steps => _endpoints.healthStepsChartEndpoint,
      WellnessMetric.sleep => _endpoints.healthSleepChartEndpoint,
      WellnessMetric.restingHr => _endpoints.healthRestingHrChartEndpoint,
      WellnessMetric.weight => _endpoints.healthWeightChartEndpoint,
      WellnessMetric.water => _endpoints.healthWaterChartEndpoint,
    };
    final endpoint = Uri(
      path: path,
      queryParameters: {'interval': interval.apiValue},
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final rawPoints = json['points'];
    if (rawPoints is! List) return const <WellnessChartPoint>[];
    return [
      for (final item in rawPoints)
        if (item is Map<String, dynamic>)
          WellnessChartPoint.fromJson(item)
        else if (item is Map)
          WellnessChartPoint.fromJson(
            item.map((k, v) => MapEntry(k.toString(), v)),
          ),
    ];
  }

  Future<WellnessWeightRecord> upsertWeight({
    required String date,
    required double weightKg,
    double? bodyFatPercent,
    WellnessWeightRecord? existing,
  }) async {
    final body = <String, Object?>{
      'weight_kg': weightKg,
      'body_fat_percent': ?bodyFatPercent,
    };
    if (existing != null) {
      final json = await _apiClient.patchJsonObject(
        _endpoints.healthWeightDetailEndpoint(existing.id),
        body: body,
        extraHeaders: {ApiConstants.ifMatchHeader: '"${existing.version}"'},
        failureCode: AppErrorCode.unexpectedResponseFormat,
      );
      return WellnessWeightRecord.fromJson(json);
    }
    final json = await _apiClient.postJsonObject(
      _endpoints.healthWeightEndpoint,
      body: {'date': date, ...body},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return WellnessWeightRecord.fromJson(json);
  }

  Future<WellnessWaterRecord> upsertWater({
    required String date,
    required double amountMl,
    WellnessWaterRecord? existing,
  }) async {
    if (existing != null) {
      final json = await _apiClient.patchJsonObject(
        _endpoints.healthWaterDetailEndpoint(existing.id),
        body: {'amount_ml': amountMl},
        extraHeaders: {ApiConstants.ifMatchHeader: '"${existing.version}"'},
        failureCode: AppErrorCode.unexpectedResponseFormat,
      );
      return WellnessWaterRecord.fromJson(json);
    }
    final json = await _apiClient.postJsonObject(
      _endpoints.healthWaterEndpoint,
      body: {'date': date, 'amount_ml': amountMl},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return WellnessWaterRecord.fromJson(json);
  }

  String _paged(String path, int numRecords) => Uri(
    path: path,
    queryParameters: {'page_number': '1', 'num_records': '$numRecords'},
  ).toString();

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

import 'dart:convert';
import 'dart:math';

import 'package:endurain/core/config/api_endpoints.dart';
import 'package:endurain/core/constants/api_constants.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/core/network/api_response.dart';
import 'package:endurain/core/utils/json_parsing.dart';
import 'package:endurain/features/import/models/import_models.dart';
import 'package:http/http.dart' as http;

/// Authenticated HTTP client for bulk archive imports, server-folder imports,
/// Strava gear CSV imports, and background job polling.
class BulkImportService {
  BulkImportService({
    required ApiClient apiClient,
    ApiEndpoints endpoints = ApiEndpoints.defaults,
    String Function()? generateIdempotencyKey,
  }) : _apiClient = apiClient,
       _endpoints = endpoints,
       _generateIdempotencyKey =
           generateIdempotencyKey ?? _defaultIdempotencyKey;

  static const Duration archiveUploadTimeout = Duration(minutes: 20);
  static const String bulkImportJobKind = 'activity_bulk_import';

  final ApiClient _apiClient;
  final ApiEndpoints _endpoints;
  final String Function() _generateIdempotencyKey;

  /// Uploads a `.zip` archive to `POST /api/v1/activities/bulk-import?source=...`.
  ///
  /// Uses a 20-minute timeout and a fresh `Idempotency-Key`. If the server
  /// responds with `409 Conflict` and identifies an already-running job via
  /// `job_id` or `Content-Location`, fetches and returns that running job.
  Future<BulkImportJob> uploadArchive({
    required String filePath,
    required String filename,
    required BulkImportSource source,
  }) async {
    final endpoint = Uri(
      path: _endpoints.activityBulkImportEndpoint,
      queryParameters: <String, String>{'source': source.apiValue},
    ).toString();
    final streamed = await _apiClient.uploadFile(
      endpoint,
      filePath,
      ApiConstants.activityUploadFieldName,
      idempotencyKey: _generateIdempotencyKey(),
      timeout: archiveUploadTimeout,
    );
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode == 409) {
      final existingJobId = _extractConflictJobId(response);
      if (existingJobId != null) {
        return getJobStatus(existingJobId);
      }
      throw ApiResponse.failure(response, AppErrorCode.activityUploadFailed);
    }
    final json = ApiResponse.decodeOk(
      response,
      AppErrorCode.activityUploadFailed,
      ApiResponse.decodeJsonObject,
    );
    return BulkImportJob.fromJson(json);
  }

  /// Triggers an import from the user's server-side folder via
  /// `POST /api/v1/activities/bulk-import/folder?source=...`.
  ///
  /// If a bulk import is already running (`409`), resumes the active job when
  /// discoverable via `/api/v1/jobs`.
  Future<BulkImportJob> triggerFolderImport(BulkImportSource source) async {
    final endpoint = Uri(
      path: _endpoints.activityBulkImportFolderEndpoint,
      queryParameters: <String, String>{'source': source.apiValue},
    ).toString();
    try {
      final json = await _apiClient.postJsonObject(
        endpoint,
        failureCode: AppErrorCode.activityUploadFailed,
      );
      return BulkImportJob.fromJson(json);
    } on AppException catch (error) {
      if (error.statusCode == 409) {
        final latest = await getLatestBulkImportJob();
        if (latest != null && latest.isActive) {
          return latest;
        }
      }
      rethrow;
    }
  }

  /// Uploads a Strava `bikes.csv` or `shoes.csv` export file to
  /// `POST /api/v1/strava/import/gear?gear_type=...` and returns the imported
  /// gear count.
  Future<int> importStravaGearCsv({
    required String filePath,
    required String filename,
    required GearImportType gearType,
  }) async {
    final endpoint = Uri(
      path: _endpoints.stravaImportGearEndpoint,
      queryParameters: <String, String>{'gear_type': gearType.apiValue},
    ).toString();
    final streamed = await _apiClient.uploadFile(
      endpoint,
      filePath,
      ApiConstants.activityUploadFieldName,
    );
    final response = await http.Response.fromStream(streamed);
    final json = ApiResponse.decodeOk(
      response,
      AppErrorCode.activityUploadFailed,
      ApiResponse.decodeJsonObject,
    );
    return jsonInt(json['imported']) ?? 0;
  }

  /// Fetches the caller's most recent `activity_bulk_import` job, if any.
  Future<BulkImportJob?> getLatestBulkImportJob() async {
    final endpoint = Uri(
      path: _endpoints.jobsEndpoint,
      queryParameters: const <String, String>{
        'kind': bulkImportJobKind,
        'num_records': '1',
      },
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final rawItems = json['items'];
    if (rawItems is! List || rawItems.isEmpty) {
      return null;
    }
    final first = rawItems.first;
    if (first is Map<String, dynamic>) {
      return BulkImportJob.fromJson(first);
    }
    if (first is Map) {
      return BulkImportJob.fromJson(
        first.map((k, v) => MapEntry(k.toString(), v)),
      );
    }
    return null;
  }

  /// Reads the current status of a specific job (`GET /api/v1/jobs/{jobId}`).
  Future<BulkImportJob> getJobStatus(String jobId) async {
    final json = await _apiClient.getJsonObject(
      _endpoints.jobEndpoint(jobId),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return BulkImportJob.fromJson(json);
  }

  String? _extractConflictJobId(http.Response response) {
    final contentLocation = response.headers[ApiConstants.contentLocationHeader];
    if (contentLocation != null && _endpoints.isJobPath(contentLocation)) {
      final segment = contentLocation.split('/').last.trim();
      if (segment.isNotEmpty) return segment;
    }
    try {
      final decoded = json.decode(response.body);
      if (decoded is Map) {
        final jobId = jsonString(decoded['job_id']) ?? jsonString(decoded['id']);
        if (jobId != null && jobId.trim().isNotEmpty) {
          return jobId.trim();
        }
      }
    } catch (_) {
      // Ignore non-JSON bodies; caller falls through to standard error handling.
    }
    return null;
  }

  static String _defaultIdempotencyKey() {
    final rand = Random.secure();
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = [
      for (final b in bytes) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}

import 'package:endurain/core/config/app_config.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/core/network/api_response.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:http/http.dart' as http;

/// Authenticated HTTP client for the Endurain activities feed, combined
/// activity detail, telemetry streams, Elevate analytics, activity editing,
/// active gear listing, and activity photo media management.
class ActivityFeedService {
  ActivityFeedService({
    required ApiClient apiClient,
    Future<String?> Function()? readServerOrigin,
    Future<String?> Function()? readCurrentUserId,
    AppConfig config = AppConfig.defaults,
  }) : _apiClient = apiClient,
       _readServerOrigin = readServerOrigin,
       _readCurrentUserId = readCurrentUserId,
       _basePath = _normalizeBasePath(config.apiBasePath);

  final ApiClient _apiClient;
  final Future<String?> Function()? _readServerOrigin;
  final Future<String?> Function()? _readCurrentUserId;
  final String _basePath;

  /// Reads the currently signed-in server user ID, or `null` when unavailable.
  Future<String?> readCurrentUserId() async {
    final reader = _readCurrentUserId;
    if (reader == null) {
      return null;
    }
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  /// Fetches one keyset-paginated slice of `mine` or `following` activities.
  Future<ActivityFeedSlice> getFeed({
    required FeedScope scope,
    int numRecords = 20,
    String? cursor,
  }) async {
    final query = <String, String>{
      'scope': scope.apiValue,
      'num_records': '$numRecords',
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    };
    final json = await _apiClient.getJsonObject(
      _endpoint('/activities/feed', queryParameters: query),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final origin = await _safeReadOrigin();
    return ActivityFeedSlice.fromJson(
      json,
      resolveAssetUrl: (raw) => resolveAssetUrl(raw, origin: origin),
    );
  }

  /// Fetches the combined activity detail payload (`activity`, `owner`, `laps`,
  /// `sets`, `workout_steps`).
  Future<ServerActivityDetail> getActivityDetail(String activityId) async {
    final encodedId = Uri.encodeComponent(activityId);
    final json = await _apiClient.getJsonObject(
      _endpoint('/activities/$encodedId/detail'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final origin = await _safeReadOrigin();
    return ServerActivityDetail.fromJson(
      json,
      resolveAssetUrl: (raw) => resolveAssetUrl(raw, origin: origin),
    );
  }

  /// Fetches telemetry streams (`map`, `elevation`, `heart_rate`, `power`,
  /// `speed`, `pace`, `cadence`, `temperature`) for an activity.
  Future<ServerActivityStreams> getActivityStreams(
    String activityId, {
    int pageNumber = 1,
    int numRecords = 20,
  }) async {
    final encodedId = Uri.encodeComponent(activityId);
    final json = await _apiClient.getJsonObject(
      _endpoint(
        '/activities/$encodedId/streams',
        queryParameters: <String, String>{
          'page_number': '$pageNumber',
          'num_records': '$numRecords',
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return ServerActivityStreams.fromJson(json);
  }

  /// Fetches computed Elevate physiological analytics for an activity.
  ///
  /// Returns `null` cleanly when the server responds with `404` or `403`.
  Future<ServerActivityAnalytics?> getActivityAnalytics(
    String activityId,
  ) async {
    final encodedId = Uri.encodeComponent(activityId);
    try {
      final json = await _apiClient.getJsonObject(
        _endpoint('/analytics/activities/$encodedId'),
        failureCode: AppErrorCode.unexpectedResponseFormat,
      );
      return ServerActivityAnalytics.fromJson(json);
    } on AppException catch (error) {
      if (error.statusCode == 404 || error.statusCode == 403) {
        return null;
      }
      rethrow;
    }
  }

  /// Applies a partial update to an activity (`PATCH /api/v1/activities/{id}`)
  /// guarded by optimistic concurrency (`If-Match: "\"$version\""`).
  Future<ServerActivitySummary> updateActivity(
    String activityId,
    ActivityEditPatch patch, {
    required int version,
  }) async {
    final encodedId = Uri.encodeComponent(activityId);
    final json = await _apiClient.patchJsonObject(
      _endpoint('/activities/$encodedId'),
      body: patch.toJson(),
      extraHeaders: <String, String>{'If-Match': '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final origin = await _safeReadOrigin();
    return ServerActivitySummary.fromJson(
      json,
      resolveAssetUrl: (raw) => resolveAssetUrl(raw, origin: origin),
    );
  }

  /// Permanently deletes an activity (`DELETE /api/v1/activities/{id}`)
  /// guarded by `If-Match: "\"$version\""`.
  Future<void> deleteActivity(String activityId, {required int version}) async {
    final encodedId = Uri.encodeComponent(activityId);
    await _apiClient.delete(
      _endpoint('/activities/$encodedId'),
      extraHeaders: <String, String>{'If-Match': '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  /// Lists active gear items owned by the signed-in user.
  Future<List<FeedGearOption>> listActiveGears() async {
    final json = await _apiClient.getJsonObject(
      _endpoint(
        '/gears',
        queryParameters: const <String, String>{
          'active': 'true',
          'page_number': '1',
          'num_records': '50',
        },
      ),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final rawItems = json['items'];
    if (rawItems is! List) {
      return const <FeedGearOption>[];
    }
    final gears = <FeedGearOption>[];
    for (final entry in rawItems) {
      if (entry is Map) {
        gears.add(
          FeedGearOption.fromJson(
            entry.map((k, v) => MapEntry(k.toString(), v)),
          ),
        );
      }
    }
    return List<FeedGearOption>.unmodifiable(gears);
  }

  /// Uploads an image file to `POST /api/v1/activities/{id}/media`.
  Future<ActivityMediaItem> uploadActivityMedia(
    String activityId,
    String filePath,
  ) async {
    final encodedId = Uri.encodeComponent(activityId);
    final streamed = await _apiClient.uploadFile(
      _endpoint('/activities/$encodedId/media'),
      filePath,
      'file',
    );
    final response = await http.Response.fromStream(streamed);
    final json = ApiResponse.decodeOk(
      response,
      AppErrorCode.unexpectedResponseFormat,
      ApiResponse.decodeJsonObject,
    );
    final origin = await _safeReadOrigin();
    return ActivityMediaItem.fromJson(
      json,
      resolveAssetUrl: (raw) => resolveAssetUrl(raw, origin: origin),
    );
  }

  /// Deletes an uploaded photo (`DELETE /api/v1/activities/{id}/media/{mediaId}`).
  Future<void> deleteActivityMedia(String activityId, String mediaId) async {
    final encodedId = Uri.encodeComponent(activityId);
    final encodedMediaId = Uri.encodeComponent(mediaId);
    await _apiClient.delete(
      _endpoint('/activities/$encodedId/media/$encodedMediaId'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  /// Resolves a relative backend path against [origin].
  static String? resolveAssetUrl(String? rawUrl, {String? origin}) {
    final trimmed = rawUrl?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null &&
        parsed.hasScheme &&
        (parsed.isScheme('http') || parsed.isScheme('https'))) {
      return trimmed;
    }
    final cleanOrigin = origin?.trim().replaceFirst(RegExp(r'/+$'), '');
    if (cleanOrigin == null || cleanOrigin.isEmpty) {
      return null;
    }
    final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$cleanOrigin$path';
  }

  Future<String?> _safeReadOrigin() async {
    final reader = _readServerOrigin;
    if (reader == null) {
      return null;
    }
    try {
      return await reader();
    } catch (_) {
      return null;
    }
  }

  String _endpoint(String path, {Map<String, String>? queryParameters}) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final fullPath = '$_basePath$normalizedPath';
    if (queryParameters == null || queryParameters.isEmpty) {
      return fullPath;
    }
    final query = Uri(queryParameters: queryParameters).query;
    return '$fullPath?$query';
  }

  static String _normalizeBasePath(String basePath) {
    final trimmed = basePath.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      return AppConfig.defaultApiBasePath;
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }
}

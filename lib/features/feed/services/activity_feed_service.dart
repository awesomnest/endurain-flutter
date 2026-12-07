import 'package:endurain/core/config/app_config.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';

/// Authenticated HTTP client for the Endurain activities feed, combined
/// activity detail, telemetry streams, and per-activity Elevate analytics.
class ActivityFeedService {
  ActivityFeedService({
    required ApiClient apiClient,
    Future<String?> Function()? readServerOrigin,
    AppConfig config = AppConfig.defaults,
  }) : _apiClient = apiClient,
       _readServerOrigin = readServerOrigin,
       _basePath = _normalizeBasePath(config.apiBasePath);

  final ApiClient _apiClient;
  final Future<String?> Function()? _readServerOrigin;
  final String _basePath;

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
  /// Returns `null` cleanly when the server responds with `404` (analytics not
  /// yet computed or unavailable for a followed athlete's activity) or `403`.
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

  /// Resolves a relative backend path (such as `/api/v1/activities/.../thumbnail?t=...`)
  /// against [origin]. Absolute `http://`/`https://` URLs are returned intact.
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

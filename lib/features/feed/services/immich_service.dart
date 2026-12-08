import 'package:endurain/core/config/app_config.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';

/// Authenticated HTTP client for the Endurain Immich integration endpoints
/// (`/api/v1/immich/*`).
class ImmichService {
  ImmichService({
    required ApiClient apiClient,
    Future<String?> Function()? readServerOrigin,
    AppConfig config = AppConfig.defaults,
  }) : _apiClient = apiClient,
       _readServerOrigin = readServerOrigin,
       _basePath = _normalizeBasePath(config.apiBasePath);

  final ApiClient _apiClient;
  final Future<String?> Function()? _readServerOrigin;
  final String _basePath;

  /// Reads the current user's Immich settings (`GET /api/v1/immich/config`).
  Future<ImmichConfig> getImmichConfig() async {
    final json = await _apiClient.getJsonObject(
      _endpoint('/immich/config'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return ImmichConfig.fromJson(json);
  }

  /// Saves the user's Immich settings (`PUT /api/v1/immich/config`).
  Future<ImmichConfig> saveImmichConfig({
    required String serverUrl,
    String? apiKey,
    required bool enabled,
    required int timeBufferMinutes,
  }) async {
    final trimmedKey = apiKey?.trim();
    final body = <String, dynamic>{
      'server_url': serverUrl.trim(),
      'enabled': enabled,
      'time_buffer_minutes': timeBufferMinutes,
      if (trimmedKey != null && trimmedKey.isNotEmpty) 'api_key': trimmedKey,
    };
    final json = await _apiClient.putJsonObject(
      _endpoint('/immich/config'),
      body: body,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return ImmichConfig.fromJson(json);
  }

  /// Disconnects Immich (`DELETE /api/v1/immich/config`).
  Future<void> disconnectImmich() async {
    await _apiClient.delete(
      _endpoint('/immich/config'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  /// Tests connectivity to an Immich server (`POST /api/v1/immich/test`).
  Future<ImmichTestResult> testImmichConnection({
    String? serverUrl,
    String? apiKey,
  }) async {
    final trimmedUrl = serverUrl?.trim();
    final trimmedKey = apiKey?.trim();
    final body = <String, dynamic>{
      if (trimmedUrl != null && trimmedUrl.isNotEmpty) 'server_url': trimmedUrl,
      if (trimmedKey != null && trimmedKey.isNotEmpty) 'api_key': trimmedKey,
    };
    final json = await _apiClient.postJsonObject(
      _endpoint('/immich/test'),
      body: body,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return ImmichTestResult.fromJson(json);
  }

  /// Fetches live time-window matched Immich photos for an activity
  /// (`GET /api/v1/immich/activities/{id}/photos`).
  ///
  /// Gracefully returns [ImmichActivityPhotosResponse.empty] if the server
  /// returns `404` (older server without Immich support) or `403`.
  Future<ImmichActivityPhotosResponse> getActivityImmichPhotos(
    String activityId,
  ) async {
    final encodedId = Uri.encodeComponent(activityId);
    try {
      final json = await _apiClient.getJsonObject(
        _endpoint('/immich/activities/$encodedId/photos'),
        failureCode: AppErrorCode.unexpectedResponseFormat,
      );
      final origin = await _safeReadOrigin();
      return ImmichActivityPhotosResponse.fromJson(
        json,
        resolveAssetUrl: (raw) =>
            ActivityFeedService.resolveAssetUrl(raw, origin: origin),
      );
    } on AppException catch (error) {
      if (error.statusCode == 404 || error.statusCode == 403) {
        return ImmichActivityPhotosResponse.empty;
      }
      rethrow;
    }
  }

  /// Saves a copy of an Immich photo into Endurain activity media
  /// (`POST /api/v1/immich/activities/{id}/photos/{assetId}/import`).
  Future<ActivityMediaItem> importImmichPhoto(
    String activityId,
    String assetId,
  ) async {
    final encodedId = Uri.encodeComponent(activityId);
    final encodedAsset = Uri.encodeComponent(assetId);
    final json = await _apiClient.postJsonObject(
      _endpoint('/immich/activities/$encodedId/photos/$encodedAsset/import'),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final origin = await _safeReadOrigin();
    return ActivityMediaItem.fromJson(
      json,
      resolveAssetUrl: (raw) =>
          ActivityFeedService.resolveAssetUrl(raw, origin: origin),
    );
  }

  /// Fetches batch Immich photo counts & preview thumbnails for a list of
  /// activity IDs (`POST /api/v1/immich/activities/photo-summaries`).
  ///
  /// Degrades gracefully to [ImmichPhotoSummariesResponse.empty] on `404`,
  /// `403`, or any transient network error so the feed never blocks or fails.
  Future<ImmichPhotoSummariesResponse> getActivityPhotoSummaries(
    List<String> activityIds,
  ) async {
    final ids = <String>[
      for (final id in activityIds)
        if (id.trim().isNotEmpty) id.trim(),
    ];
    if (ids.isEmpty) {
      return ImmichPhotoSummariesResponse.empty;
    }
    try {
      final json = await _apiClient.postJsonObject(
        _endpoint('/immich/activities/photo-summaries'),
        body: <String, dynamic>{'activity_ids': ids},
        failureCode: AppErrorCode.unexpectedResponseFormat,
      );
      final origin = await _safeReadOrigin();
      return ImmichPhotoSummariesResponse.fromJson(
        json,
        resolveAssetUrl: (raw) =>
            ActivityFeedService.resolveAssetUrl(raw, origin: origin),
      );
    } catch (_) {
      return ImmichPhotoSummariesResponse.empty;
    }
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

  String _endpoint(String path) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return '$_basePath$normalizedPath';
  }

  static String _normalizeBasePath(String basePath) {
    final trimmed = basePath.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      return AppConfig.defaultApiBasePath;
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }
}

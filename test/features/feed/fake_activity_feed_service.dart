import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:endurain/features/feed/services/immich_service.dart';
import 'package:endurain/features/feed/services/media_picker_service.dart';
import 'package:http/http.dart' as http;

/// Configurable fake [ActivityFeedService] for deterministic unit & widget tests.
class FakeActivityFeedService extends ActivityFeedService {
  FakeActivityFeedService({
    this.onGetFeed,
    this.onGetDetail,
    this.onGetStreams,
    this.onGetAnalytics,
    this.onUpdateActivity,
    this.onDeleteActivity,
    this.onListActiveGears,
    this.onUploadMedia,
    this.onDeleteMedia,
    this.currentUserId,
  }) : super(apiClient: _UnusedApiClient());

  final Future<ActivityFeedSlice> Function({
    required FeedScope scope,
    required int numRecords,
    String? cursor,
  })?
  onGetFeed;
  final Future<ServerActivityDetail> Function(String activityId)? onGetDetail;
  final Future<ServerActivityStreams> Function(String activityId)? onGetStreams;
  final Future<ServerActivityAnalytics?> Function(String activityId)?
  onGetAnalytics;
  final Future<ServerActivitySummary> Function(
    String activityId,
    ActivityEditPatch patch,
    int version,
  )?
  onUpdateActivity;
  final Future<void> Function(String activityId, int version)? onDeleteActivity;
  final Future<List<FeedGearOption>> Function()? onListActiveGears;
  final Future<ActivityMediaItem> Function(String activityId, String filePath)?
  onUploadMedia;
  final Future<void> Function(String activityId, String mediaId)? onDeleteMedia;
  final String? currentUserId;

  final List<({FeedScope scope, int numRecords, String? cursor})> feedCalls =
      <({FeedScope scope, int numRecords, String? cursor})>[];
  final List<String> detailCalls = <String>[];
  final List<String> streamsCalls = <String>[];
  final List<String> analyticsCalls = <String>[];
  final List<({String activityId, ActivityEditPatch patch, int version})>
  updateCalls = <({String activityId, ActivityEditPatch patch, int version})>[];
  final List<({String activityId, int version})> deleteCalls =
      <({String activityId, int version})>[];
  final List<({String activityId, String filePath})> uploadMediaCalls =
      <({String activityId, String filePath})>[];
  final List<({String activityId, String mediaId})> deleteMediaCalls =
      <({String activityId, String mediaId})>[];

  @override
  Future<String?> readCurrentUserId() async => currentUserId;

  @override
  Future<ActivityFeedSlice> getFeed({
    required FeedScope scope,
    int numRecords = 20,
    String? cursor,
  }) async {
    feedCalls.add((scope: scope, numRecords: numRecords, cursor: cursor));
    if (onGetFeed != null) {
      return onGetFeed!(scope: scope, numRecords: numRecords, cursor: cursor);
    }
    return const ActivityFeedSlice(items: <ServerActivitySummary>[]);
  }

  @override
  Future<ServerActivityDetail> getActivityDetail(String activityId) async {
    detailCalls.add(activityId);
    if (onGetDetail != null) {
      return onGetDetail!(activityId);
    }
    throw const AppException(AppErrorCode.unexpectedResponseFormat);
  }

  @override
  Future<ServerActivityStreams> getActivityStreams(
    String activityId, {
    int pageNumber = 1,
    int numRecords = 20,
  }) async {
    streamsCalls.add(activityId);
    if (onGetStreams != null) {
      return onGetStreams!(activityId);
    }
    return ServerActivityStreams.empty;
  }

  @override
  Future<ServerActivityAnalytics?> getActivityAnalytics(
    String activityId,
  ) async {
    analyticsCalls.add(activityId);
    if (onGetAnalytics != null) {
      return onGetAnalytics!(activityId);
    }
    return null;
  }

  @override
  Future<ServerActivitySummary> updateActivity(
    String activityId,
    ActivityEditPatch patch, {
    required int version,
  }) async {
    updateCalls.add((activityId: activityId, patch: patch, version: version));
    if (onUpdateActivity != null) {
      return onUpdateActivity!(activityId, patch, version);
    }
    throw const AppException(AppErrorCode.unexpectedResponseFormat);
  }

  @override
  Future<void> deleteActivity(String activityId, {required int version}) async {
    deleteCalls.add((activityId: activityId, version: version));
    if (onDeleteActivity != null) {
      return onDeleteActivity!(activityId, version);
    }
  }

  @override
  Future<List<FeedGearOption>> listActiveGears() async {
    if (onListActiveGears != null) {
      return onListActiveGears!();
    }
    return const <FeedGearOption>[];
  }

  @override
  Future<ActivityMediaItem> uploadActivityMedia(
    String activityId,
    String filePath,
  ) async {
    uploadMediaCalls.add((activityId: activityId, filePath: filePath));
    if (onUploadMedia != null) {
      return onUploadMedia!(activityId, filePath);
    }
    return ActivityMediaItem(
      id: 'media-${uploadMediaCalls.length}',
      activityId: activityId,
      mediaType: 'photo',
      url: 'https://cdn.example.test/media-${uploadMediaCalls.length}.jpg',
    );
  }

  @override
  Future<void> deleteActivityMedia(String activityId, String mediaId) async {
    deleteMediaCalls.add((activityId: activityId, mediaId: mediaId));
    if (onDeleteMedia != null) {
      return onDeleteMedia!(activityId, mediaId);
    }
  }
}

/// Configurable fake [ImmichService] for unit & widget tests.
class FakeImmichService extends ImmichService {
  FakeImmichService({
    this.onGetConfig,
    this.onSaveConfig,
    this.onDisconnect,
    this.onTestConnection,
    this.onGetActivityPhotos,
    this.onImportPhoto,
  }) : super(apiClient: _UnusedApiClient());

  final Future<ImmichConfig> Function()? onGetConfig;
  final Future<ImmichConfig> Function({
    required String serverUrl,
    String? apiKey,
    required bool enabled,
    required int timeBufferMinutes,
  })?
  onSaveConfig;
  final Future<void> Function()? onDisconnect;
  final Future<ImmichTestResult> Function({String? serverUrl, String? apiKey})?
  onTestConnection;
  final Future<ImmichActivityPhotosResponse> Function(String activityId)?
  onGetActivityPhotos;
  final Future<ActivityMediaItem> Function(String activityId, String assetId)?
  onImportPhoto;

  final List<String> activityPhotoCalls = <String>[];
  final List<({String activityId, String assetId})> importCalls =
      <({String activityId, String assetId})>[];
  int disconnectCalls = 0;

  @override
  Future<ImmichConfig> getImmichConfig() async {
    if (onGetConfig != null) {
      return onGetConfig!();
    }
    return ImmichConfig.unconfigured;
  }

  @override
  Future<ImmichConfig> saveImmichConfig({
    required String serverUrl,
    String? apiKey,
    required bool enabled,
    required int timeBufferMinutes,
  }) async {
    if (onSaveConfig != null) {
      return onSaveConfig!(
        serverUrl: serverUrl,
        apiKey: apiKey,
        enabled: enabled,
        timeBufferMinutes: timeBufferMinutes,
      );
    }
    return ImmichConfig(
      configured: true,
      enabled: enabled,
      serverUrl: serverUrl,
      timeBufferMinutes: timeBufferMinutes,
      hasApiKey: true,
    );
  }

  @override
  Future<void> disconnectImmich() async {
    disconnectCalls++;
    if (onDisconnect != null) {
      return onDisconnect!();
    }
  }

  @override
  Future<ImmichTestResult> testImmichConnection({
    String? serverUrl,
    String? apiKey,
  }) async {
    if (onTestConnection != null) {
      return onTestConnection!(serverUrl: serverUrl, apiKey: apiKey);
    }
    return const ImmichTestResult(
      ok: true,
      immichUserName: 'Tadej',
      immichEmail: 'tadej@example.test',
    );
  }

  @override
  Future<ImmichActivityPhotosResponse> getActivityImmichPhotos(
    String activityId,
  ) async {
    activityPhotoCalls.add(activityId);
    if (onGetActivityPhotos != null) {
      return onGetActivityPhotos!(activityId);
    }
    return ImmichActivityPhotosResponse.empty;
  }

  @override
  Future<ActivityMediaItem> importImmichPhoto(
    String activityId,
    String assetId,
  ) async {
    importCalls.add((activityId: activityId, assetId: assetId));
    if (onImportPhoto != null) {
      return onImportPhoto!(activityId, assetId);
    }
    return ActivityMediaItem(
      id: 'imported-$assetId',
      activityId: activityId,
      mediaType: 'photo',
      url: 'https://cdn.example.test/imported-$assetId.jpg',
    );
  }
}

/// Deterministic fake [MediaPickerAdapter] returning configured local paths.
class FakeMediaPicker implements MediaPickerAdapter {
  FakeMediaPicker(this.paths);

  final List<String> paths;
  int pickCalls = 0;

  @override
  Future<List<String>> pickImages() async {
    pickCalls++;
    return paths;
  }
}

class _UnusedApiClient implements ApiClient {
  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  Future<({Map<String, dynamic> body, Map<String, String> headers})>
  getJsonObjectWithHeaders(
    String endpoint, {
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  Future<Object?> getJson(
    String endpoint, {
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> postJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> putJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> patchJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  Future<void> delete(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  Future<http.StreamedResponse> uploadFile(
    String endpoint,
    String filePath,
    String fieldName, {
    String method = 'POST',
    String? idempotencyKey,
    Duration? timeout,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// Stub [ApiClient] that returns canned JSON maps or throws [AppException]
/// per requested endpoint path.
class StubApiClient extends _UnusedApiClient {
  StubApiClient(this.handler);

  final Future<Map<String, dynamic>> Function(String endpoint) handler;
  final List<String> requestedEndpoints = <String>[];

  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) {
    requestedEndpoints.add(endpoint);
    return handler(endpoint);
  }
}

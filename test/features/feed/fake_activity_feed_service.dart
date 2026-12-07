import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:http/http.dart' as http;

/// Configurable fake [ActivityFeedService] for deterministic unit & widget tests.
class FakeActivityFeedService extends ActivityFeedService {
  FakeActivityFeedService({
    this.onGetFeed,
    this.onGetDetail,
    this.onGetStreams,
    this.onGetAnalytics,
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

  final List<({FeedScope scope, int numRecords, String? cursor})> feedCalls =
      <({FeedScope scope, int numRecords, String? cursor})>[];
  final List<String> detailCalls = <String>[];
  final List<String> streamsCalls = <String>[];
  final List<String> analyticsCalls = <String>[];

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
}

class _UnusedApiClient implements ApiClient {
  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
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
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => throw UnimplementedError();

  @override
  Future<http.StreamedResponse> uploadFile(
    String endpoint,
    String filePath,
    String fieldName, {
    String? idempotencyKey,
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
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) {
    requestedEndpoints.add(endpoint);
    return handler(endpoint);
  }
}

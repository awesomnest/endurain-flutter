import 'package:endurain/core/config/api_endpoints.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/core/utils/json_parsing.dart';
import 'package:endurain/features/notifications/models/notification_models.dart';

/// Authenticated HTTP service for `/api/v1/notifications*`.
class NotificationsService {
  NotificationsService({
    required ApiClient apiClient,
    ApiEndpoints endpoints = ApiEndpoints.defaults,
  }) : _apiClient = apiClient,
       _endpoints = endpoints;

  final ApiClient _apiClient;
  final ApiEndpoints _endpoints;

  Future<NotificationPage> listNotifications({
    String? cursor,
    bool unreadOnly = false,
    int numRecords = 25,
  }) async {
    final query = <String, String>{
      'num_records': '$numRecords',
      if (unreadOnly) 'unread_only': 'true',
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    };
    final endpoint = Uri(
      path: _endpoints.notificationsEndpoint,
      queryParameters: query,
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return NotificationPage.fromJson(json);
  }

  Future<int> getUnreadCount() async {
    final json = await _apiClient.getJsonObject(
      _endpoints.notificationsUnreadCountEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return jsonInt(json['count']) ?? 0;
  }

  Future<void> markRead(String notificationId) async {
    await _apiClient.postVoid(
      _endpoints.notificationMarkReadEndpoint(notificationId),
    );
  }

  Future<void> markAllRead() async {
    await _apiClient.postVoid(_endpoints.notificationsMarkReadEndpoint);
  }

  Future<void> deleteNotification(String notificationId) async {
    await _apiClient.delete(
      _endpoints.notificationEndpoint(notificationId),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }
}

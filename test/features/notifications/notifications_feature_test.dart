import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/notifications/controllers/notifications_controller.dart';
import 'package:endurain/features/notifications/models/notification_models.dart';
import 'package:endurain/features/notifications/screens/notifications_screen.dart';
import 'package:endurain/features/notifications/services/notifications_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeNotificationsApiClient extends ApiClient {
  final List<String> calls = <String>[];
  Map<String, dynamic> Function(String endpoint)? onGet;

  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('GET $endpoint');
    return onGet!(endpoint);
  }

  @override
  Future<void> postVoid(
    String endpoint, {
    Object? body,
    Map<String, String>? extraHeaders,
    AppErrorCode failureCode = AppErrorCode.unexpectedResponseFormat,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('POST $endpoint');
  }

  @override
  Future<void> delete(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('DELETE $endpoint');
  }
}

void main() {
  test('parses all 12 notification types with titles and navigation targets', () {
    final types = [
      'new_activity',
      'duplicate_activity',
      'new_follower_request',
      'new_follower_request_accepted',
      'garmin_token_expired',
      'strava_token_expired',
      'strava_data_deleted',
      'idp_linked',
      'account_security_changed',
      'new_device_sign_in',
      'admin_new_sign_up_approval_request',
      'admin_user_promoted',
    ];
    for (final rawType in types) {
      final item = AppNotification.fromJson({
        'id': 'id-$rawType',
        'user_id': 'u-1',
        'type': rawType,
        'read': false,
        'created_at': '2026-06-15T10:00:00Z',
        'options': const <String, dynamic>{
          'activity_id': 'act-1',
          'user_name': 'Alex',
          'browser': 'Firefox',
          'operating_system': 'Linux',
          'ip_address': '10.0.0.1',
          'change': 'password_changed',
        },
      });
      expect(item.type, isNot(AppNotificationType.unknown));
      expect(item.title, isNotEmpty);
      expect(item.subtitle, isNotEmpty);
    }
  });

  test('NotificationsController supports cursor pagination and optimistic read', () async {
    final api = _FakeNotificationsApiClient()
      ..onGet = (endpoint) {
        if (endpoint.contains('unread-count')) {
          return {'count': 2};
        }
        if (endpoint.contains('cursor=next-1')) {
          return {
            'items': [
              {
                'id': 'n-2',
                'user_id': 'u-1',
                'type': 'new_device_sign_in',
                'read': false,
                'created_at': '2026-06-14T10:00:00Z',
                'options': {
                  'browser': 'Safari',
                  'operating_system': 'iOS',
                  'ip_address': '1.2.3.4',
                },
              },
            ],
            'num_records': 25,
            'next_cursor': null,
          };
        }
        return {
          'items': [
            {
              'id': 'n-1',
              'user_id': 'u-1',
              'type': 'new_activity',
              'read': false,
              'created_at': '2026-06-15T10:00:00Z',
              'options': {'activity_id': 'act-7'},
            },
          ],
          'num_records': 25,
          'next_cursor': 'next-1',
        };
      };

    final controller = NotificationsController(
      service: NotificationsService(apiClient: api),
    );
    await controller.refresh();
    expect(controller.items, hasLength(1));
    expect(controller.unreadCount, 2);
    expect(controller.hasMore, isTrue);

    await controller.loadMore();
    expect(controller.items, hasLength(2));
    expect(controller.hasMore, isFalse);

    await controller.markRead(controller.items.first);
    expect(controller.items.first.read, isTrue);
    expect(controller.unreadCount, 1);

    await controller.markAllRead();
    expect(controller.unreadCount, 0);
    expect(controller.items.every((n) => n.read), isTrue);
  });

  testWidgets('NotificationsScreen triggers navigation callback on tap', (
    tester,
  ) async {
    String? openedActivity;
    final api = _FakeNotificationsApiClient()
      ..onGet = (endpoint) {
        if (endpoint.contains('unread-count')) return {'count': 1};
        return {
          'items': [
            {
              'id': 'n-1',
              'user_id': 'u-1',
              'type': 'new_activity',
              'read': false,
              'created_at': '2026-06-15T10:00:00Z',
              'options': {'activity_id': 'act-77'},
            },
          ],
          'num_records': 25,
          'next_cursor': null,
        };
      };

    final controller = NotificationsController(
      service: NotificationsService(apiClient: api),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          controller: controller,
          onOpenActivity: (id) => openedActivity = id,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('New activity imported'));
    await tester.pumpAndSettle();
    expect(openedActivity, 'act-77');
    expect(controller.unreadCount, 0);
  });
}

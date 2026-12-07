import 'dart:async';

import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/features/feed/controllers/activity_feed_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_activity_feed_service.dart';

ServerActivitySummary _summary(String id, String name) => ServerActivitySummary(
  id: id,
  name: name,
  activityType: 'ride',
  distance: 42000,
  totalTimerTime: 4800,
);

void main() {
  group('ActivityFeedController', () {
    test('isolates mine and following state and caches across tab switches', () async {
      final service = FakeActivityFeedService(
        onGetFeed: ({required scope, required numRecords, cursor}) async {
          if (scope == FeedScope.mine) {
            return ActivityFeedSlice(
              items: <ServerActivitySummary>[_summary('m-1', 'My Tempo Ride')],
              nextCursor: 'cursor-mine-2',
            );
          }
          return ActivityFeedSlice(
            items: <ServerActivitySummary>[_summary('f-1', 'Friend Gravel')],
            nextCursor: null,
          );
        },
      );

      final controller = ActivityFeedController(service: service);
      addTearDown(controller.dispose);

      await controller.loadInitial();
      expect(controller.scope, FeedScope.mine);
      expect(controller.items.map((a) => a.id), <String>['m-1']);
      expect(controller.hasMore, isTrue);

      await controller.setScope(FeedScope.following);
      expect(controller.scope, FeedScope.following);
      expect(controller.items.map((a) => a.id), <String>['f-1']);
      expect(controller.hasMore, isFalse);

      // Switching back to mine should show cached items without another fetch.
      await controller.setScope(FeedScope.mine);
      expect(controller.items.map((a) => a.id), <String>['m-1']);
      expect(service.feedCalls, hasLength(2));
    });

    test(
      'cursor pagination appends deduplicated items until exhausted',
      () async {
        final service = FakeActivityFeedService(
          onGetFeed: ({required scope, required numRecords, cursor}) async {
            if (cursor == null) {
              return ActivityFeedSlice(
                items: <ServerActivitySummary>[
                  _summary('a-1', 'Ride 1'),
                  _summary('a-2', 'Ride 2'),
                ],
                nextCursor: 'page-2',
              );
            }
            return ActivityFeedSlice(
              items: <ServerActivitySummary>[
                _summary('a-2', 'Ride 2 dup'),
                _summary('a-3', 'Ride 3'),
              ],
              nextCursor: null,
            );
          },
        );

        final controller = ActivityFeedController(service: service);
        addTearDown(controller.dispose);

        await controller.loadInitial();
        expect(controller.items.map((a) => a.id), <String>['a-1', 'a-2']);
        expect(controller.hasMore, isTrue);

        await controller.loadMore();
        expect(controller.items.map((a) => a.id), <String>[
          'a-1',
          'a-2',
          'a-3',
        ]);
        expect(controller.hasMore, isFalse);

        // Subsequent loadMore should be a no-op once nextCursor is null.
        await controller.loadMore();
        expect(service.feedCalls, hasLength(2));
      },
    );

    test(
      'refresh replaces items and preserves cached items on error',
      () async {
        var failNext = false;
        var callCount = 0;
        final service = FakeActivityFeedService(
          onGetFeed: ({required scope, required numRecords, cursor}) async {
            callCount++;
            if (failNext) {
              throw const AppException(AppErrorCode.requestTimeout);
            }
            return ActivityFeedSlice(
              items: <ServerActivitySummary>[
                _summary('a-$callCount', 'Ride $callCount'),
              ],
            );
          },
        );

        final controller = ActivityFeedController(service: service);
        addTearDown(controller.dispose);

        await controller.loadInitial();
        expect(controller.items.single.id, 'a-1');

        failNext = true;
        await controller.refresh();
        expect(controller.error, isA<AppException>());
        expect(controller.items.single.id, 'a-1');

        failNext = false;
        await controller.refresh();
        expect(controller.error, isNull);
        expect(controller.items.single.id, 'a-3');
      },
    );

    test(
      'connectionChanges clears cached scopes and reloads active scope',
      () async {
        var accountVersion = 1;
        final connectionChanges = _TestSignal();
        final service = FakeActivityFeedService(
          onGetFeed: ({required scope, required numRecords, cursor}) async {
            return ActivityFeedSlice(
              items: <ServerActivitySummary>[
                _summary(
                  '${scope.apiValue}-$accountVersion',
                  'V$accountVersion',
                ),
              ],
            );
          },
        );

        final controller = ActivityFeedController(
          service: service,
          connectionChanges: connectionChanges,
        );
        addTearDown(() {
          controller.dispose();
          connectionChanges.dispose();
        });

        await controller.loadInitial();
        await controller.setScope(FeedScope.following);
        expect(controller.itemsFor(FeedScope.mine).single.id, 'mine-1');
        expect(
          controller.itemsFor(FeedScope.following).single.id,
          'following-1',
        );

        accountVersion = 2;
        connectionChanges.emit();
        await Future<void>.delayed(Duration.zero);

        expect(controller.itemsFor(FeedScope.mine), isEmpty);
        expect(
          controller.itemsFor(FeedScope.following).single.id,
          'following-2',
        );
      },
    );

    test('disposing while a load is in flight is safe', () async {
      final completer = Completer<ActivityFeedSlice>();
      final service = FakeActivityFeedService(
        onGetFeed: ({required scope, required numRecords, cursor}) =>
            completer.future,
      );

      final controller = ActivityFeedController(service: service);
      final future = controller.loadInitial();
      controller.dispose();

      completer.complete(
        const ActivityFeedSlice(items: <ServerActivitySummary>[]),
      );
      await future;
      expect(controller.isDisposed, isTrue);
    });
  });
}

class _TestSignal extends ChangeNotifier {
  void emit() => notifyListeners();
}

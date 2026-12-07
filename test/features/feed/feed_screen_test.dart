import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/features/feed/controllers/activity_feed_controller.dart';
import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/screens/feed_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';
import 'fake_activity_feed_service.dart';

void main() {
  group('FeedScreen', () {
    testWidgets('renders topBanner, tabs, cards, and switches to Following', (
      tester,
    ) async {
      final service = FakeActivityFeedService(
        onGetFeed: ({required scope, required numRecords, cursor}) async {
          if (scope == FeedScope.mine) {
            return const ActivityFeedSlice(
              items: <ServerActivitySummary>[
                ServerActivitySummary(
                  id: 'mine-1',
                  name: 'Morning Climb',
                  description: 'Steady zone 3 intervals',
                  activityType: 'ride',
                  distance: 48200,
                  totalTimerTime: 5400,
                  elevationGain: 920,
                  averageSpeed: 8.92,
                  averageHr: 152,
                  averagePower: 265,
                  city: 'Girona',
                  country: 'Spain',
                  visibility: 'public',
                  owner: FeedUserProfile(name: 'Tadej P', username: 'tadej'),
                ),
              ],
            );
          }
          return const ActivityFeedSlice(
            items: <ServerActivitySummary>[
              ServerActivitySummary(
                id: 'fol-1',
                name: 'Follower Tempo Run',
                activityType: 'run',
                distance: 10000,
                totalTimerTime: 2400,
                pace: 0.24,
                owner: FeedUserProfile(name: 'Jonas V', username: 'jonas'),
              ),
            ],
          );
        },
        onGetDetail: (id) async => ServerActivityDetail(
          activity: ServerActivitySummary(
            id: id,
            name: 'Morning Climb',
            activityType: 'ride',
            distance: 48200,
            totalTimerTime: 5400,
          ),
        ),
      );

      final controller = ActivityFeedController(service: service);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        TestMaterialApp(
          child: FeedScreen(
            controller: controller,
            measurementSystem: MeasurementSystem.metric,
            topBanner: const Text('Update Available Banner'),
            createDetailController: (id, {initialSummary}) =>
                ServerActivityDetailController(
                  service: service,
                  activityId: id,
                  initialSummary: initialSummary,
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Update Available Banner'), findsOneWidget);
      expect(find.text('My Activities'), findsOneWidget);
      expect(find.text('Following'), findsOneWidget);
      expect(find.text('Morning Climb'), findsOneWidget);
      expect(find.text('Tadej P'), findsOneWidget);
      expect(find.text('48.20 km'), findsOneWidget);
      expect(find.text('920 m'), findsOneWidget);
      expect(find.text('152 bpm'), findsOneWidget);
      expect(find.text('265 W'), findsOneWidget);

      // Switch to Following tab.
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();

      expect(find.text('Follower Tempo Run'), findsOneWidget);
      expect(find.text('Jonas V'), findsOneWidget);
      expect(find.text('4:00 /km'), findsOneWidget);

      // Switch back and tap card to open ServerActivityDetailScreen.
      await tester.tap(find.text('My Activities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Morning Climb'));
      await tester.pumpAndSettle();

      expect(find.text('Activity Metrics'), findsOneWidget);
      expect(service.detailCalls, <String>['mine-1']);
    });

    testWidgets('renders guest mode prompt with sign-in and local history', (
      tester,
    ) async {
      var signedInTapped = false;
      var localHistoryTapped = false;

      await tester.pumpWidget(
        TestMaterialApp(
          child: FeedScreen(
            isGuest: true,
            onSignIn: () => signedInTapped = true,
            onOpenLocalHistory: () => localHistoryTapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Connect to your Endurain server'), findsOneWidget);
      await tester.tap(find.text('Sign In'));
      await tester.tap(find.text('Local Recordings'));
      expect(signedInTapped, isTrue);
      expect(localHistoryTapped, isTrue);
    });

    testWidgets('shows error state and retries on tap', (tester) async {
      var shouldFail = true;
      final service = FakeActivityFeedService(
        onGetFeed: ({required scope, required numRecords, cursor}) async {
          if (shouldFail) {
            throw const AppException(AppErrorCode.requestTimeout);
          }
          return const ActivityFeedSlice(
            items: <ServerActivitySummary>[
              ServerActivitySummary(
                id: 'ok-1',
                name: 'Recovered Ride',
                activityType: 'ride',
                distance: 15000,
              ),
            ],
          );
        },
      );
      final controller = ActivityFeedController(service: service);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        TestMaterialApp(
          child: FeedScreen(
            controller: controller,
            measurementSystem: MeasurementSystem.metric,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load feed'), findsOneWidget);
      shouldFail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Recovered Ride'), findsOneWidget);
    });
  });
}

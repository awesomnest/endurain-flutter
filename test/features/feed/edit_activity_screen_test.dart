import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/features/feed/controllers/edit_activity_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/screens/edit_activity_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';
import 'fake_activity_feed_service.dart';

void main() {
  const initialActivity = ServerActivitySummary(
    id: 'act-edit-1',
    userId: 'user-1',
    version: 4,
    name: 'Morning Climb',
    description: 'Initial desc',
    privateNotes: 'Felt strong',
    activityType: 'ride',
    visibility: 'public',
    gearId: 'gear-1',
    distance: 42000,
  );

  const activeGears = <FeedGearOption>[
    FeedGearOption(
      id: 'gear-1',
      nickname: 'Colnago V4Rs',
      brand: 'Colnago',
      model: 'V4Rs',
      gearType: 'bike',
    ),
    FeedGearOption(
      id: 'gear-2',
      nickname: 'Gravel Rig',
      brand: 'Canyon',
      model: 'Grail',
      gearType: 'bike',
    ),
  ];

  group('EditActivityScreen & EditActivityController', () {
    testWidgets(
      'loads gears, edits fields + privacy toggles, and sends PATCH with If-Match version',
      (tester) async {
        EditActivityResult? poppedResult;
        final service = FakeActivityFeedService(
          onListActiveGears: () async => activeGears,
          onUpdateActivity: (id, patch, version) async => ServerActivitySummary(
            id: id,
            userId: 'user-1',
            version: version + 1,
            name: patch.name ?? initialActivity.name,
            activityType: patch.activityType ?? initialActivity.activityType,
            visibility: patch.visibility ?? initialActivity.visibility,
            gearId: patch.gearId ?? initialActivity.gearId,
            hideMap: patch.hideMap ?? initialActivity.hideMap,
            distance: initialActivity.distance,
          ),
        );

        await tester.pumpWidget(
          TestMaterialApp(
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      poppedResult = await Navigator.of(context)
                          .push<EditActivityResult>(
                            MaterialPageRoute<EditActivityResult>(
                              builder: (_) => EditActivityScreen(
                                createController: () => EditActivityController(
                                  service: service,
                                  initial: initialActivity,
                                ),
                              ),
                            ),
                          );
                    },
                    child: const Text('Open Editor'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Editor'));
        await tester.pumpAndSettle();

        // Update title.
        await tester.enterText(
          find.byKey(const ValueKey<String>('edit-activity-name-field')),
          'Col du Galibier',
        );
        // Switch visibility to Private.
        await tester.tap(find.text('Private'));
        await tester.pumpAndSettle();

        // Change gear dropdown to Gravel Rig.
        await tester.tap(
          find.byKey(const ValueKey<String>('edit-activity-gear-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gravel Rig (Canyon Grail)').last);
        await tester.pumpAndSettle();

        // Expand privacy controls and toggle Hide Map.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('edit-activity-privacy-toggle')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('edit-activity-privacy-toggle')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hide Map'));
        await tester.pumpAndSettle();

        // Tap Save in AppBar.
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(service.updateCalls, hasLength(1));
        final call = service.updateCalls.single;
        expect(call.activityId, 'act-edit-1');
        expect(call.version, 4);
        final json = call.patch.toJson();
        expect(json['name'], 'Col du Galibier');
        expect(json['visibility'], 'private');
        expect(json['gear_id'], 'gear-2');
        expect(json['hide_map'], isTrue);
        expect(json.containsKey('description'), isFalse);

        expect(poppedResult?.deleted, isFalse);
        expect(poppedResult?.updated?.name, 'Col du Galibier');
      },
    );

    testWidgets('shows helpful message on 412 conflict', (tester) async {
      final service = FakeActivityFeedService(
        onUpdateActivity: (_, _, _) async => throw const AppException(
          AppErrorCode.unexpectedResponseFormat,
          statusCode: 412,
        ),
      );
      final controller = EditActivityController(
        service: service,
        initial: initialActivity,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        TestMaterialApp(child: EditActivityScreen(controller: controller)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('edit-activity-name-field')),
        'Renamed Ride',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.textContaining('modified elsewhere'), findsOneWidget);
    });

    testWidgets('confirms and deletes activity returning deleted result', (
      tester,
    ) async {
      EditActivityResult? poppedResult;
      final service = FakeActivityFeedService();

      await tester.pumpWidget(
        TestMaterialApp(
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    poppedResult = await Navigator.of(context)
                        .push<EditActivityResult>(
                          MaterialPageRoute<EditActivityResult>(
                            builder: (_) => EditActivityScreen(
                              createController: () => EditActivityController(
                                service: service,
                                initial: initialActivity,
                              ),
                            ),
                          ),
                        );
                  },
                  child: const Text('Open Editor'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Editor'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('edit-activity-delete-button')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('edit-activity-delete-button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Delete Activity'), findsWidgets);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(service.deleteCalls, hasLength(1));
      expect(service.deleteCalls.single.activityId, 'act-edit-1');
      expect(service.deleteCalls.single.version, 4);
      expect(poppedResult?.deleted, isTrue);
    });
  });
}

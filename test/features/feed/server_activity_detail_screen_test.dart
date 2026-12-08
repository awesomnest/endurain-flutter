import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/screens/server_activity_detail_screen.dart';
import 'package:endurain/features/feed/widgets/activity_detail_stats_section.dart';
import 'package:endurain/features/feed/widgets/activity_elevate_card.dart';
import 'package:endurain/features/feed/widgets/activity_photos_section.dart';
import 'package:endurain/features/feed/widgets/activity_stream_chart.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';
import 'fake_activity_feed_service.dart';

void main() {
  group('ServerActivityDetailController & Screen', () {
    testWidgets(
      'loads detail, streams, and Elevate analytics in parallel and switches chart metrics',
      (tester) async {
        const summary = ServerActivitySummary(
          id: 'act-42',
          name: 'Alpe d Huez',
          description: 'Classic 21 hairpin climb',
          privateNotes: 'Fuelled with 90g carbs/hr',
          activityType: 'ride',
          distance: 55000,
          totalTimerTime: 6300,
          totalElapsedTime: 6600,
          elevationGain: 1520,
          elevationLoss: 420,
          averageSpeed: 8.73,
          maxSpeed: 18.2,
          averageHr: 162,
          maxHr: 184,
          averagePower: 295,
          normalizedPower: 318,
          maxPower: 680,
          averageCad: 88,
          calories: 1950,
          workoutFeeling: 85,
          workoutRpe: 80,
          trackerManufacturer: 'Wahoo',
          trackerModel: 'ELEMNT Bolt',
          city: 'Bourg-d Oisans',
          country: 'France',
          visibility: 'public',
          owner: FeedUserProfile(name: 'Tadej', username: 'tadej'),
        );

        final service = FakeActivityFeedService(
          onGetDetail: (_) async => ServerActivityDetail(
            activity: summary,
            owner: summary.owner,
            laps: const <ServerActivityLap>[
              ServerActivityLap(
                totalDistance: 25000,
                totalTimerTime: 2700,
                enhancedAvgSpeed: 9.25,
                avgHeartRate: 155,
                avgPower: 280,
                totalAscent: 420,
              ),
              ServerActivityLap(
                totalDistance: 30000,
                totalTimerTime: 3600,
                enhancedAvgSpeed: 8.33,
                avgHeartRate: 168,
                avgPower: 310,
                totalAscent: 1100,
              ),
            ],
          ),
          onGetStreams: (_) async => const ServerActivityStreams(
            mapPoints: <LatLng>[LatLng(45.055, 6.028), LatLng(45.091, 6.068)],
            elevation: <StreamSample>[
              StreamSample(index: 0, value: 740, elapsedSeconds: 0),
              StreamSample(index: 1, value: 1850, elapsedSeconds: 3600),
            ],
            heartRate: <StreamSample>[
              StreamSample(index: 0, value: 140, elapsedSeconds: 0),
              StreamSample(index: 1, value: 182, elapsedSeconds: 3600),
            ],
            power: <StreamSample>[
              StreamSample(index: 0, value: 260, elapsedSeconds: 0),
              StreamSample(index: 1, value: 340, elapsedSeconds: 3600),
            ],
          ),
          onGetAnalytics: (_) async => const ServerActivityAnalytics(
            trimp: 165,
            hrss: 112,
            pss: 124,
            stressScore: 124,
            stressSource: 'power',
            intensityFactor: 0.91,
            hrZonesSeconds: <double>[300, 900, 1800, 2400, 900],
            powerZonesSeconds: <double>[400, 800, 1500, 2100, 1000, 400, 100],
          ),
        );

        final controller = ServerActivityDetailController(
          service: service,
          activityId: 'act-42',
          initialSummary: summary,
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          TestMaterialApp(
            child: ServerActivityDetailScreen(
              controller: controller,
              measurementSystem: MeasurementSystem.metric,
              tileServerUrlOverride:
                  'https://tiles.example.test/{z}/{x}/{y}.png',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(service.detailCalls, <String>['act-42']);
        expect(service.streamsCalls, <String>['act-42']);
        expect(service.analyticsCalls, <String>['act-42']);

        // Interactive map is present.
        expect(find.byType(FlutterMap), findsOneWidget);
        expect(find.byTooltip('Recenter route'), findsOneWidget);
        expect(find.byTooltip('Full-screen map'), findsOneWidget);

        // Header + stats (Description is now positioned after Laps with Notes/Device).
        expect(find.text('Alpe d Huez'), findsWidgets);
        expect(find.text('Activity Metrics'), findsOneWidget);
        expect(find.text('55.00 km'), findsOneWidget);
        expect(find.text('318 W'), findsOneWidget);

        // Scroll down to Elevate analytics, streams chart, laps, description, private notes, device.
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();

        expect(find.text('Elevate Training Load'), findsOneWidget);
        expect(find.text('0.91'), findsOneWidget);
        expect(find.text('Heart Rate Zones'), findsOneWidget);
        expect(find.text('Power Zones'), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();

        expect(find.text('Telemetry Streams'), findsOneWidget);
        expect(controller.selectedMetrics, <ActivityStreamMetric>[
          ActivityStreamMetric.elevation,
          ActivityStreamMetric.heartRate,
        ]);

        // Toggle Power chip onto the chart overlay (3rd metric).
        final powerChip = find.descendant(
          of: find.byType(ActivityStreamChart),
          matching: find.text('Power'),
        );
        await tester.ensureVisible(powerChip);
        await tester.pumpAndSettle();
        await tester.tap(powerChip);
        await tester.pumpAndSettle();
        expect(controller.selectedMetrics, <ActivityStreamMetric>[
          ActivityStreamMetric.elevation,
          ActivityStreamMetric.heartRate,
          ActivityStreamMetric.power,
        ]);
        expect(find.textContaining('140 bpm'), findsOneWidget);
        expect(find.textContaining('340 W'), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, -800));
        await tester.pumpAndSettle();

        expect(find.text('Laps & Splits'), findsOneWidget);
        expect(find.text('2 laps'), findsOneWidget);
        expect(find.text('Classic 21 hairpin climb'), findsOneWidget);
        expect(find.text('Private Notes'), findsOneWidget);
        expect(find.text('Fuelled with 90g carbs/hr'), findsOneWidget);
        expect(find.text('Recorded with Wahoo ELEMNT Bolt'), findsOneWidget);
      },
    );

    testWidgets(
      'renders Activity Photos directly after Activity Metrics and before Elevate & Telemetry Streams',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const summary = ServerActivitySummary(
          id: 'act-photos-order',
          name: 'Col du Galibier',
          activityType: 'ride',
          distance: 42000,
          totalTimerTime: 5400,
          media: <ActivityMediaItem>[
            ActivityMediaItem(
              id: 'm-1',
              activityId: 'act-photos-order',
              mediaType: 'image',
              url: 'https://example.test/photos/1.jpg',
            ),
          ],
        );

        final service = FakeActivityFeedService(
          onGetDetail: (_) async =>
              const ServerActivityDetail(activity: summary),
          onGetStreams: (_) async => const ServerActivityStreams(
            elevation: <StreamSample>[
              StreamSample(index: 0, value: 1200, elapsedSeconds: 0),
              StreamSample(index: 1, value: 2642, elapsedSeconds: 5400),
            ],
          ),
          onGetAnalytics: (_) async => const ServerActivityAnalytics(
            stressScore: 110,
            stressSource: 'power',
            intensityFactor: 0.88,
          ),
        );

        final controller = ServerActivityDetailController(
          service: service,
          activityId: 'act-photos-order',
          initialSummary: summary,
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          TestMaterialApp(
            child: ServerActivityDetailScreen(
              controller: controller,
              measurementSystem: MeasurementSystem.metric,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final metricsY = tester
            .getTopLeft(find.byType(ActivityDetailStatsSection))
            .dy;
        final photosY = tester
            .getTopLeft(find.byType(ActivityPhotosSection))
            .dy;
        final elevateY = tester.getTopLeft(find.byType(ActivityElevateCard)).dy;
        final streamsY = tester.getTopLeft(find.byType(ActivityStreamChart)).dy;

        expect(metricsY, lessThan(photosY));
        expect(photosY, lessThan(elevateY));
        expect(elevateY, lessThan(streamsY));
      },
    );

    testWidgets(
      'handles null analytics gracefully and falls back to simplified polyline when map stream is absent',
      (tester) async {
        const summary = ServerActivitySummary(
          id: 'act-99',
          name: 'Follower Easy Run',
          activityType: 'run',
          distance: 8000,
          totalTimerTime: 2400,
          pace: 0.30,
        );

        final service = FakeActivityFeedService(
          onGetDetail: (_) async =>
              const ServerActivityDetail(activity: summary),
          onGetStreams: (_) async => ServerActivityStreams.empty,
          onGetAnalytics: (_) async => null,
        );

        final controller = ServerActivityDetailController(
          service: service,
          activityId: 'act-99',
          initialSummary: summary,
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          TestMaterialApp(
            child: ServerActivityDetailScreen(
              controller: controller,
              measurementSystem: MeasurementSystem.metric,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.error, isNull);
        expect(controller.analytics, isNull);
        expect(find.text('Follower Easy Run'), findsWidgets);
        expect(find.text('Activity Metrics'), findsOneWidget);
        expect(find.text('Elevate Training Load'), findsNothing);
        expect(find.text('Telemetry Streams'), findsNothing);
        expect(find.text('Laps & Splits'), findsNothing);
      },
    );

    test(
      'controller decodes simplifiedPolyline when map stream is empty',
      () async {
        const encoded = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';
        final service = FakeActivityFeedService(
          onGetDetail: (_) async => const ServerActivityDetail(
            activity: ServerActivitySummary(
              id: 'poly-1',
              name: 'Polyline Ride',
              activityType: 'ride',
              distance: 12000,
            ),
          ),
          onGetStreams: (_) async => ServerActivityStreams.empty,
          onGetAnalytics: (_) async => const ServerActivityAnalytics(
            stressScore: 55,
            simplifiedPolyline: encoded,
          ),
        );

        final controller = ServerActivityDetailController(
          service: service,
          activityId: 'poly-1',
        );
        addTearDown(controller.dispose);

        await controller.load();
        expect(controller.routePoints, hasLength(3));
        expect(controller.routePoints.first.latitude, closeTo(38.5, 1e-4));
      },
    );

    test(
      'ServerActivityStreams.fromJson preserves 0-based indices and aligned elevation',
      () {
        final streams = ServerActivityStreams.fromJson(const <String, dynamic>{
          'items': [
            {
              'stream_type': 'map',
              'stream_waypoints': [
                {'lat': 45.0, 'lon': 6.0},
                {'lat': null, 'lon': null}, // invalid waypoint at index 1
                {'lat': 45.01, 'lon': 6.01},
              ],
            },
            {
              'stream_type': 'elevation',
              'stream_waypoints': [
                {'ele': 700.0},
                {'ele': 750.0},
                {'ele': 820.0},
              ],
            },
          ],
        });

        expect(streams.indexedMapPoints, hasLength(2));
        expect(streams.indexedMapPoints[0].index, 0);
        expect(streams.indexedMapPoints[0].elevationMeters, 700.0);
        expect(streams.indexedMapPoints[1].index, 2);
        expect(streams.indexedMapPoints[1].elevationMeters, 820.0);
        expect(streams.mapPoints, hasLength(2));
      },
    );
  });
}

import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/screens/segment_creator_screen.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:endurain/features/analytics/services/segment_range_math.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';

class _FakeSegmentAnalyticsService extends AnalyticsService {
  _FakeSegmentAnalyticsService() : super(apiClient: ApiClient());

  Map<String, Object?>? lastCreateCall;

  @override
  Future<PrivateSegmentItem> createSegment({
    required String activityId,
    required String name,
    String? description,
    required int startIndex,
    required int endIndex,
  }) async {
    lastCreateCall = <String, Object?>{
      'activityId': activityId,
      'name': name,
      'description': description,
      'startIndex': startIndex,
      'endIndex': endIndex,
    };
    return PrivateSegmentItem(
      id: 'seg-new',
      name: name,
      description: description,
      sportCategory: 'ride',
      distanceM: 1200,
      elevationGainM: 80,
      polyline: '??RT',
      createdAt: DateTime.utc(2026, 6, 1),
      version: 1,
    );
  }
}

void main() {
  group('segment_range_math', () {
    test('computes haversine distance, elevation gain, avg grade, and route share', () {
      // ~111.195 m per 0.001 degree of latitude.
      const points = <IndexedMapPoint>[
        IndexedMapPoint(
          index: 0,
          point: LatLng(45.000, 6.000),
          elevationMeters: 500,
        ),
        IndexedMapPoint(
          index: 2,
          point: LatLng(45.005, 6.000),
          elevationMeters: 550,
        ),
        IndexedMapPoint(
          index: 5,
          point: LatLng(45.010, 6.000),
          elevationMeters: 540, // slight descent ignored in gain
        ),
        IndexedMapPoint(
          index: 8,
          point: LatLng(45.015, 6.000),
          elevationMeters: 600,
        ),
        IndexedMapPoint(
          index: 10,
          point: LatLng(45.020, 6.000),
          elevationMeters: 600,
        ),
      ];

      final stats = computeSegmentRangeStats(points, startPos: 1, endPos: 3);
      // Slice covers 0.010 deg latitude (~1112 m) out of 0.020 deg (~2224 m).
      expect(stats.distanceMeters, closeTo(1112, 10));
      expect(stats.elevationGainMeters, closeTo(60, 0.01));
      // Net elevation = 600 - 550 = 50 m over ~1112 m => ~4.5% avg grade.
      expect(stats.averageGradePercent, closeTo(4.5, 0.2));
      expect(stats.routeSharePercent, closeTo(50.0, 0.5));
      // Original stream_waypoints indices preserved.
      expect(stats.startStreamIndex, 2);
      expect(stats.endStreamIndex, 8);
    });

    test('handles missing elevation and short tracks gracefully', () {
      const points = <IndexedMapPoint>[
        IndexedMapPoint(index: 0, point: LatLng(45.0, 6.0)),
        IndexedMapPoint(index: 1, point: LatLng(45.001, 6.0)),
      ];
      final stats = computeSegmentRangeStats(points, startPos: 0, endPos: 1);
      expect(stats.distanceMeters, greaterThan(100));
      expect(stats.elevationGainMeters, 0);
      expect(stats.averageGradePercent, isNull);
      expect(stats.routeSharePercent, closeTo(100, 0.1));
    });
  });

  group('SegmentCreatorScreen', () {
    testWidgets('nudges bounds, validates name, submits createSegment, and pops result', (
      tester,
    ) async {
      final service = _FakeSegmentAnalyticsService();
      const points = <IndexedMapPoint>[
        IndexedMapPoint(index: 10, point: LatLng(45.000, 6.000), elevationMeters: 500),
        IndexedMapPoint(index: 11, point: LatLng(45.002, 6.000), elevationMeters: 520),
        IndexedMapPoint(index: 12, point: LatLng(45.004, 6.000), elevationMeters: 540),
        IndexedMapPoint(index: 13, point: LatLng(45.006, 6.000), elevationMeters: 560),
        IndexedMapPoint(index: 14, point: LatLng(45.008, 6.000), elevationMeters: 580),
      ];

      PrivateSegmentItem? poppedResult;

      await tester.pumpWidget(
        TestMaterialApp(
          child: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  poppedResult = await Navigator.of(context)
                      .push<PrivateSegmentItem>(
                        MaterialPageRoute<PrivateSegmentItem>(
                          builder: (_) => SegmentCreatorScreen(
                            activityId: 'act-99',
                            activityName: 'Mountain Ride',
                            points: points,
                            analyticsService: service,
                          ),
                        ),
                      );
                },
                child: const Text('Open Creator'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Creator'));
      await tester.pumpAndSettle();

      // For <= 10 points, initial range spans 0..4 (stream indices 10..14).
      expect(find.text('Start #10'), findsOneWidget);
      expect(find.text('End #14'), findsOneWidget);

      // Nudge start +1 and end -1 -> indices 11..13.
      await tester.tap(find.byKey(const ValueKey<String>('segment-start-plus')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('segment-end-minus')));
      await tester.pump();
      expect(find.text('Start #11'), findsOneWidget);
      expect(find.text('End #13'), findsOneWidget);

      // Submit with empty name triggers validation error.
      final submitBtn = find.byKey(const ValueKey<String>('segment-submit-button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pump();
      expect(find.text('Please enter a segment name'), findsOneWidget);

      // Fill name + description and submit.
      await tester.enterText(
        find.byKey(const ValueKey<String>('segment-name-field')),
        'Summit Ramp',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('segment-description-field')),
        'Steady 8% climb',
      );
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(service.lastCreateCall, <String, Object?>{
        'activityId': 'act-99',
        'name': 'Summit Ramp',
        'description': 'Steady 8% climb',
        'startIndex': 11,
        'endIndex': 13,
      });
      expect(poppedResult?.id, 'seg-new');
      expect(poppedResult?.name, 'Summit Ramp');
    });
  });
}

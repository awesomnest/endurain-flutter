import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/activity_stream_chart.dart';
import 'package:endurain/features/feed/widgets/activity_stream_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';
import 'fake_activity_feed_service.dart';

void main() {
  group('computeCumulativeDistances', () {
    test('computes Haversine distances from map points and resamples', () {
      final distances = computeCumulativeDistances(
        mapPoints: const <LatLng>[
          LatLng(45.0, 6.0),
          LatLng(45.009, 6.0), // ~1 km north
          LatLng(45.018, 6.0), // ~2 km north
        ],
        speedSamples: const <StreamSample>[],
        sampleCount: 5,
        totalDistanceMeters: null,
      );

      expect(distances, hasLength(5));
      expect(distances.first, 0.0);
      expect(distances.last, closeTo(2001.5, 10.0));
      expect(distances[2], closeTo(distances.last / 2, 5.0));
    });

    test('integrates speed samples when map points are empty', () {
      final distances = computeCumulativeDistances(
        mapPoints: const <LatLng>[],
        speedSamples: const <StreamSample>[
          StreamSample(index: 0, value: 10, elapsedSeconds: 0),
          StreamSample(index: 1, value: 10, elapsedSeconds: 100),
        ],
        sampleCount: 3,
        totalDistanceMeters: null,
      );

      expect(distances, <double>[0.0, 500.0, 1000.0]);
    });

    test('falls back to linear totalDistanceMeters distribution', () {
      final distances = computeCumulativeDistances(
        mapPoints: const <LatLng>[],
        speedSamples: const <StreamSample>[],
        sampleCount: 5,
        totalDistanceMeters: 10000,
      );

      expect(distances, <double>[0, 2500, 5000, 7500, 10000]);
    });
  });

  group('Multi-overlay telemetry controller & ActivityStreamChart', () {
    const streams = ServerActivityStreams(
      mapPoints: <LatLng>[
        LatLng(45.0, 6.0),
        LatLng(45.045, 6.0),
        LatLng(45.09, 6.0),
      ],
      elevation: <StreamSample>[
        StreamSample(index: 0, value: 500, elapsedSeconds: 0),
        StreamSample(index: 1, value: 750, elapsedSeconds: 900),
        StreamSample(index: 2, value: 1000, elapsedSeconds: 1800),
      ],
      heartRate: <StreamSample>[
        StreamSample(index: 0, value: 135, elapsedSeconds: 0),
        StreamSample(index: 1, value: 158, elapsedSeconds: 900),
        StreamSample(index: 2, value: 176, elapsedSeconds: 1800),
      ],
      power: <StreamSample>[
        StreamSample(index: 0, value: 210, elapsedSeconds: 0),
        StreamSample(index: 1, value: 270, elapsedSeconds: 900),
        StreamSample(index: 2, value: 330, elapsedSeconds: 1800),
      ],
      speed: <StreamSample>[
        StreamSample(index: 0, value: 8.0, elapsedSeconds: 0),
        StreamSample(index: 1, value: 9.0, elapsedSeconds: 900),
        StreamSample(index: 2, value: 10.0, elapsedSeconds: 1800),
      ],
    );

    test('controller defaults to [elevation, speed], caps at 3, and replaces oldest non-elevation metric', () async {
      final service = FakeActivityFeedService(
        onGetDetail: (_) async => const ServerActivityDetail(
          activity: ServerActivitySummary(
            id: 'a-1',
            name: 'Tempo Ride',
            activityType: 'ride',
            distance: 10000,
          ),
        ),
        onGetStreams: (_) async => streams,
      );
      final controller = ServerActivityDetailController(
        service: service,
        activityId: 'a-1',
      );
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.selectedMetrics, <ActivityStreamMetric>[
        ActivityStreamMetric.elevation,
        ActivityStreamMetric.speed,
      ]);

      // Add 3rd metric.
      controller.toggleMetric(ActivityStreamMetric.heartRate);
      expect(controller.selectedMetrics, <ActivityStreamMetric>[
        ActivityStreamMetric.elevation,
        ActivityStreamMetric.speed,
        ActivityStreamMetric.heartRate,
      ]);

      // Adding 4th replaces oldest non-elevation metric (speed).
      controller.toggleMetric(ActivityStreamMetric.power);
      expect(controller.selectedMetrics, <ActivityStreamMetric>[
        ActivityStreamMetric.elevation,
        ActivityStreamMetric.heartRate,
        ActivityStreamMetric.power,
      ]);

      // Toggling active metric removes it down to minimum 1.
      controller.toggleMetric(ActivityStreamMetric.heartRate);
      controller.toggleMetric(ActivityStreamMetric.power);
      expect(controller.selectedMetrics, <ActivityStreamMetric>[
        ActivityStreamMetric.elevation,
      ]);
      // Cannot remove the last remaining metric.
      controller.toggleMetric(ActivityStreamMetric.elevation);
      expect(controller.selectedMetrics, <ActivityStreamMetric>[
        ActivityStreamMetric.elevation,
      ]);
    });

    testWidgets(
      'renders dual Y-axis painter, toggles Time/Distance, and shows live multi-series scrub pills',
      (tester) async {
        var selected = <ActivityStreamMetric>[
          ActivityStreamMetric.elevation,
          ActivityStreamMetric.heartRate,
        ];
        var xMode = StreamXAxisMode.time;

        await tester.pumpWidget(
          TestMaterialApp(
            child: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: SingleChildScrollView(
                  child: ActivityStreamChart(
                    streams: streams,
                    selectedMetrics: selected,
                    onToggleMetric: (metric) {
                      setState(() {
                        if (selected.contains(metric) && selected.length > 1) {
                          selected = <ActivityStreamMetric>[
                            for (final m in selected)
                              if (m != metric) m,
                          ];
                        } else if (!selected.contains(metric)) {
                          selected = <ActivityStreamMetric>[
                            ...selected,
                            metric,
                          ];
                        }
                      });
                    },
                    xAxisMode: xMode,
                    onXAxisModeChanged: (next) => setState(() => xMode = next),
                    totalDistanceMeters: 10000,
                    measurementSystem: MeasurementSystem.metric,
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Telemetry Streams'), findsOneWidget);
        expect(find.text('Tap metrics to overlay (up to 3)'), findsOneWidget);
        expect(find.text('Time'), findsOneWidget);
        expect(find.text('Distance'), findsOneWidget);

        // Verify painter receives 2 series (enabling dual Y-axes).
        final customPaint = tester.widget<CustomPaint>(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is ActivityStreamAreaPainter,
          ),
        );
        final painter = customPaint.painter! as ActivityStreamAreaPainter;
        expect(painter.series, hasLength(2));
        expect(painter.xTickLabels.first, '0:00');
        expect(painter.xTickLabels.last, '30:00');

        // Switch to Distance X-axis mode.
        await tester.tap(find.text('Distance'));
        await tester.pumpAndSettle();
        expect(xMode, StreamXAxisMode.distance);

        final distPaint = tester.widget<CustomPaint>(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is ActivityStreamAreaPainter,
          ),
        );
        final distPainter = distPaint.painter! as ActivityStreamAreaPainter;
        expect(distPainter.xTickLabels.last, contains('km'));

        // Tap center of chart to scrub and verify both overlaid values appear.
        final chartFinder = find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter is ActivityStreamAreaPainter,
        );
        await tester.tapAt(tester.getCenter(chartFinder));
        await tester.pumpAndSettle();

        expect(find.text('750 m'), findsOneWidget);
        expect(find.text('158 bpm'), findsOneWidget);
      },
    );
  });
}

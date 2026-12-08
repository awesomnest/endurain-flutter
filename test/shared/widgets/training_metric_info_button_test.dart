import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/zones_panel_widget.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/activity_elevate_card.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';

void main() {
  setUp(() {
    PlatformUtils.debugIsApplePlatformOverride = false;
  });

  tearDown(PlatformUtils.debugResetOverrides);

  group('TrainingMetricInfoButton', () {
    testWidgets('opens Pace Zones explanation with Athlete Settings guidance', (
      tester,
    ) async {
      await tester.pumpWidget(
        const TestMaterialApp(
          child: Scaffold(
            body: Center(
              child: TrainingMetricInfoButton(
                topic: TrainingMetricInfoTopic.paceZones,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byTooltip('About Pace Zones'));
      await tester.pumpAndSettle();

      expect(find.text('Pace Zones'), findsOneWidget);
      expect(find.textContaining('Running Threshold Pace'), findsWidgets);
      expect(find.textContaining('Athlete Settings'), findsOneWidget);

      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text('Pace Zones'), findsNothing);
    });

    testWidgets('explains HR Zones, Power Zones, and Elevate Training Load', (
      tester,
    ) async {
      const topics =
          <({TrainingMetricInfoTopic topic, String title, String keyword})>[
            (
              topic: TrainingMetricInfoTopic.hrZones,
              title: 'Heart Rate Zones',
              keyword: 'Max HR',
            ),
            (
              topic: TrainingMetricInfoTopic.powerZones,
              title: 'Power Zones',
              keyword: 'FTP',
            ),
            (
              topic: TrainingMetricInfoTopic.trainingLoad,
              title: 'Elevate Training Load',
              keyword: 'Intensity Factor (IF)',
            ),
            (
              topic: TrainingMetricInfoTopic.fitnessPmc,
              title: 'Fitness, Fatigue & Form (PMC)',
              keyword: '42-day',
            ),
            (
              topic: TrainingMetricInfoTopic.progressions,
              title: 'Year Progressions',
              keyword: 'cumulative',
            ),
            (
              topic: TrainingMetricInfoTopic.bestEfforts,
              title: 'Personal Records & Best Efforts',
              keyword: 'peak average power',
            ),
            (
              topic: TrainingMetricInfoTopic.heatmap,
              title: 'Activity Heatmap',
              keyword: 'overlapping tracks',
            ),
            (
              topic: TrainingMetricInfoTopic.segments,
              title: 'Private Segments',
              keyword: 'Rematch',
            ),
            (
              topic: TrainingMetricInfoTopic.eddingtonRewind,
              title: 'Eddington Number & Rewind',
              keyword: 'Eddington Number (E)',
            ),
          ];

      for (final entry in topics) {
        await tester.pumpWidget(
          TestMaterialApp(
            child: Scaffold(body: TrainingMetricInfoButton(topic: entry.topic)),
          ),
        );
        await tester.tap(find.byTooltip('About ${entry.title}'));
        await tester.pumpAndSettle();

        expect(find.text(entry.title), findsOneWidget);
        expect(find.textContaining(entry.keyword), findsWidgets);

        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets(
      'ActivityElevateCard renders info buttons for load & all zones',
      (tester) async {
        await tester.pumpWidget(
          const TestMaterialApp(
            child: Scaffold(
              body: SingleChildScrollView(
                child: ActivityElevateCard(
                  analytics: ServerActivityAnalytics(
                    stressScore: 88,
                    stressSource: 'power',
                    intensityFactor: 0.85,
                    hrZonesSeconds: <double>[120, 300, 600, 300, 60],
                    powerZonesSeconds: <double>[
                      100,
                      200,
                      400,
                      300,
                      100,
                      50,
                      10,
                    ],
                    paceZonesSeconds: <double>[60, 240, 360, 180, 60],
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.byTooltip('About Elevate Training Load'), findsOneWidget);
        expect(find.byTooltip('About Heart Rate Zones'), findsOneWidget);
        expect(find.byTooltip('About Power Zones'), findsOneWidget);
        expect(find.byTooltip('About Pace Zones'), findsOneWidget);
      },
    );

    testWidgets(
      'ZonesPanelWidget adapts info button topic to selected metric',
      (tester) async {
        await tester.pumpWidget(
          TestMaterialApp(
            child: Scaffold(
              body: ZonesPanelWidget(
                data: null,
                selectedMetric: AnalyticsZoneMetric.pace,
                onMetricChanged: (_) {},
              ),
            ),
          ),
        );

        expect(find.byTooltip('About Pace Zones'), findsOneWidget);
        await tester.tap(find.byTooltip('About Pace Zones'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Running Threshold Pace'), findsWidgets);
      },
    );
  });
}

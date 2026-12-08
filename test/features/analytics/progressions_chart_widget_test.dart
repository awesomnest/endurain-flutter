import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/progressions_chart_painter.dart';
import 'package:endurain/features/analytics/widgets/progressions_panel_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';

void main() {
  group('Progression formatters & step interpolation', () {
    test('formatDayOfYearLabel formats key calendar days', () {
      expect(formatDayOfYearLabel(1), 'Jan 1');
      expect(formatDayOfYearLabel(226), 'Aug 14');
      expect(formatDayOfYearLabel(365), 'Dec 31');
      expect(formatDayOfYearLabel(366), 'Dec 31');
    });

    test('formats labels, full values, axis ticks, and deltas for all 8 metrics', () {
      expect(
        AnalyticsProgressionMetric.values.map(formatProgressionMetricLabel),
        const [
          'Distance',
          'Time Rode',
          'Total Time',
          'Climb',
          'Descent',
          'Activities',
          'Load',
          'Calories',
        ],
      );

      expect(
        formatProgressionMetricValue(AnalyticsProgressionMetric.distance, 412000),
        '412 km',
      );
      expect(
        formatProgressionMetricValue(AnalyticsProgressionMetric.time, 7500),
        '2h 5m',
      );
      expect(
        formatProgressionMetricValue(AnalyticsProgressionMetric.elapsedTime, 9000),
        '2h 30m',
      );
      expect(
        formatProgressionMetricValue(AnalyticsProgressionMetric.elevation, 1250),
        '1250 m',
      );
      expect(
        formatProgressionMetricValue(
          AnalyticsProgressionMetric.elevationLoss,
          980,
        ),
        '980 m',
      );
      expect(
        formatProgressionMetricValue(AnalyticsProgressionMetric.count, 42),
        '42',
      );
      expect(
        formatProgressionMetricValue(AnalyticsProgressionMetric.stress, 310),
        '310 TSS',
      );
      expect(
        formatProgressionMetricValue(AnalyticsProgressionMetric.calories, 18400),
        '18400 kcal',
      );

      expect(
        formatProgressionAxisTick(AnalyticsProgressionMetric.distance, 1500000),
        '1.5k km',
      );
      expect(
        formatProgressionAxisTick(AnalyticsProgressionMetric.time, 36000),
        '10h',
      );
      expect(
        formatProgressionAxisTick(AnalyticsProgressionMetric.calories, 2500),
        '2.5k',
      );
      expect(
        formatProgressionDelta(AnalyticsProgressionMetric.distance, 412000),
        '+412 km',
      );
      expect(
        formatProgressionDelta(AnalyticsProgressionMetric.distance, -5500),
        '−5.5 km',
      );
    });

    test('interpolateProgressionValue step-interpolates by dayOfYear', () {
      const series = YearProgressionSeries(
        year: 2026,
        totalValue: 1000,
        points: [
          YearProgressionPoint(dayOfYear: 30, cumulativeValue: 200),
          YearProgressionPoint(dayOfYear: 120, cumulativeValue: 650),
          YearProgressionPoint(dayOfYear: 250, cumulativeValue: 1000),
        ],
      );

      expect(interpolateProgressionValue(series, 1), 0);
      expect(interpolateProgressionValue(series, 29), 0);
      expect(interpolateProgressionValue(series, 30), 200);
      expect(interpolateProgressionValue(series, 100), 200);
      expect(interpolateProgressionValue(series, 120), 650);
      expect(interpolateProgressionValue(series, 300), 1000);
    });
  });

  group('ProgressionsChartWidget & ProgressionsPanelWidget', () {
    testWidgets(
      'supports 8 metrics, touch scrubbing with YoY delta, year toggles, and info modal',
      (tester) async {
        AnalyticsProgressionMetric? selected;
        const data = YearProgressionsData(
          metric: AnalyticsProgressionMetric.distance,
          sportCategory: 'ride',
          years: [
            YearProgressionSeries(
              year: 2025,
              totalValue: 1000000,
              points: [
                YearProgressionPoint(dayOfYear: 1, cumulativeValue: 10000),
                YearProgressionPoint(dayOfYear: 150, cumulativeValue: 500000),
                YearProgressionPoint(dayOfYear: 365, cumulativeValue: 1000000),
              ],
            ),
            YearProgressionSeries(
              year: 2026,
              totalValue: 912000,
              points: [
                YearProgressionPoint(dayOfYear: 1, cumulativeValue: 20000),
                YearProgressionPoint(dayOfYear: 150, cumulativeValue: 912000),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          TestScaffoldApp(
            child: SingleChildScrollView(
              child: ProgressionsPanelWidget(
                progressions: data,
                bestEfforts: null,
                selectedMetric: AnalyticsProgressionMetric.distance,
                onMetricChanged: (m) => selected = m,
              ),
            ),
          ),
        );
        await tester.pump();

        // All 8 metric chips exist; tap Calories.
        for (final metric in AnalyticsProgressionMetric.values) {
          expect(
            find.byKey(
              ValueKey<String>('progression-metric-${metric.apiValue}'),
            ),
            findsOneWidget,
          );
        }
        final calChip = find.byKey(
          const ValueKey<String>('progression-metric-calories'),
        );
        await tester.ensureVisible(calChip);
        await tester.tap(calChip);
        await tester.pump();
        expect(selected, AnalyticsProgressionMetric.calories);

        // Tap center of chart to scrub -> shows readout with YoY delta (+412 km vs 2025).
        final chartArea = find.byKey(
          const ValueKey<String>('progressions-chart-gesture-area'),
        );
        await tester.tap(chartArea);
        await tester.pump();
        expect(
          find.byKey(const ValueKey<String>('progressions-scrub-readout')),
          findsOneWidget,
        );
        expect(find.text('+412 km vs 2025'), findsOneWidget);
        expect(find.text('2026: 912 km'), findsOneWidget);
        expect(find.text('2025: 500 km'), findsOneWidget);

        // Toggle 2025 off -> YoY delta hides while 2026 stays visible.
        await tester.tap(find.byKey(const ValueKey<String>('progression-year-2025')));
        await tester.pump();
        expect(find.text('+412 km vs 2025'), findsNothing);
        expect(find.text('2026: 912 km'), findsOneWidget);

        // Re-enable 2025.
        await tester.tap(find.byKey(const ValueKey<String>('progression-year-2025')));
        await tester.pump();
        expect(find.text('+412 km vs 2025'), findsOneWidget);

        // Open Info modal explaining Time Rode vs Total Time.
        await tester.tap(find.byTooltip('About Year Progressions'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Time Rode'), findsWidgets);
        expect(find.textContaining('Total Time'), findsWidgets);
        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();
      },
    );
  });
}

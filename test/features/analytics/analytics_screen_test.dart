import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/controllers/analytics_controller.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/screens/analytics_screen.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/heatmap_panel_widget.dart';
import 'package:endurain/features/analytics/widgets/pmc_chart_widget.dart';
import 'package:endurain/features/analytics/widgets/progressions_panel_widget.dart';
import 'package:endurain/features/analytics/widgets/rewind_panel_widget.dart';
import 'package:endurain/features/analytics/widgets/segments_panel_widget.dart';
import 'package:endurain/features/analytics/widgets/zones_panel_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';

class _ScreenFakeAnalyticsService extends AnalyticsService {
  _ScreenFakeAnalyticsService() : super(apiClient: ApiClient());

  Exception? nextError;
  bool emptyMode = false;
  Completer<FitnessTrendData>? fitnessGate;
  Completer<List<SegmentEffortItem>>? effortsGate;
  int lastYearRequested = 2026;
  int lastFitnessDaysRequested = 180;

  @override
  Future<List<AthleteSettingsRecord>> fetchAthleteSettings({
    int pageNumber = 1,
    int numRecords = 50,
  }) async {
    if (emptyMode) return const <AthleteSettingsRecord>[];
    return const [
      AthleteSettingsRecord(
        id: 'as-1',
        effectiveFrom: '2026-04-01',
        maxHr: 190,
        restingHr: 52,
        lthr: 172,
        ftpWatts: 265,
        runningThresholdPaceSecKm: 255,
        weightKg: 71.0,
        version: 1,
      ),
    ];
  }

  @override
  Future<FitnessTrendData> getFitnessTrend({
    int days = 180,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    lastFitnessDaysRequested = days;
    if (fitnessGate != null) return fitnessGate!.future;
    if (nextError != null) throw nextError!;
    if (emptyMode) {
      return FitnessTrendData(
        startDate: '2026-01-01',
        endDate: '2026-06-30',
        sportCategory: sportCategory.apiValue,
        currentCtl: 0,
        currentAtl: 0,
        currentTsb: 0,
        currentFormZone: AnalyticsFormZone.neutral,
        points: const <FitnessTrendPoint>[],
      );
    }
    return FitnessTrendData(
      startDate: '2026-01-01',
      endDate: '2026-06-30',
      sportCategory: sportCategory.apiValue,
      currentCtl: 58.2,
      currentAtl: 51.0,
      currentTsb: 7.2,
      currentFormZone: AnalyticsFormZone.optimal,
      points: const [
        FitnessTrendPoint(
          date: '2026-06-28',
          stressScore: 45,
          ctl: 56.0,
          atl: 49.0,
          tsb: 7.0,
          formZone: AnalyticsFormZone.overload,
        ),
        FitnessTrendPoint(
          date: '2026-06-29',
          stressScore: 80,
          ctl: 57.1,
          atl: 52.0,
          tsb: 5.1,
          formZone: AnalyticsFormZone.fresh,
        ),
        FitnessTrendPoint(
          date: '2026-06-30',
          stressScore: 0,
          ctl: 58.2,
          atl: 51.0,
          tsb: 7.2,
          formZone: AnalyticsFormZone.transition,
        ),
      ],
    );
  }

  @override
  Future<ZoneDistributionData> getZoneDistribution({
    int days = 90,
    AnalyticsZoneMetric metric = AnalyticsZoneMetric.hr,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    if (nextError != null) throw nextError!;
    if (emptyMode) {
      return ZoneDistributionData(
        metric: metric,
        sportCategory: sportCategory.apiValue,
        days: days,
        totalSeconds: 0,
        zones: const <ZoneDistributionBucket>[],
      );
    }
    return ZoneDistributionData(
      metric: metric,
      sportCategory: sportCategory.apiValue,
      days: days,
      totalSeconds: 10800,
      zones: const [
        ZoneDistributionBucket(
          zone: 1,
          label: 'Recovery',
          minValue: null,
          maxValue: 130,
          seconds: 1800,
          percentage: 16.7,
        ),
        ZoneDistributionBucket(
          zone: 2,
          label: 'Aerobic',
          minValue: 130,
          maxValue: 150,
          seconds: 3600,
          percentage: 33.3,
        ),
        ZoneDistributionBucket(
          zone: 3,
          label: 'Tempo',
          minValue: 150,
          maxValue: 165,
          seconds: 2400,
          percentage: 22.2,
        ),
        ZoneDistributionBucket(
          zone: 4,
          label: 'Threshold',
          minValue: 165,
          maxValue: 180,
          seconds: 1800,
          percentage: 16.7,
        ),
        ZoneDistributionBucket(
          zone: 5,
          label: 'VO2 Max',
          minValue: 180,
          maxValue: null,
          seconds: 1200,
          percentage: 11.1,
        ),
      ],
    );
  }

  @override
  Future<YearProgressionsData> getYearProgressions({
    AnalyticsProgressionMetric metric = AnalyticsProgressionMetric.distance,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    if (nextError != null) throw nextError!;
    if (emptyMode) {
      return YearProgressionsData(
        metric: metric,
        sportCategory: sportCategory.apiValue,
        years: const <YearProgressionSeries>[],
      );
    }
    return YearProgressionsData(
      metric: metric,
      sportCategory: sportCategory.apiValue,
      years: const [
        YearProgressionSeries(
          year: 2025,
          totalValue: 1200000,
          points: [
            YearProgressionPoint(dayOfYear: 180, cumulativeValue: 1200000),
          ],
        ),
        YearProgressionSeries(
          year: 2026,
          totalValue: 850000,
          points: [
            YearProgressionPoint(dayOfYear: 10, cumulativeValue: 100000),
            YearProgressionPoint(dayOfYear: 150, cumulativeValue: 850000),
          ],
        ),
      ],
    );
  }

  @override
  Future<BestEffortsData> getBestEfforts({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    if (nextError != null) throw nextError!;
    if (emptyMode) {
      return BestEffortsData(
        sportCategory: sportCategory.apiValue,
        records: const <BestEffortRecord>[],
      );
    }
    final runBest = BestEffortItem(
      id: 'be-run',
      activityId: 'act-run',
      sportCategory: 'run',
      effortKey: '5k',
      elapsedSeconds: 1180,
      averagePower: null,
      distanceM: 5000,
      achievedAt: DateTime.utc(2026, 4, 15),
    );
    final powerBest = BestEffortItem(
      id: 'be-pwr',
      activityId: 'act-ride',
      sportCategory: 'ride',
      effortKey: 'power_20m',
      elapsedSeconds: 1200,
      averagePower: 305,
      distanceM: 12500,
      achievedAt: DateTime.utc(2026, 5, 1),
    );
    return BestEffortsData(
      sportCategory: sportCategory.apiValue,
      records: [
        BestEffortRecord(
          sportCategory: 'run',
          effortKey: '5k',
          best: runBest,
          history: [runBest, runBest],
        ),
        BestEffortRecord(
          sportCategory: 'ride',
          effortKey: 'power_20m',
          best: powerBest,
          history: [powerBest],
        ),
      ],
    );
  }

  @override
  Future<HeatmapData> getHeatmap({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
    String? startDate,
    String? endDate,
  }) async {
    if (nextError != null) throw nextError!;
    if (emptyMode) {
      return HeatmapData(
        sportCategory: sportCategory.apiValue,
        trackCount: 0,
        tracks: const <HeatmapTrack>[],
      );
    }
    return HeatmapData(
      sportCategory: sportCategory.apiValue,
      trackCount: 5,
      tracks: const [
        HeatmapTrack(
          activityId: 'act-1',
          activityDate: '2026-04-01',
          sportCategory: 'run',
          polyline: r'_p~iF~ps|U_ulLnnqC_mqNvxq`@',
          minLat: 38.5,
          maxLat: 43.252,
          minLon: -126.453,
          maxLon: -120.2,
        ),
        HeatmapTrack(
          activityId: 'act-2',
          activityDate: '2026-04-05',
          sportCategory: 'ride',
          polyline: '??RT',
          minLat: -0.0001,
          maxLat: 0.0,
          minLon: 0.0,
          maxLon: 0.0001,
        ),
        HeatmapTrack(
          activityId: 'act-3',
          activityDate: '2026-04-06',
          sportCategory: 'swim',
          polyline: '??RT',
          minLat: 0.0,
          maxLat: 0.0001,
          minLon: 0.0,
          maxLon: 0.0001,
        ),
        HeatmapTrack(
          activityId: 'act-4',
          activityDate: '2026-04-07',
          sportCategory: 'walk',
          polyline: '??RT',
          minLat: 0.0,
          maxLat: 0.0001,
          minLon: 0.0,
          maxLon: 0.0001,
        ),
        HeatmapTrack(
          activityId: 'act-5',
          activityDate: '2026-04-08',
          sportCategory: 'other',
          polyline: '??RT',
          minLat: 0.0,
          maxLat: 0.0001,
          minLon: 0.0,
          maxLon: 0.0001,
        ),
      ],
    );
  }

  @override
  Future<List<PrivateSegmentItem>> listSegments({
    int pageNumber = 1,
    int numRecords = 50,
  }) async {
    if (nextError != null) throw nextError!;
    if (emptyMode) return const <PrivateSegmentItem>[];
    return [
      PrivateSegmentItem(
        id: 'seg-1',
        name: 'Summit Climb',
        description: '8% average grade',
        sportCategory: 'ride',
        distanceM: 3200,
        elevationGainM: 260,
        polyline: '??RT',
        createdAt: DateTime.utc(2026, 1, 10),
        version: 1,
      ),
      PrivateSegmentItem(
        id: 'seg-2',
        name: 'Park Sprint',
        description: null,
        sportCategory: 'run',
        distanceM: 600,
        elevationGainM: 5,
        polyline: '??RT',
        createdAt: DateTime.utc(2026, 2, 12),
        version: 2,
      ),
    ];
  }

  @override
  Future<List<SegmentEffortItem>> listSegmentEfforts(
    String segmentId, {
    int pageNumber = 1,
    int numRecords = 25,
  }) async {
    if (effortsGate != null) return effortsGate!.future;
    if (segmentId == 'seg-2') return const <SegmentEffortItem>[];
    return [
      SegmentEffortItem(
        id: 'eff-1',
        segmentId: segmentId,
        activityId: 'act-10',
        elapsedSeconds: 510,
        movingSeconds: 505,
        averageHr: 174,
        averagePower: 315,
        averageSpeed: 6.3,
        achievedAt: DateTime.utc(2026, 5, 2),
      ),
      SegmentEffortItem(
        id: 'eff-2',
        segmentId: segmentId,
        activityId: 'act-11',
        elapsedSeconds: 540,
        movingSeconds: 535,
        averageHr: null,
        averagePower: null,
        averageSpeed: null,
        achievedAt: DateTime.utc(2026, 4, 20),
      ),
    ];
  }

  @override
  Future<SegmentRematchResult> rematchSegment(String segmentId) async {
    return SegmentRematchResult(segmentId: segmentId, effortsMatched: 2);
  }

  @override
  Future<EddingtonData> getEddington({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.ride,
  }) async {
    if (emptyMode) {
      return EddingtonData(
        sportCategory: sportCategory.apiValue,
        eddingtonNumber: 0,
        daysNeededForNext: 1,
        totalActiveDays: 0,
        histogram: const <EddingtonHistogramBin>[],
      );
    }
    return EddingtonData(
      sportCategory: sportCategory.apiValue,
      eddingtonNumber: 42,
      daysNeededForNext: 3,
      totalActiveDays: 110,
      histogram: const [
        EddingtonHistogramBin(distanceKm: 42, daysCompleted: 42, daysNeeded: 0),
        EddingtonHistogramBin(distanceKm: 43, daysCompleted: 40, daysNeeded: 3),
      ],
    );
  }

  @override
  Future<CalendarData> getCalendar({
    required int year,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    lastYearRequested = year;
    return CalendarData(
      year: year,
      sportCategory: sportCategory.apiValue,
      activeDays: 95,
      longestStreakDays: 18,
      currentStreakDays: 4,
      days: const [
        CalendarDaySummary(
          date: '2026-05-14',
          activityCount: 2,
          distanceM: 42500,
          movingTimeS: 7200,
          elevationGainM: 610,
          stressScore: 115,
          sports: ['ride', 'run'],
        ),
        CalendarDaySummary(
          date: '2026-01-03',
          activityCount: 1,
          distanceM: 10000,
          movingTimeS: 3000,
          elevationGainM: 90,
          stressScore: 55,
          sports: ['run'],
        ),
      ],
    );
  }

  @override
  Future<RewindData> getRewind({required int year}) async {
    if (emptyMode) {
      return RewindData(
        year: year,
        totalActivities: 0,
        totalDistanceM: 0,
        totalMovingTimeS: 0,
        totalElevationGainM: 0,
        totalStressScore: 0,
        activeDays: 0,
        longestStreakDays: 0,
        mostActiveMonth: null,
        bySport: const <RewindSportBreakdown>[],
        longestDistanceActivity: null,
        biggestClimbActivity: null,
        hardestEffortActivity: null,
        peakCtl: 0,
        eddingtonRunKm: 0,
        eddingtonRideKm: 0,
        personalRecordsCount: 0,
      );
    }
    return RewindData(
      year: year,
      totalActivities: 120,
      totalDistanceM: 2800000,
      totalMovingTimeS: 410000,
      totalElevationGainM: 32000,
      totalStressScore: 7100,
      activeDays: 95,
      longestStreakDays: 18,
      mostActiveMonth: 5,
      bySport: const [
        RewindSportBreakdown(
          sportCategory: 'ride',
          activityCount: 60,
          distanceM: 2000000,
          movingTimeS: 250000,
          elevationGainM: 25000,
          stressScore: 4300,
        ),
        RewindSportBreakdown(
          sportCategory: 'run',
          activityCount: 40,
          distanceM: 700000,
          movingTimeS: 120000,
          elevationGainM: 6000,
          stressScore: 2200,
        ),
        RewindSportBreakdown(
          sportCategory: 'swim',
          activityCount: 10,
          distanceM: 50000,
          movingTimeS: 20000,
          elevationGainM: 0,
          stressScore: 300,
        ),
        RewindSportBreakdown(
          sportCategory: 'walk',
          activityCount: 5,
          distanceM: 30000,
          movingTimeS: 12000,
          elevationGainM: 500,
          stressScore: 150,
        ),
        RewindSportBreakdown(
          sportCategory: 'other',
          activityCount: 5,
          distanceM: 20000,
          movingTimeS: 8000,
          elevationGainM: 500,
          stressScore: 150,
        ),
      ],
      longestDistanceActivity: const RewindHighlight(
        activityId: 'act-long',
        activityDate: '2026-05-10',
        sportCategory: 'ride',
        value: 162000,
      ),
      biggestClimbActivity: const RewindHighlight(
        activityId: 'act-climb',
        activityDate: '2026-05-15',
        sportCategory: 'ride',
        value: 2400,
      ),
      hardestEffortActivity: const RewindHighlight(
        activityId: 'act-hard',
        activityDate: '2026-05-20',
        sportCategory: 'run',
        value: 192,
      ),
      peakCtl: 74.3,
      eddingtonRunKm: 19,
      eddingtonRideKm: 42,
      personalRecordsCount: 9,
    );
  }

  @override
  Future<RecomputeResult> recompute() async {
    return const RecomputeResult(activitiesProcessed: 120, segmentsMatched: 14);
  }
}

void main() {
  group('AnalyticsScreen end-to-end interactions', () {
    testWidgets(
      'switches across all 6 panels, filters, recomputes, and refreshes',
      (tester) async {
        final service = _ScreenFakeAnalyticsService();
        await tester.pumpWidget(
          TestMaterialApp(
            child: AnalyticsScreen(
              createController: () =>
                  AnalyticsController(service: service, initialYear: 2026),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Fitness panel loaded
        expect(find.text('Fitness & Form · All'), findsOneWidget);
        expect(find.text('58.2'), findsOneWidget);
        expect(find.text('+7.2'), findsOneWidget);

        // Change timeframe to 90d & sport to Run
        await tester.tap(find.text('90d'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-sport-run')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Fitness & Form · Run'), findsOneWidget);

        // Trigger Recompute & verify status banner
        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-recompute-button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Processed 120 activities · 14 segment matches'),
          findsOneWidget,
        );

        // 2. Zones panel
        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-section-zones')),
        );
        await tester.pumpAndSettle();
        expect(find.text('HR Zones · Run'), findsOneWidget);
        await tester.tap(find.text('Power'));
        await tester.pumpAndSettle();
        expect(find.text('Power Zones · Run'), findsOneWidget);
        await tester.tap(find.text('Pace'));
        await tester.pumpAndSettle();
        expect(find.text('Pace Zones · Run'), findsOneWidget);

        // 3. Progressions & PRs panel
        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-section-progressions')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Year Progressions · Distance (Run)'), findsOneWidget);
        expect(find.text('Personal Records · Run'), findsOneWidget);
        expect(find.text('5K'), findsOneWidget);
        expect(find.text('305 W'), findsOneWidget);
        for (final metricLabel in const [
          'Time Rode',
          'Total Time',
          'Climb',
          'Descent',
          'Activities',
          'Load',
          'Calories',
        ]) {
          final chip = find.text(metricLabel);
          await tester.ensureVisible(chip);
          await tester.tap(chip);
          await tester.pumpAndSettle();
        }

        // 4. Heatmap panel
        await tester.drag(find.byType(ListView).first, const Offset(0, 400));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-section-heatmap')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Activity Heatmap · Run'), findsOneWidget);
        expect(find.text('5 tracks'), findsOneWidget);

        // 5. Segments panel
        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-section-segments')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Summit Climb'), findsOneWidget);
        // Expand first segment and check efforts
        await tester.tap(find.text('Summit Climb'));
        await tester.pumpAndSettle();
        expect(find.text('#1'), findsOneWidget);
        expect(find.text('#2'), findsOneWidget);
        // Expand second segment (empty efforts)
        final parkSprint = find.text('Park Sprint');
        await tester.ensureVisible(parkSprint);
        await tester.pumpAndSettle();
        await tester.tap(parkSprint);
        await tester.pumpAndSettle();
        expect(
          find.text('No matched efforts yet. Tap Rematch to scan activities.'),
          findsOneWidget,
        );
        // Tap Rematch on first segment
        await tester.tap(find.text('Rematch').first);
        await tester.pumpAndSettle();
        expect(find.text('Matched 2 efforts'), findsOneWidget);

        // 6. Rewind panel (scroll back to top so section bar is mounted)
        await tester.drag(find.byType(ListView).first, const Offset(0, 400));
        await tester.pumpAndSettle();
        final rewindChip = find.byKey(
          const ValueKey<String>('analytics-section-rewind'),
        );
        await tester.ensureVisible(rewindChip);
        await tester.pumpAndSettle();
        await tester.tap(rewindChip);
        await tester.pumpAndSettle();
        expect(find.text('Year in Review · 2026'), findsOneWidget);
        expect(find.text('Peak: May'), findsOneWidget);

        // Change year backward and forward before scrolling down
        await tester.tap(
          find.byKey(const ValueKey<String>('rewind-prev-year')),
        );
        await tester.pumpAndSettle();
        expect(service.lastYearRequested, 2025);
        expect(find.text('Year in Review · 2025'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('rewind-next-year')),
        );
        await tester.pumpAndSettle();
        expect(service.lastYearRequested, 2026);

        await tester.scrollUntilVisible(
          find.text('E42'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('E42'), findsOneWidget);
        expect(find.text('Calendar Streaks · 2026 (Run)'), findsOneWidget);
      },
    );

    testWidgets(
      'shows loading indicator, error banner, retry, and empty states',
      (tester) async {
        final service = _ScreenFakeAnalyticsService();
        service.fitnessGate = Completer<FitnessTrendData>();
        final controller = AnalyticsController(
          service: service,
          initialYear: 2026,
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          TestMaterialApp(child: AnalyticsScreen(controller: controller)),
        );
        await tester.pump();
        // Initial loading indicator visible while request pending
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        // Complete with error
        service.fitnessGate!.completeError(
          const AppException(AppErrorCode.requestTimeout),
        );
        service.fitnessGate = null;
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('analytics-retry-button')),
          findsOneWidget,
        );

        // Retry succeeds in empty mode
        service.emptyMode = true;
        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-retry-button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('No fitness trend data available for this selection.'),
          findsOneWidget,
        );

        // Empty states for all remaining panels
        await controller.selectSection(AnalyticsSection.zones);
        await tester.pumpAndSettle();
        expect(
          find.text('No zone distribution data recorded for this metric.'),
          findsOneWidget,
        );

        await controller.selectSection(AnalyticsSection.progressions);
        await tester.pumpAndSettle();
        expect(
          find.text('No yearly progression data available yet.'),
          findsOneWidget,
        );
        expect(
          find.text('No personal records recorded for this sport filter.'),
          findsOneWidget,
        );

        await controller.selectSection(AnalyticsSection.heatmap);
        await tester.pumpAndSettle();
        expect(
          find.text('No GPS tracks available to plot on the heatmap.'),
          findsOneWidget,
        );

        await controller.selectSection(AnalyticsSection.segments);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'No private segments yet. Create segments from activities.',
          ),
          findsOneWidget,
        );

        await controller.selectSection(AnalyticsSection.rewind);
        await tester.pumpAndSettle();
        expect(
          find.text('No Year-in-Review activities recorded for 2026.'),
          findsOneWidget,
        );
        expect(
          find.text('No Eddington distance history available yet.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'renders cleanly on iOS CupertinoApp and fallback error formatting',
      (tester) async {
        PlatformUtils.debugIsApplePlatformOverride = true;
        addTearDown(PlatformUtils.debugResetOverrides);

        final service = _ScreenFakeAnalyticsService()
          ..nextError = Exception('offline');
        final controller = AnalyticsController(
          service: service,
          initialYear: 2026,
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          CupertinoApp(home: AnalyticsScreen(controller: controller)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Analytics'), findsOneWidget);
        expect(find.textContaining('offline'), findsOneWidget);
      },
    );

    testWidgets(
      'covers panel edge cases (single point, zero-area map, null calendar)',
      (tester) async {
        await tester.pumpWidget(
          TestScaffoldApp(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  PmcChartWidget(
                    data: const FitnessTrendData(
                      startDate: '2026-06-30',
                      endDate: '2026-06-30',
                      sportCategory: 'all',
                      currentCtl: 10,
                      currentAtl: 12,
                      currentTsb: -2,
                      currentFormZone: AnalyticsFormZone.neutral,
                      points: [
                        FitnessTrendPoint(
                          date: '2026-06-30',
                          stressScore: 20,
                          ctl: 10,
                          atl: 12,
                          tsb: -2,
                          formZone: AnalyticsFormZone.neutral,
                        ),
                      ],
                    ),
                    selectedDays: 30,
                    onDaysChanged: (_) {},
                  ),
                  const HeatmapPanelWidget(
                    data: HeatmapData(
                      sportCategory: 'run',
                      trackCount: 1,
                      tracks: [
                        HeatmapTrack(
                          activityId: 'a0',
                          activityDate: '2026-01-01',
                          sportCategory: 'run',
                          polyline: '??',
                          minLat: 45.0,
                          maxLat: 45.0,
                          minLon: 14.0,
                          maxLon: 14.0,
                        ),
                      ],
                    ),
                  ),
                  SegmentsPanelWidget(
                    segments: [
                      PrivateSegmentItem(
                        id: 's1',
                        name: 'Loading Seg',
                        description: '',
                        sportCategory: 'run',
                        distanceM: 500,
                        elevationGainM: 10,
                        polyline: '??RT',
                        createdAt: DateTime.utc(2026, 1, 1),
                        version: 1,
                      ),
                    ],
                    expandedSegmentId: 's1',
                    loadingEffortsSegmentId: 's1',
                    rematchingSegmentId: 's1',
                    effortsForSegment: (_) => null,
                    onToggleExpand: (_) {},
                    onRematch: (_) {},
                  ),
                  RewindPanelWidget(
                    selectedYear: 2026,
                    maxYear: 2026,
                    onYearChanged: (_) {},
                    eddington: null,
                    calendar: null,
                    rewind: null,
                  ),
                  ZonesPanelWidget(
                    data: const ZoneDistributionData(
                      metric: AnalyticsZoneMetric.hr,
                      sportCategory: 'run',
                      days: 30,
                      totalSeconds: 100,
                      zones: [
                        ZoneDistributionBucket(
                          zone: 1,
                          label: 'Only Zone',
                          minValue: null,
                          maxValue: null,
                          seconds: 100,
                          percentage: 100,
                        ),
                      ],
                    ),
                    selectedMetric: AnalyticsZoneMetric.hr,
                    onMetricChanged: (_) {},
                  ),
                  ProgressionsPanelWidget(
                    progressions: null,
                    bestEfforts: null,
                    selectedMetric: AnalyticsProgressionMetric.distance,
                    onMetricChanged: (_) {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Neutral'), findsOneWidget);
        expect(find.text('Matching...'), findsOneWidget);
        expect(
          find.text('No calendar streak data available for 2026.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'supports All fitness window (days=0), interactive PMC scrubbing, info icons on all panels, and Zones & FTP shortcut',
      (tester) async {
        final service = _ScreenFakeAnalyticsService();
        await tester.pumpWidget(
          TestMaterialApp(
            child: AnalyticsScreen(
              createController: () =>
                  AnalyticsController(service: service, initialYear: 2026),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify all 5 PMC window buttons including 30d, 1y, All.
        expect(
          find.byKey(const ValueKey<String>('pmc-window-30')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('pmc-window-90')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('pmc-window-180')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('pmc-window-365')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('pmc-window-0')),
          findsOneWidget,
        );

        // Tap All -> passes days=0 to backend.
        await tester.tap(find.byKey(const ValueKey<String>('pmc-window-0')));
        await tester.pumpAndSettle();
        expect(service.lastFitnessDaysRequested, 0);

        // Tap center of PMC chart to scrub -> shows live scrub readout for middle point (2026-06-29, Fresh).
        final chartArea = find.byKey(
          const ValueKey<String>('pmc-chart-gesture-area'),
        );
        await tester.ensureVisible(chartArea);
        await tester.pumpAndSettle();
        await tester.tap(chartArea);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('pmc-scrub-readout')),
          findsOneWidget,
        );
        expect(find.text('2026-06-29'), findsOneWidget);
        expect(find.text('Fitness 57.1'), findsOneWidget);
        expect(find.text('Fatigue 52.0'), findsOneWidget);
        expect(find.text('Form +5.1 (Fresh)'), findsOneWidget);

        // Tapping same spot again clears scrub readout back to legend.
        await tester.ensureVisible(chartArea);
        await tester.pumpAndSettle();
        await tester.tap(chartArea);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('pmc-scrub-readout')),
          findsNothing,
        );

        // Scroll back to top so KPI info icon, Zones & FTP button, and section bar are mounted.
        await tester.drag(find.byType(ListView).first, const Offset(0, 500));
        await tester.pumpAndSettle();

        // Verify info (i) button on Fitness PMC opens dialog.
        expect(
          find.byTooltip('About Fitness, Fatigue & Form (PMC)'),
          findsOneWidget,
        );

        // Verify quick Zones & FTP shortcut opens AthleteSettingsEditorScreen.
        final zonesBtn = find.byKey(
          const ValueKey<String>('analytics-athlete-zones-button'),
        );
        await tester.ensureVisible(zonesBtn);
        await tester.pumpAndSettle();
        await tester.tap(zonesBtn);
        await tester.pumpAndSettle();
        expect(find.text('Edit Athlete Settings'), findsOneWidget);
        expect(find.text('Custom Training Zones'), findsOneWidget);
        Navigator.of(tester.element(find.text('Edit Athlete Settings'))).pop();
        await tester.pumpAndSettle();

        // Verify info buttons across Progressions, Heatmap, Segments, Rewind.
        await tester.drag(find.byType(ListView).first, const Offset(0, 500));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-section-progressions')),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('About Year Progressions'), findsOneWidget);
        expect(
          find.byTooltip('About Personal Records & Best Efforts'),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-section-heatmap')),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('About Activity Heatmap'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('analytics-section-segments')),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('About Private Segments'), findsOneWidget);

        final rewindTab = find.byKey(
          const ValueKey<String>('analytics-section-rewind'),
        );
        await tester.ensureVisible(rewindTab);
        await tester.tap(rewindTab);
        await tester.pumpAndSettle();
        expect(
          find.byTooltip('About Eddington Number & Rewind'),
          findsAtLeastNWidgets(1),
        );
      },
    );
  });

  group('analytics_formatters', () {
    test(
      'formats durations, distances, paces, sports, efforts, and months',
      () {
        expect(formatAnalyticsDuration(45), '45s');
        expect(formatAnalyticsDuration(125), '2m 05s');
        expect(formatAnalyticsDuration(3665), '1h 1m');

        expect(formatAnalyticsDistance(850), '850 m');
        expect(formatAnalyticsDistance(12400), '12.4 km');
        expect(formatAnalyticsDistance(145000), '145 km');

        expect(formatAnalyticsElevation(123.6), '124 m');
        expect(formatAnalyticsPace(275), '4:35 /km');
        expect(formatAnalyticsDate(DateTime.utc(2026, 3, 5)), '2026-03-05');

        expect(formatSportLabel('all'), 'All');
        expect(formatSportLabel('run'), 'Run');
        expect(formatSportLabel('ride'), 'Ride');
        expect(formatSportLabel('swim'), 'Swim');
        expect(formatSportLabel('walk'), 'Walk');
        expect(formatSportLabel('other'), 'Other');
        expect(formatSportLabel('rowing'), 'rowing');

        for (final key in const [
          '400m',
          '1k',
          '5k',
          '10k',
          'half_marathon',
          'marathon',
          'ride_10k',
          'ride_20k',
          'ride_40k',
          'ride_100k',
          'power_1m',
          'power_5m',
          'power_20m',
          'power_60m',
          'custom_effort',
        ]) {
          expect(formatEffortKey(key), isNotEmpty);
        }

        expect(formatMonthShort(1), 'Jan');
        expect(formatMonthShort(12), 'Dec');
        expect(formatMonthShort(0), '0');
        expect(formatMonthShort(13), '13');
      },
    );
  });
}

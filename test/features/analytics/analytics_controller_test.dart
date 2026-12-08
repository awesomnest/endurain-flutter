import 'dart:async';

import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/analytics/controllers/analytics_controller.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAnalyticsService extends AnalyticsService {
  _FakeAnalyticsService() : super(apiClient: ApiClient());

  int fitnessCalls = 0;
  int zoneCalls = 0;
  int progressionCalls = 0;
  int bestEffortCalls = 0;
  int heatmapCalls = 0;
  int segmentCalls = 0;
  int segmentEffortCalls = 0;
  int rematchCalls = 0;
  int eddingtonCalls = 0;
  int calendarCalls = 0;
  int rewindCalls = 0;
  int recomputeCalls = 0;

  AnalyticsSportFilter? lastEddingtonSport;
  Exception? nextError;
  Exception? nextEffortsError;
  Exception? nextRematchError;
  Exception? nextRecomputeError;

  Completer<FitnessTrendData>? fitnessCompleter;
  Completer<List<SegmentEffortItem>>? effortsCompleter;
  Completer<SegmentRematchResult>? rematchCompleter;
  Completer<RecomputeResult>? recomputeCompleter;

  @override
  Future<FitnessTrendData> getFitnessTrend({
    int days = 180,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    fitnessCalls++;
    if (nextError != null) throw nextError!;
    if (fitnessCompleter != null) return fitnessCompleter!.future;
    return FitnessTrendData(
      startDate: '2026-01-01',
      endDate: '2026-06-30',
      sportCategory: sportCategory.apiValue,
      currentCtl: 50,
      currentAtl: 45,
      currentTsb: 5,
      currentFormZone: AnalyticsFormZone.fresh,
      points: const [
        FitnessTrendPoint(
          date: '2026-06-30',
          stressScore: 60,
          ctl: 50,
          atl: 45,
          tsb: 5,
          formZone: AnalyticsFormZone.fresh,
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
    zoneCalls++;
    if (nextError != null) throw nextError!;
    return ZoneDistributionData(
      metric: metric,
      sportCategory: sportCategory.apiValue,
      days: days,
      totalSeconds: 3600,
      zones: const [
        ZoneDistributionBucket(
          zone: 1,
          label: 'Easy',
          minValue: 100,
          maxValue: 130,
          seconds: 3600,
          percentage: 100,
        ),
      ],
    );
  }

  @override
  Future<YearProgressionsData> getYearProgressions({
    AnalyticsProgressionMetric metric = AnalyticsProgressionMetric.distance,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    progressionCalls++;
    if (nextError != null) throw nextError!;
    return YearProgressionsData(
      metric: metric,
      sportCategory: sportCategory.apiValue,
      years: const [
        YearProgressionSeries(
          year: 2026,
          totalValue: 500000,
          points: [
            YearProgressionPoint(dayOfYear: 100, cumulativeValue: 500000),
          ],
        ),
      ],
    );
  }

  @override
  Future<BestEffortsData> getBestEfforts({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    bestEffortCalls++;
    if (nextError != null) throw nextError!;
    return BestEffortsData(
      sportCategory: sportCategory.apiValue,
      records: const <BestEffortRecord>[],
    );
  }

  String? lastHeatmapStartDate;
  String? lastHeatmapEndDate;
  final List<String> deletedSegmentIds = <String>[];

  @override
  Future<HeatmapData> getHeatmap({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
    String? startDate,
    String? endDate,
  }) async {
    heatmapCalls++;
    lastHeatmapStartDate = startDate;
    lastHeatmapEndDate = endDate;
    if (nextError != null) throw nextError!;
    return HeatmapData(
      sportCategory: sportCategory.apiValue,
      trackCount: 0,
      tracks: const <HeatmapTrack>[],
    );
  }

  @override
  Future<PrivateSegmentItem> createSegment({
    required String activityId,
    required String name,
    String? description,
    required int startIndex,
    required int endIndex,
  }) async {
    if (nextError != null) throw nextError!;
    return PrivateSegmentItem(
      id: 'seg-created',
      name: name,
      description: description,
      sportCategory: 'ride',
      distanceM: 1500,
      elevationGainM: 45,
      polyline: '??RT',
      createdAt: DateTime.utc(2026, 6, 1),
      version: 1,
    );
  }

  @override
  Future<void> deleteSegment(String segmentId) async {
    if (nextError != null) throw nextError!;
    deletedSegmentIds.add(segmentId);
  }

  @override
  Future<List<PrivateSegmentItem>> listSegments({
    int pageNumber = 1,
    int numRecords = 50,
  }) async {
    segmentCalls++;
    if (nextError != null) throw nextError!;
    return [
      PrivateSegmentItem(
        id: 'seg-1',
        name: 'River Loop',
        description: null,
        sportCategory: 'run',
        distanceM: 1200,
        elevationGainM: 35,
        polyline: '??RT',
        createdAt: DateTime.utc(2026, 2, 1),
        version: 1,
      ),
    ];
  }

  @override
  Future<List<SegmentEffortItem>> listSegmentEfforts(
    String segmentId, {
    int pageNumber = 1,
    int numRecords = 25,
  }) async {
    segmentEffortCalls++;
    if (nextEffortsError != null) throw nextEffortsError!;
    if (effortsCompleter != null) return effortsCompleter!.future;
    return [
      SegmentEffortItem(
        id: 'eff-1',
        segmentId: segmentId,
        activityId: 'act-1',
        elapsedSeconds: 250,
        movingSeconds: 248,
        averageHr: 162,
        averagePower: null,
        averageSpeed: 4.8,
        achievedAt: DateTime.utc(2026, 3, 1),
      ),
    ];
  }

  @override
  Future<SegmentRematchResult> rematchSegment(String segmentId) async {
    rematchCalls++;
    if (nextRematchError != null) throw nextRematchError!;
    if (rematchCompleter != null) return rematchCompleter!.future;
    return SegmentRematchResult(segmentId: segmentId, effortsMatched: 3);
  }

  @override
  Future<EddingtonData> getEddington({
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.ride,
  }) async {
    eddingtonCalls++;
    lastEddingtonSport = sportCategory;
    if (nextError != null) throw nextError!;
    return EddingtonData(
      sportCategory: sportCategory.apiValue,
      eddingtonNumber: 20,
      daysNeededForNext: 2,
      totalActiveDays: 40,
      histogram: const <EddingtonHistogramBin>[],
    );
  }

  @override
  Future<CalendarData> getCalendar({
    required int year,
    AnalyticsSportFilter sportCategory = AnalyticsSportFilter.all,
  }) async {
    calendarCalls++;
    if (nextError != null) throw nextError!;
    return CalendarData(
      year: year,
      sportCategory: sportCategory.apiValue,
      activeDays: 40,
      longestStreakDays: 10,
      currentStreakDays: 3,
      days: const <CalendarDaySummary>[],
    );
  }

  @override
  Future<RewindData> getRewind({required int year}) async {
    rewindCalls++;
    if (nextError != null) throw nextError!;
    return RewindData(
      year: year,
      totalActivities: 45,
      totalDistanceM: 450000,
      totalMovingTimeS: 90000,
      totalElevationGainM: 4000,
      totalStressScore: 2200,
      activeDays: 40,
      longestStreakDays: 10,
      mostActiveMonth: 4,
      bySport: const <RewindSportBreakdown>[],
      longestDistanceActivity: null,
      biggestClimbActivity: null,
      hardestEffortActivity: null,
      peakCtl: 48,
      eddingtonRunKm: 12,
      eddingtonRideKm: 20,
      personalRecordsCount: 3,
    );
  }

  @override
  Future<RecomputeResult> recompute() async {
    recomputeCalls++;
    if (nextRecomputeError != null) throw nextRecomputeError!;
    if (recomputeCompleter != null) return recomputeCompleter!.future;
    return const RecomputeResult(activitiesProcessed: 50, segmentsMatched: 6);
  }

  @override
  Future<List<AthleteSettingsRecord>> fetchAthleteSettings({
    int pageNumber = 1,
    int numRecords = 50,
  }) async => const <AthleteSettingsRecord>[];
}

void main() {
  late _FakeAnalyticsService service;
  late AnalyticsController controller;

  setUp(() {
    service = _FakeAnalyticsService();
    controller = AnalyticsController(service: service, initialYear: 2026);
  });

  tearDown(() {
    if (!controller.isDisposed) {
      controller.dispose();
    }
  });

  test('loads all 6 sections and caches already-loaded sections', () async {
    await controller.refresh();
    expect(controller.fitnessTrend, isNotNull);
    expect(service.fitnessCalls, 1);

    // Selecting the same loaded section without error is a no-op.
    await controller.selectSection(AnalyticsSection.fitness);
    expect(service.fitnessCalls, 1);

    await controller.selectSection(AnalyticsSection.zones);
    expect(controller.zoneDistribution, isNotNull);
    expect(service.zoneCalls, 1);
    await controller.selectSection(AnalyticsSection.zones);
    expect(service.zoneCalls, 1);

    await controller.selectSection(AnalyticsSection.progressions);
    expect(controller.yearProgressions, isNotNull);
    expect(controller.bestEfforts, isNotNull);
    await controller.selectSection(AnalyticsSection.progressions);
    expect(service.progressionCalls, 1);

    await controller.selectSection(AnalyticsSection.heatmap);
    expect(controller.heatmap, isNotNull);
    await controller.selectSection(AnalyticsSection.heatmap);
    expect(service.heatmapCalls, 1);

    await controller.selectSection(AnalyticsSection.segments);
    expect(controller.segments, hasLength(1));
    await controller.selectSection(AnalyticsSection.segments);
    expect(service.segmentCalls, 1);

    await controller.selectSection(AnalyticsSection.rewind);
    expect(controller.eddington, isNotNull);
    expect(controller.calendar, isNotNull);
    expect(controller.rewind, isNotNull);
    // 'all' defaults Eddington query to 'ride'.
    expect(service.lastEddingtonSport, AnalyticsSportFilter.ride);
    await controller.selectSection(AnalyticsSection.rewind);
    expect(service.rewindCalls, 1);
  });

  test('filter and metric setters reload only when value changes', () async {
    await controller.setSportFilter(AnalyticsSportFilter.all);
    expect(service.fitnessCalls, 0);

    await controller.setSportFilter(AnalyticsSportFilter.run);
    expect(controller.sportFilter, AnalyticsSportFilter.run);
    expect(service.fitnessCalls, 1);

    await controller.setTimeframeDays(180);
    expect(service.fitnessCalls, 1);
    await controller.setTimeframeDays(90);
    expect(controller.timeframeDays, 90);
    expect(service.fitnessCalls, 2);

    await controller.setZoneMetric(AnalyticsZoneMetric.hr);
    expect(service.zoneCalls, 0);
    await controller.setZoneMetric(AnalyticsZoneMetric.power);
    expect(controller.zoneMetric, AnalyticsZoneMetric.power);
    expect(service.zoneCalls, 1);

    await controller.setProgressionMetric(AnalyticsProgressionMetric.distance);
    expect(service.progressionCalls, 0);
    await controller.setProgressionMetric(AnalyticsProgressionMetric.stress);
    expect(controller.progressionMetric, AnalyticsProgressionMetric.stress);
    expect(service.progressionCalls, 1);

    await controller.setSelectedYear(2026);
    expect(service.rewindCalls, 0);
    await controller.setSelectedYear(2025);
    expect(controller.selectedYear, 2025);
    expect(service.rewindCalls, 1);
    // With sportFilter == run, Eddington uses run instead of ride.
    expect(service.lastEddingtonSport, AnalyticsSportFilter.run);
  });

  test(
    'toggleSegmentExpanded loads efforts once, collapses, and handles errors',
    () async {
      await controller.selectSection(AnalyticsSection.segments);

      await controller.toggleSegmentExpanded('seg-1');
      expect(controller.expandedSegmentId, 'seg-1');
      expect(controller.effortsForSegment('seg-1'), hasLength(1));
      expect(service.segmentEffortCalls, 1);

      // Collapse
      await controller.toggleSegmentExpanded('seg-1');
      expect(controller.expandedSegmentId, isNull);

      // Re-expand uses cached efforts
      await controller.toggleSegmentExpanded('seg-1');
      expect(controller.expandedSegmentId, 'seg-1');
      expect(service.segmentEffortCalls, 1);

      // Error on another segment
      service.nextEffortsError = Exception('efforts failed');
      await controller.toggleSegmentExpanded('seg-2');
      expect(controller.error.toString(), contains('efforts failed'));
      expect(controller.loadingEffortsSegmentId, isNull);
    },
  );

  test(
    'rematchSegment prevents re-entry, refreshes efforts, and handles errors',
    () async {
      final completer = Completer<SegmentRematchResult>();
      service.rematchCompleter = completer;

      final first = controller.rematchSegment('seg-1');
      expect(controller.rematchingSegmentId, 'seg-1');
      // Second concurrent call ignored
      await controller.rematchSegment('seg-2');
      expect(service.rematchCalls, 1);

      completer.complete(
        const SegmentRematchResult(segmentId: 'seg-1', effortsMatched: 4),
      );
      await first;
      expect(controller.rematchingSegmentId, isNull);
      expect(controller.statusMessage, 'Matched 4 efforts');
      expect(controller.expandedSegmentId, 'seg-1');
      expect(controller.effortsForSegment('seg-1'), hasLength(1));

      service.rematchCompleter = null;
      service.nextRematchError = Exception('rematch boom');
      await controller.rematchSegment('seg-1');
      expect(controller.error.toString(), contains('rematch boom'));
      expect(controller.rematchingSegmentId, isNull);
    },
  );

  test(
    'recompute guards re-entry, clears segment cache, and handles errors',
    () async {
      await controller.toggleSegmentExpanded('seg-1');
      expect(controller.effortsForSegment('seg-1'), isNotNull);

      final completer = Completer<RecomputeResult>();
      service.recomputeCompleter = completer;

      final first = controller.recompute();
      expect(controller.isRecomputing, isTrue);
      await controller.recompute();
      expect(service.recomputeCalls, 1);

      completer.complete(
        const RecomputeResult(activitiesProcessed: 12, segmentsMatched: 5),
      );
      await first;
      expect(controller.isRecomputing, isFalse);
      expect(controller.effortsForSegment('seg-1'), isNull);
      expect(
        controller.statusMessage,
        'Processed 12 activities · 5 segment matches',
      );

      service.recomputeCompleter = null;
      service.nextRecomputeError = Exception('recompute failed');
      await controller.recompute();
      expect(controller.error.toString(), contains('recompute failed'));
      expect(controller.isRecomputing, isFalse);
    },
  );

  test(
    'discards stale responses when section changes rapidly and handles errors',
    () async {
      final completer = Completer<FitnessTrendData>();
      service.fitnessCompleter = completer;

      final staleLoad = controller.refresh();
      await controller.selectSection(AnalyticsSection.zones);
      expect(controller.zoneDistribution, isNotNull);

      completer.complete(
        const FitnessTrendData(
          startDate: '2026-01-01',
          endDate: '2026-01-02',
          sportCategory: 'all',
          currentCtl: 99,
          currentAtl: 99,
          currentTsb: 0,
          currentFormZone: AnalyticsFormZone.neutral,
          points: <FitnessTrendPoint>[],
        ),
      );
      await staleLoad;
      // Stale fitness result must NOT overwrite state
      expect(controller.fitnessTrend, isNull);

      // Section load error is captured
      service.nextError = Exception('network down');
      await controller.refresh();
      expect(controller.error.toString(), contains('network down'));
      expect(controller.isLoading, isFalse);
    },
  );

  test('disposing while async calls are in flight does not throw', () async {
    final fitCompleter = Completer<FitnessTrendData>();
    service.fitnessCompleter = fitCompleter;
    final fitFuture = controller.refresh();

    final effCompleter = Completer<List<SegmentEffortItem>>();
    service.effortsCompleter = effCompleter;
    final effFuture = controller.toggleSegmentExpanded('seg-1');

    final rematchCompleter = Completer<SegmentRematchResult>();
    service.rematchCompleter = rematchCompleter;
    final rematchFuture = controller.rematchSegment('seg-1');

    final recCompleter = Completer<RecomputeResult>();
    service.recomputeCompleter = recCompleter;
    final recFuture = controller.recompute();

    controller.dispose();

    fitCompleter.completeError(Exception('late'));
    effCompleter.completeError(Exception('late'));
    rematchCompleter.completeError(Exception('late'));
    recCompleter.completeError(Exception('late'));

    await Future.wait([fitFuture, effFuture, rematchFuture, recFuture]);
    expect(controller.isDisposed, isTrue);
  });

  test('loads, creates, updates, and deletes dated athlete settings', () async {
    final settingsService = _AthleteSettingsFakeAnalyticsService();
    final settingsController = AnalyticsController(service: settingsService);
    addTearDown(settingsController.dispose);

    await settingsController.refresh();
    expect(settingsController.athleteSettings.map((r) => r.id), ['as-1']);

    final createdOk = await settingsController.createAthleteSettings(
      effectiveFrom: '2026-07-01',
      maxHr: 194,
      restingHr: 48,
      lthr: 176,
      ftpWatts: 280,
      runningThresholdPaceSecKm: 245,
      weightKg: 70.0,
    );
    expect(createdOk, isTrue);
    expect(settingsController.athleteSettings.map((r) => r.id), [
      'as-2',
      'as-1',
    ]);
    expect(settingsController.statusMessage, 'Athlete settings saved.');

    final updatedOk = await settingsController.updateAthleteSettings(
      'as-2',
      effectiveFrom: '2026-07-01',
      maxHr: 195,
      restingHr: 47,
      lthr: 177,
      ftpWatts: 285,
      runningThresholdPaceSecKm: 242,
      weightKg: 69.5,
      version: 1,
    );
    expect(updatedOk, isTrue);
    expect(settingsController.athleteSettings.first.maxHr, 195);
    expect(settingsController.athleteSettings.first.version, 2);

    final deletedOk = await settingsController.deleteAthleteSettings('as-1');
    expect(deletedOk, isTrue);
    expect(settingsController.athleteSettings.map((r) => r.id), ['as-2']);

    settingsService.nextMutationError = Exception('conflict');
    final failed = await settingsController.deleteAthleteSettings('as-2');
    expect(failed, isFalse);
    expect(settingsController.error.toString(), contains('conflict'));
  });

  test('applies heatmap date presets/custom range and creates/deletes segments', () async {
    await controller.setHeatmapDatePreset(
      HeatmapDatePreset.last90Days,
      now: DateTime.utc(2026, 8, 14),
    );
    expect(controller.heatmapDatePreset, HeatmapDatePreset.last90Days);
    expect(controller.heatmapStartDate, '2026-05-16');
    expect(controller.heatmapEndDate, '2026-08-14');
    expect(service.lastHeatmapStartDate, '2026-05-16');
    expect(service.lastHeatmapEndDate, '2026-08-14');

    await controller.setHeatmapCustomDateRange('2026-02-01', '2026-03-01');
    expect(controller.heatmapDatePreset, HeatmapDatePreset.custom);
    expect(service.lastHeatmapStartDate, '2026-02-01');
    expect(service.lastHeatmapEndDate, '2026-03-01');

    await controller.selectSection(AnalyticsSection.segments);
    final created = await controller.createSegment(
      activityId: 'act-1',
      name: 'New Climb',
      startIndex: 0,
      endIndex: 10,
    );
    expect(created?.id, 'seg-created');
    expect(controller.segments.first.id, 'seg-created');

    final deleted = await controller.deleteSegment('seg-created');
    expect(deleted, isTrue);
    expect(service.deletedSegmentIds, ['seg-created']);
    expect(controller.segments.any((s) => s.id == 'seg-created'), isFalse);
  });
}

class _AthleteSettingsFakeAnalyticsService extends _FakeAnalyticsService {
  Exception? nextMutationError;
  int _nextId = 2;

  @override
  Future<List<AthleteSettingsRecord>> fetchAthleteSettings({
    int pageNumber = 1,
    int numRecords = 50,
  }) async {
    return const [
      AthleteSettingsRecord(
        id: 'as-1',
        effectiveFrom: '2026-01-01',
        maxHr: 190,
        restingHr: 52,
        lthr: 170,
        ftpWatts: 260,
        runningThresholdPaceSecKm: 260,
        weightKg: 72.0,
        version: 1,
      ),
    ];
  }

  @override
  Future<AthleteSettingsRecord> createAthleteSettings({
    required String effectiveFrom,
    required int maxHr,
    required int restingHr,
    int? lthr,
    int? ftpWatts,
    int? runningThresholdPaceSecKm,
    double? weightKg,
    List<ZoneBoundModel>? hrZones,
    List<ZoneBoundModel>? powerZones,
    List<ZoneBoundModel>? paceZones,
  }) async {
    if (nextMutationError != null) throw nextMutationError!;
    return AthleteSettingsRecord(
      id: 'as-${_nextId++}',
      effectiveFrom: effectiveFrom,
      maxHr: maxHr,
      restingHr: restingHr,
      lthr: lthr,
      ftpWatts: ftpWatts,
      runningThresholdPaceSecKm: runningThresholdPaceSecKm,
      weightKg: weightKg,
      hrZones: hrZones,
      powerZones: powerZones,
      paceZones: paceZones,
      version: 1,
    );
  }

  @override
  Future<AthleteSettingsRecord> updateAthleteSettings(
    String settingsId, {
    required String effectiveFrom,
    required int maxHr,
    required int restingHr,
    int? lthr,
    int? ftpWatts,
    int? runningThresholdPaceSecKm,
    double? weightKg,
    List<ZoneBoundModel>? hrZones,
    List<ZoneBoundModel>? powerZones,
    List<ZoneBoundModel>? paceZones,
    required int version,
  }) async {
    if (nextMutationError != null) throw nextMutationError!;
    return AthleteSettingsRecord(
      id: settingsId,
      effectiveFrom: effectiveFrom,
      maxHr: maxHr,
      restingHr: restingHr,
      lthr: lthr,
      ftpWatts: ftpWatts,
      runningThresholdPaceSecKm: runningThresholdPaceSecKm,
      weightKg: weightKg,
      hrZones: hrZones,
      powerZones: powerZones,
      paceZones: paceZones,
      version: version + 1,
    );
  }

  @override
  Future<void> deleteAthleteSettings(String settingsId) async {
    if (nextMutationError != null) throw nextMutationError!;
  }
}

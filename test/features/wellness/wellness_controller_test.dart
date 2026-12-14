import 'package:endurain/features/watch/models/watch_health_handoff.dart';
import 'package:endurain/features/wellness/controllers/wellness_controller.dart';
import 'package:endurain/features/wellness/models/wellness_models.dart';
import 'package:endurain/features/wellness/services/wellness_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeWellnessService implements WellnessService {
  WellnessTargets? targets = const WellnessTargets(
    version: 3,
    steps: 10000,
    sleepSeconds: 28800,
    weightKg: 71.0,
    waterMl: 2500,
  );
  double lastWaterMl = 1750;
  double lastWeightKg = 72.5;
  int syncCalls = 0;

  @override
  Future<void> syncHealthBatch(Map<String, dynamic> batch) async {
    syncCalls++;
  }

  @override
  Future<List<WellnessStepsRecord>> listSteps({int numRecords = 14}) async =>
      const [
        WellnessStepsRecord(
          date: '2026-12-14',
          steps: 8450,
          source: 'wear_os',
        ),
      ];

  @override
  Future<List<WellnessSleepRecord>> listSleep({int numRecords = 14}) async =>
      const [
        WellnessSleepRecord(
          id: 'sl1',
          date: '2026-12-14',
          source: 'wear_os',
          totalSleepSeconds: 27000,
          sleepScoreOverall: 88,
          restingHeartRate: 48,
        ),
      ];

  @override
  Future<WellnessSleepRecord> getSleepDetail(String sleepId) async =>
      const WellnessSleepRecord(
        id: 'sl1',
        date: '2026-12-14',
        source: 'wear_os',
        totalSleepSeconds: 27000,
        deepSleepSeconds: 6000,
        lightSleepSeconds: 15000,
        remSleepSeconds: 6000,
        sleepScoreOverall: 88,
        restingHeartRate: 48,
      );

  @override
  Future<List<WellnessWeightRecord>> listWeight({int numRecords = 14}) async =>
      [
        WellnessWeightRecord(
          id: 'w1',
          date: '2026-12-14',
          weightKg: lastWeightKg,
          bmi: 22.4,
          source: 'manual',
          version: 2,
        ),
      ];

  @override
  Future<List<WellnessWaterRecord>> listWater({int numRecords = 14}) async => [
    WellnessWaterRecord(
      id: 'wa1',
      date: '2026-12-14',
      amountMl: lastWaterMl,
      source: 'manual',
      version: 1,
    ),
  ];

  @override
  Future<WellnessTargets?> getTargets() async => targets;

  @override
  Future<WellnessTargets> updateTargets({
    required int version,
    int? steps,
    int? sleepSeconds,
    double? weightKg,
    double? waterMl,
  }) async {
    targets = WellnessTargets(
      version: version + 1,
      steps: steps,
      sleepSeconds: sleepSeconds,
      weightKg: weightKg,
      waterMl: waterMl,
    );
    return targets!;
  }

  @override
  Future<List<WellnessChartPoint>> fetchChart(
    WellnessMetric metric,
    WellnessInterval interval,
  ) async {
    return switch (metric) {
      WellnessMetric.sleep => const [
        WellnessChartPoint(date: '2026-12-14', value: 27000),
      ],
      _ => const [WellnessChartPoint(date: '2026-12-14', value: 8450)],
    };
  }

  @override
  Future<WellnessWeightRecord> upsertWeight({
    required String date,
    required double weightKg,
    double? bodyFatPercent,
    WellnessWeightRecord? existing,
  }) async {
    lastWeightKg = weightKg;
    return WellnessWeightRecord(
      id: existing?.id ?? 'w2',
      date: date,
      weightKg: weightKg,
      source: 'manual',
      version: (existing?.version ?? 0) + 1,
    );
  }

  @override
  Future<WellnessWaterRecord> upsertWater({
    required String date,
    required double amountMl,
    WellnessWaterRecord? existing,
  }) async {
    lastWaterMl = amountMl;
    return WellnessWaterRecord(
      id: existing?.id ?? 'wa2',
      date: date,
      amountMl: amountMl,
      source: 'manual',
      version: (existing?.version ?? 0) + 1,
    );
  }
}

void main() {
  group('WatchHealthHandoff', () {
    test('parses valid channel map with nested steps and sleep arrays', () {
      final handoff = WatchHealthHandoff.fromChannelMap(<Object?, Object?>{
        'dayKey': '2026-12-14',
        'batch': <Object?, Object?>{
          'steps': <Object?>[
            <Object?, Object?>{'date': '2026-12-14', 'steps': 9120},
          ],
          'sleep': <Object?>[],
        },
      });
      expect(handoff.dayKey, '2026-12-14');
      final steps = handoff.batch['steps']! as List<Object?>;
      expect((steps.first! as Map<String, dynamic>)['steps'], 9120);
    });

    test('throws FormatException when dayKey or batch is missing', () {
      expect(
        () => WatchHealthHandoff.fromChannelMap(<Object?, Object?>{'dayKey': ''}),
        throwsFormatException,
      );
    });
  });

  group('WellnessController', () {
    test('loads wellness summary, switches metrics, logs water, and updates targets', () async {
      final service = _FakeWellnessService();
      final controller = WellnessController(service: service);
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.latestSteps?.steps, 8450);
      expect(controller.latestSleep?.restingHeartRate, 48);
      expect(controller.targets?.steps, 10000);

      await controller.selectMetric(WellnessMetric.sleep);
      expect(controller.selectedMetric, WellnessMetric.sleep);
      expect(controller.chartPoints.single.value, 27000);

      final loggedWater = await controller.logWater(
        amountMl: 250,
        addToToday: true,
        date: '2026-12-14',
      );
      expect(loggedWater, isTrue);
      expect(controller.latestWater?.amountMl, 2000);

      final saved = await controller.saveTargets(
        steps: 12000,
        sleepSeconds: 28800,
        weightKg: 71.0,
        waterMl: 2500,
      );
      expect(saved, isTrue);
      expect(controller.targets?.version, 4);
      expect(controller.targets?.steps, 12000);
    });
  });
}

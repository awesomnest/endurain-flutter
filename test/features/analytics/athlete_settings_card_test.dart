import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/analytics/controllers/analytics_controller.dart';
import 'package:endurain/features/analytics/models/athlete_settings_record.dart';
import 'package:endurain/features/analytics/screens/athlete_zones_screen.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:endurain/features/analytics/widgets/athlete_settings_card.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/widget_test_app.dart';

class _FakeZonesScreenService extends AnalyticsService {
  _FakeZonesScreenService() : super(apiClient: ApiClient());

  @override
  Future<List<AthleteSettingsRecord>> fetchAthleteSettings({
    int pageNumber = 1,
    int numRecords = 50,
  }) async {
    return [
      AthleteSettingsRecord(
        id: 'as-z-1',
        effectiveFrom: '2026-06-01',
        maxHr: 190,
        restingHr: 50,
        lthr: 172,
        ftpWatts: 280,
        runningThresholdPaceSecKm: 255,
        weightKg: 70.0,
        version: 1,
        powerZones: defaultPowerZones(280),
      ),
    ];
  }
}

void main() {
  const sampleRecord = AthleteSettingsRecord(
    id: 'as-1',
    effectiveFrom: '2026-04-01',
    maxHr: 192,
    restingHr: 50,
    lthr: 174,
    ftpWatts: 270,
    runningThresholdPaceSecKm: 255,
    weightKg: 71.0,
    version: 2,
  );

  group('Zone default auto-calculation helpers', () {
    test('defaultHrZones computes 5 LTHR-anchored or Karvonen zones', () {
      final lthrZones = defaultHrZones(190, 50, lthr: 170);
      expect(lthrZones, hasLength(5));
      expect(lthrZones.first.min, isNull);
      expect(lthrZones[3].max, 170.0);
      expect(lthrZones.last.max, 190.0);

      final karvonen = defaultHrZones(190, 50);
      expect(karvonen, hasLength(5));
      // 50 + 140 * 0.60 = 134, 50 + 140 * 0.90 = 176
      expect(karvonen.first.max, 134.0);
      expect(karvonen[3].max, 176.0);
    });

    test('defaultPowerZones computes 7 Coggan zones from FTP', () {
      final zones = defaultPowerZones(300);
      expect(zones, hasLength(7));
      expect(zones[0].max, 165.0); // 55%
      expect(zones[1].max, 225.0); // 75%
      expect(zones[2].max, 270.0); // 90%
      expect(zones[3].max, 315.0); // 105%
      expect(zones[4].max, 360.0); // 120%
      expect(zones[5].max, 450.0); // 150%
      expect(zones[6].min, 450.0);
      expect(zones[6].max, isNull);
    });

    test('defaultPaceZones & mm:ss parser/formatter round-trip cleanly', () {
      expect(formatPaceInputMmSs(255), '4:15');
      expect(parsePaceInputSecPerKm('4:15'), 255);
      expect(parsePaceInputSecPerKm('255'), 255);

      final zones = defaultPaceZones(250);
      expect(zones, hasLength(5));
      expect(zones.first.max, isNull);
      expect(zones.last.min, isNull);
    });
  });

  testWidgets(
    'renders empty state, validates, auto-fills custom HR/Power/Pace zones, and submits new profile',
    (tester) async {
      Map<String, Object?>? created;

      await tester.pumpWidget(
        TestMaterialApp(
          child: SingleChildScrollView(
            child: AthleteSettingsCard(
              records: const <AthleteSettingsRecord>[],
              isBusy: false,
              onCreate:
                  ({
                    required effectiveFrom,
                    required maxHr,
                    required restingHr,
                    lthr,
                    ftpWatts,
                    runningThresholdPaceSecKm,
                    weightKg,
                    hrZones,
                    powerZones,
                    paceZones,
                  }) async {
                    created = {
                      'effectiveFrom': effectiveFrom,
                      'maxHr': maxHr,
                      'restingHr': restingHr,
                      'lthr': lthr,
                      'ftpWatts': ftpWatts,
                      'pace': runningThresholdPaceSecKm,
                      'weightKg': weightKg,
                      'hrZonesCount': hrZones?.length,
                      'powerZonesCount': powerZones?.length,
                      'paceZonesCount': paceZones?.length,
                    };
                    return true;
                  },
              onUpdate: (
                _, {
                required effectiveFrom,
                required maxHr,
                required restingHr,
                lthr,
                ftpWatts,
                runningThresholdPaceSecKm,
                weightKg,
                hrZones,
                powerZones,
                paceZones,
                required version,
              }) async => true,
              onDelete: (_) async => true,
            ),
          ),
        ),
      );

      expect(find.text('Athlete Settings'), findsOneWidget);
      expect(
        find.textContaining('No dated threshold profiles yet'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('athlete-settings-add-button')),
      );
      await tester.pumpAndSettle();

      // Invalid empty Max HR triggers inline validation error.
      await tester.tap(
        find.byKey(const ValueKey<String>('athlete-settings-save-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Max HR must be between 100 and 250 bpm.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey<String>('athlete-settings-date-field')),
        '2026-05-01',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('athlete-settings-maxhr-field')),
        '190',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('athlete-settings-restinghr-field')),
        '52',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('athlete-settings-lthr-field')),
        '172',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('athlete-settings-ftp-field')),
        '265',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('athlete-settings-pace-field')),
        '4:15',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('athlete-settings-weight-field')),
        '70.5',
      );

      // Auto-fill HR zones (5 zones).
      final autoFillHr = find.byKey(
        const ValueKey<String>('zones-autofill-hr-button'),
      );
      await tester.ensureVisible(autoFillHr);
      await tester.pumpAndSettle();
      await tester.tap(autoFillHr);
      await tester.pumpAndSettle();
      expect(find.text('Z1 Recovery'), findsOneWidget);

      // Switch to Power tab and auto-fill 7 Coggan zones from FTP.
      final powerTab = find.byKey(const ValueKey<String>('zones-tab-power'));
      await tester.ensureVisible(powerTab);
      await tester.pumpAndSettle();
      await tester.tap(powerTab);
      await tester.pumpAndSettle();
      final autoFillPower = find.byKey(
        const ValueKey<String>('zones-autofill-power-button'),
      );
      await tester.ensureVisible(autoFillPower);
      await tester.pumpAndSettle();
      await tester.tap(autoFillPower);
      await tester.pumpAndSettle();
      expect(find.text('Z7 Neuromuscular'), findsOneWidget);

      // Switch to Pace tab and auto-fill 5 Pace zones from Threshold Pace.
      final paceTab = find.byKey(const ValueKey<String>('zones-tab-pace'));
      await tester.ensureVisible(paceTab);
      await tester.pumpAndSettle();
      await tester.tap(paceTab);
      await tester.pumpAndSettle();
      final autoFillPace = find.byKey(
        const ValueKey<String>('zones-autofill-pace-button'),
      );
      await tester.ensureVisible(autoFillPace);
      await tester.pumpAndSettle();
      await tester.tap(autoFillPace);
      await tester.pumpAndSettle();
      expect(find.text('Z5 VO2 Max'), findsOneWidget);

      // Save full thresholds + custom HR/Power/Pace zones.
      await tester.tap(
        find.byKey(const ValueKey<String>('athlete-settings-save-button')),
      );
      await tester.pumpAndSettle();

      expect(created, {
        'effectiveFrom': '2026-05-01',
        'maxHr': 190,
        'restingHr': 52,
        'lthr': 172,
        'ftpWatts': 265,
        'pace': 255,
        'weightKg': 70.5,
        'hrZonesCount': 5,
        'powerZonesCount': 7,
        'paceZonesCount': 5,
      });
    },
  );

  testWidgets('edits existing profile with version and confirms deletion', (
    tester,
  ) async {
    int? updatedVersion;
    int? updatedMaxHr;
    String? deletedId;

    await tester.pumpWidget(
      TestMaterialApp(
        child: SingleChildScrollView(
          child: AthleteSettingsCard(
            records: [
              AthleteSettingsRecord(
                id: sampleRecord.id,
                effectiveFrom: sampleRecord.effectiveFrom,
                maxHr: sampleRecord.maxHr,
                restingHr: sampleRecord.restingHr,
                lthr: sampleRecord.lthr,
                ftpWatts: sampleRecord.ftpWatts,
                runningThresholdPaceSecKm:
                    sampleRecord.runningThresholdPaceSecKm,
                weightKg: sampleRecord.weightKg,
                version: sampleRecord.version,
                hrZones: defaultHrZones(192, 50),
                powerZones: defaultPowerZones(270),
              ),
            ],
            isBusy: false,
            onCreate: ({
              required effectiveFrom,
              required maxHr,
              required restingHr,
              lthr,
              ftpWatts,
              runningThresholdPaceSecKm,
              weightKg,
              hrZones,
              powerZones,
              paceZones,
            }) async => true,
            onUpdate:
                (
                  id, {
                  required effectiveFrom,
                  required maxHr,
                  required restingHr,
                  lthr,
                  ftpWatts,
                  runningThresholdPaceSecKm,
                  weightKg,
                  hrZones,
                  powerZones,
                  paceZones,
                  required version,
                }) async {
                  updatedVersion = version;
                  updatedMaxHr = maxHr;
                  return true;
                },
            onDelete: (id) async {
              deletedId = id;
              return true;
            },
          ),
        ),
      ),
    );

    expect(find.text('2026-04-01'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.textContaining('Max HR 192 bpm'), findsOneWidget);
    expect(find.textContaining('FTP 270 W'), findsOneWidget);
    expect(find.text('Custom HR Zones'), findsOneWidget);
    expect(find.text('Custom Power Zones'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('athlete-settings-edit-as-1')),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('athlete-settings-maxhr-field')),
      '195',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('athlete-settings-save-button')),
    );
    await tester.pumpAndSettle();

    expect(updatedVersion, 2);
    expect(updatedMaxHr, 195);

    await tester.tap(
      find.byKey(const ValueKey<String>('athlete-settings-delete-as-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const ValueKey<String>('athlete-settings-confirm-delete-button'),
      ),
    );
    await tester.pumpAndSettle();

    expect(deletedId, 'as-1');
  });

  testWidgets('AthleteZonesScreen loads settings standalone for Settings nav', (
    tester,
  ) async {
    final service = _FakeZonesScreenService();
    await tester.pumpWidget(
      TestMaterialApp(
        child: AthleteZonesScreen(
          createController: () => AnalyticsController(service: service),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Athlete Zones & FTP'), findsOneWidget);
    expect(find.textContaining('FTP 280 W'), findsOneWidget);
    expect(find.text('Custom Power Zones'), findsOneWidget);
    expect(find.text('Recompute'), findsOneWidget);
  });
}

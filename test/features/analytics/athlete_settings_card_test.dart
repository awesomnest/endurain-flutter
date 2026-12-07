import 'package:endurain/features/analytics/models/athlete_settings_record.dart';
import 'package:endurain/features/analytics/widgets/athlete_settings_card.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/widget_test_app.dart';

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

  testWidgets('renders empty state and validates + submits new profile', (
    tester,
  ) async {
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
                }) async {
                  created = {
                    'effectiveFrom': effectiveFrom,
                    'maxHr': maxHr,
                    'restingHr': restingHr,
                    'lthr': lthr,
                    'ftpWatts': ftpWatts,
                    'pace': runningThresholdPaceSecKm,
                    'weightKg': weightKg,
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

    // Invalid empty Max HR triggers inline validation error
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
    });
  });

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
            records: const [sampleRecord],
            isBusy: false,
            onCreate: ({
              required effectiveFrom,
              required maxHr,
              required restingHr,
              lthr,
              ftpWatts,
              runningThresholdPaceSecKm,
              weightKg,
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
}

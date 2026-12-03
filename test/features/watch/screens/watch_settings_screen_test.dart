import 'dart:async';

import 'package:endurain/core/auth/secure_storage_service.dart';
import 'package:endurain/features/activity/models/activity_type.dart';
import 'package:endurain/features/activity/models/local_activity_record.dart';
import 'package:endurain/features/activity/repositories/local_activity_repository.dart';
import 'package:endurain/features/watch/controllers/watch_settings_controller.dart';
import 'package:endurain/features/watch/models/watch_fit_handoff.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_session_handoff.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/repositories/watch_settings_repository.dart';
import 'package:endurain/features/watch/screens/watch_settings_screen.dart';
import 'package:endurain/features/watch/services/watch_route_service.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_preferences_store.dart';
import '../../../helpers/widget_test_app.dart';

class _FakeTransport implements WatchTransportAdapter {
  WatchLinkStatus status = WatchLinkStatus.connected;
  final controller = StreamController<WatchTransportEvent>.broadcast();
  final List<WatchSettings> published = <WatchSettings>[];
  final Map<String, ({String name, String pointsJson})> pushedRoutes =
      <String, ({String name, String pointsJson})>{};
  final List<String> deletedRoutes = <String>[];

  @override
  Stream<WatchTransportEvent> get events => controller.stream;

  @override
  Future<WatchLinkStatus> linkStatus() async => status;

  @override
  Future<List<WatchSessionHandoff>> drainPendingHandoffs() async => const [];

  @override
  Future<void> acknowledgeHandoff(String sessionId) async {}

  @override
  Future<List<WatchFitHandoff>> drainPendingFitHandoffs() async => const [];

  @override
  Future<void> acknowledgeFitHandoff(String sessionId) async {}

  @override
  Future<void> publishSettings(WatchSettings settings) async {
    published.add(settings);
  }

  @override
  Future<void> pushRoute({
    required String id,
    required String name,
    required String pointsJson,
  }) async {
    pushedRoutes[id] = (name: name, pointsJson: pointsJson);
  }

  @override
  Future<void> deleteRoute(String id) async {
    deletedRoutes.add(id);
  }

  @override
  Future<void> dispose() async {
    await controller.close();
  }
}

class _InMemoryLocalActivityRepository extends LocalActivityRepository {
  _InMemoryLocalActivityRepository()
    : super(
        supportDirectoryProvider: () async =>
            throw StateError('unused in memory'),
      );

  final List<LocalActivityRecord> records = <LocalActivityRecord>[];
  final Map<String, String> gpxByFileName = <String, String>{};

  @override
  Future<List<LocalActivityRecord>> listPage({
    required int offset,
    required int limit,
  }) async {
    if (offset >= records.length) {
      return const <LocalActivityRecord>[];
    }
    return records.skip(offset).take(limit).toList();
  }

  @override
  Future<bool> hasGpx(LocalActivityRecord record) async =>
      gpxByFileName.containsKey(record.gpxFileName);

  @override
  Future<String> readGpxContents(LocalActivityRecord record) async =>
      gpxByFileName[record.gpxFileName]!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _InMemoryLocalActivityRepository localActivities;
  late FakePreferencesStore preferences;
  late SecureStorageService secureStorage;
  late WatchSettingsRepository settingsRepository;
  late _FakeTransport transport;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    localActivities = _InMemoryLocalActivityRepository();
    preferences = FakePreferencesStore();
    secureStorage = SecureStorageService(preferences: preferences);
    settingsRepository = WatchSettingsRepository(
      preferences: preferences,
      secureStorage: secureStorage,
    );
    transport = _FakeTransport();
  });

  tearDown(() async {
    await transport.dispose();
  });

  void addLocalGpxActivity(String id) {
    const gpx = '''
<gpx version="1.1"><trk><trkseg>
  <trkpt lat="41.1000" lon="-8.6000" />
  <trkpt lat="41.1050" lon="-8.5950" />
</trkseg></trk></gpx>
''';
    final fileName = '$id.gpx';
    localActivities.gpxByFileName[fileName] = gpx;
    localActivities.records.add(
      LocalActivityRecord(
        id: id,
        activityType: ActivityType.run,
        startedAt: DateTime.utc(2026, 6, 3, 9, 0),
        endedAt: DateTime.utc(2026, 6, 3, 9, 30),
        elapsedDurationSeconds: 1800,
        distanceMeters: 5200,
        pointCount: 2,
        gpxFileName: fileName,
        uploadStatus: LocalActivityUploadStatus.pending,
        createdAt: DateTime.utc(2026, 6, 3, 9, 30),
        updatedAt: DateTime.utc(2026, 6, 3, 9, 30),
      ),
    );
  }

  void addLocalFitActivity(String id) {
    localActivities.records.add(
      LocalActivityRecord(
        id: id,
        activityType: ActivityType.ride,
        startedAt: DateTime.utc(2026, 6, 4, 9, 0),
        endedAt: DateTime.utc(2026, 6, 4, 9, 30),
        elapsedDurationSeconds: 1800,
        distanceMeters: 0,
        pointCount: 0,
        gpxFileName: '$id.fit',
        uploadStatus: LocalActivityUploadStatus.pending,
        createdAt: DateTime.utc(2026, 6, 4, 9, 30),
        updatedAt: DateTime.utc(2026, 6, 4, 9, 30),
      ),
    );
  }

  WatchSettingsController createController() => WatchSettingsController(
    transport: transport,
    routeService: WatchRouteService(transport: transport),
    localActivities: localActivities,
    settingsRepository: settingsRepository,
    readBaseSettings: () async =>
        const WatchSettings(autoPauseEnabled: true, autoPauseDelaySeconds: 10),
  );

  testWidgets('displays live link status and saves HR + direct upload config', (
    tester,
  ) async {
    final controller = createController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      TestMaterialApp(child: WatchSettingsScreen(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Connected'), findsOneWidget);

    transport.controller.add(
      const WatchTransportEvent.linkStatusChanged(WatchLinkStatus.disconnected),
    );
    await tester.pumpAndSettle();
    expect(find.text('Disconnected'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Max HR (bpm)'),
      '192',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Resting HR (bpm)'),
      '52',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Server URL'),
      'http://192.168.1.50:8080',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'activities:upload API Key'),
      'endurain_secret_key',
    );

    final saveButton = find.text('Save & Sync to Watch');
    await tester.scrollUntilVisible(
      saveButton,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(transport.published, [
      const WatchSettings(
        autoPauseEnabled: true,
        autoPauseDelaySeconds: 10,
        maxHr: 192,
        restingHr: 52,
        directUploadUrl: 'http://192.168.1.50:8080',
        directUploadApiKey: 'endurain_secret_key',
      ),
    ]);
    final persisted = await settingsRepository.load();
    expect(persisted.maxHr, 192);
    expect(persisted.restingHr, 52);
    expect(persisted.directUploadUrl, 'http://192.168.1.50:8080');
    expect(persisted.directUploadApiKey, 'endurain_secret_key');
  });

  testWidgets('lists only local GPX activities and pushes/removes a route', (
    tester,
  ) async {
    addLocalGpxActivity('gpx-run-1');
    addLocalFitActivity('fit-indoor-1');

    final controller = createController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      TestMaterialApp(child: WatchSettingsScreen(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(controller.gpxActivities.map((r) => r.id), ['gpx-run-1']);
    final sendButton = find.text('Send');
    await tester.scrollUntilVisible(
      sendButton,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(sendButton);
    await tester.pumpAndSettle();
    await tester.tap(sendButton);
    await tester.pumpAndSettle();

    expect(transport.pushedRoutes.containsKey('gpx-run-1'), isTrue);
    expect(find.text('Remove'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(transport.deletedRoutes, ['gpx-run-1']);
    expect(find.text('Send'), findsOneWidget);
  });

  test('validates resting HR vs max HR and URL scheme', () async {
    final controller = createController();
    addTearDown(controller.dispose);
    await controller.load();

    final badHr = await controller.saveAndPublishSettings(
      maxHr: 150,
      restingHr: 160,
    );
    expect(badHr, isFalse);
    expect(controller.errorMessage, isNotNull);

    final badUrl = await controller.saveAndPublishSettings(
      directUploadUrl: 'ftp://invalid.local',
    );
    expect(badUrl, isFalse);
    expect(transport.published, isEmpty);
  });
}

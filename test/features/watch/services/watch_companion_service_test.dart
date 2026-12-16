import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:endurain/core/diagnostics/diagnostics_service.dart';
import 'package:endurain/features/activity/repositories/local_activity_repository.dart';
import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_fit_handoff.dart';
import 'package:endurain/features/watch/models/watch_health_handoff.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_session_handoff.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/repositories/watch_ingestion_ledger.dart';
import 'package:endurain/features/watch/services/watch_companion_service.dart';
import 'package:endurain/features/watch/services/watch_session_ingestion_service.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_preferences_store.dart';
import '../../../helpers/recording_controller_factory.dart';
import '../../../helpers/recording_diagnostics.dart';
import '../../../helpers/sqlite_local_activity_repository.dart';

/// In-memory [WatchTransportAdapter] that records acknowledgements and lets a
/// test push transport events.
class FakeWatchTransport implements WatchTransportAdapter {
  FakeWatchTransport({
    this.handoffs = const [],
    this.fitHandoffs = const [],
    this.healthHandoffs = const [],
    this.status = WatchLinkStatus.connected,
    this.failDrain = false,
  });

  final controller = StreamController<WatchTransportEvent>.broadcast();
  List<WatchSessionHandoff> handoffs;
  List<WatchFitHandoff> fitHandoffs;
  List<WatchHealthHandoff> healthHandoffs;
  WatchLinkStatus status;
  bool failDrain;

  final List<String> acknowledged = <String>[];
  final List<String> acknowledgedFit = <String>[];
  final List<String> acknowledgedHealth = <String>[];
  final Map<String, ({String name, String pointsJson})> pushedRoutes =
      <String, ({String name, String pointsJson})>{};
  final List<String> deletedRoutes = <String>[];
  final _firstAcknowledgement = Completer<void>();
  int drainCount = 0;
  bool disposed = false;

  /// When set, each drain waits on it before answering, so a test can make a
  /// request arrive while a drain is in flight.
  Completer<void>? drainGate;

  /// Completes once the first handoff is acknowledged, so a test can wait for
  /// a sync started by an event, whose ingestion does real file I/O.
  Future<void> get firstAcknowledgement => _firstAcknowledgement.future;

  @override
  Stream<WatchTransportEvent> get events => controller.stream;

  @override
  Future<WatchLinkStatus> linkStatus() async => status;

  @override
  Future<WatchDeviceInfo?> watchInfo() async => null;

  @override
  Future<void> pushWearApk(String filePath) async {}

  @override
  Future<List<WatchSessionHandoff>> drainPendingHandoffs() async {
    drainCount++;
    final snapshot = handoffs;
    final gate = drainGate;
    if (gate != null) {
      await gate.future;
    }
    if (failDrain) {
      throw StateError('drain failed');
    }
    return snapshot;
  }

  @override
  Future<List<WatchFitHandoff>> drainPendingFitHandoffs() async {
    if (failDrain) {
      throw StateError('fit drain failed');
    }
    return fitHandoffs;
  }

  final List<WatchSettings> publishedSettings = <WatchSettings>[];
  bool failPublish = false;

  @override
  Future<void> publishSettings(WatchSettings settings) async {
    if (failPublish) {
      throw StateError('publish failed');
    }
    publishedSettings.add(settings);
  }

  @override
  Future<void> acknowledgeHandoff(String sessionId) async {
    acknowledged.add(sessionId);
    if (!_firstAcknowledgement.isCompleted) _firstAcknowledgement.complete();
  }

  @override
  Future<void> acknowledgeFitHandoff(String sessionId) async {
    acknowledgedFit.add(sessionId);
    if (!_firstAcknowledgement.isCompleted) _firstAcknowledgement.complete();
  }

  @override
  Future<List<WatchHealthHandoff>> drainPendingHealthHandoffs() async {
    if (failDrain) {
      throw StateError('transport unavailable');
    }
    return healthHandoffs;
  }

  @override
  Future<void> acknowledgeHealthHandoff(String dayKey) async {
    acknowledgedHealth.add(dayKey);
    healthHandoffs = healthHandoffs.where((h) => h.dayKey != dayKey).toList();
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
    disposed = true;
    await controller.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory supportDirectory;
  late LocalActivityRepository repository;
  late WatchSessionIngestionService ingestion;

  WatchSessionHandoff buildHandoff({
    String sessionId = 'watch_session_1',
    bool isComplete = true,
    List<Object?>? points,
  }) {
    return WatchSessionHandoff.fromJson({
      'version': WatchSessionHandoff.currentPayloadVersion,
      'source': 'wearOs',
      'session': {
        'localSessionId': sessionId,
        'activityType': 'run',
        'status': isComplete ? 'completed' : 'recording',
        'startedAt': '2026-06-03T09:00:00.000Z',
        'endedAt': '2026-06-03T09:00:05.000Z',
      },
      'points':
          points ??
          [
            {
              't': '2026-06-03T09:00:00.000Z',
              'lat': 41.0,
              'lon': -8.0,
              'seg': 0,
            },
            {
              't': '2026-06-03T09:00:05.000Z',
              'lat': 41.001,
              'lon': -8.0,
              'seg': 0,
            },
          ],
    });
  }

  const settings = WatchSettings(
    autoPauseEnabled: true,
    autoPauseDelaySeconds: 10,
  );
  Future<WatchSettings> readSettings() async => settings;

  setUp(() async {
    supportDirectory = await Directory.systemTemp.createTemp('watch_companion');
    repository = createTestLocalActivityRepository(supportDirectory);
    ingestion = WatchSessionIngestionService(
      repository: repository,
      ledger: WatchIngestionLedger(preferences: FakePreferencesStore()),
      finalizer: createTestFinalizer(repository),
    );
  });

  tearDown(() async {
    if (supportDirectory.existsSync()) {
      await supportDirectory.delete(recursive: true);
    }
  });

  test('publishes the settings the watch apps follow', () async {
    final transport = FakeWatchTransport();
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    await service.publishSettings();

    expect(transport.publishedSettings, [settings]);
    await service.dispose();
  });

  test('a failed settings publish is recorded, not thrown', () async {
    final transport = FakeWatchTransport()..failPublish = true;
    final diagnostics = RecordingDiagnostics();
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
      diagnostics: diagnostics,
    );

    await service.publishSettings();

    expect(diagnostics.events, [DiagnosticsEvents.watchSettingsFailed]);
    await service.dispose();
  });

  test('ingests pending sessions and acknowledges them', () async {
    final transport = FakeWatchTransport(handoffs: [buildHandoff()]);
    var uploadDrains = 0;
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
      onActivitiesIngested: () async => uploadDrains++,
    );

    final summary = await service.syncPendingSessions();

    expect(summary.ingested, 1);
    expect(summary.failed, 0);
    expect(transport.acknowledged, ['watch_session_1']);
    expect(uploadDrains, 1);
    await service.dispose();
  });

  test('does not acknowledge an incomplete session', () async {
    final transport = FakeWatchTransport(
      handoffs: [buildHandoff(isComplete: false)],
    );
    var uploadDrains = 0;
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
      onActivitiesIngested: () async => uploadDrains++,
    );

    final summary = await service.syncPendingSessions();

    expect(summary.deferred, 1);
    expect(summary.ingested, 0);
    expect(transport.acknowledged, isEmpty);
    expect(uploadDrains, 0);
    await service.dispose();
  });

  test('does not acknowledge sessions it cannot store yet', () async {
    final transport = FakeWatchTransport(
      handoffs: [
        // Points this app version cannot read.
        buildHandoff(
          sessionId: 'unreadable',
          points: const [
            {'future_schema': true},
          ],
        ),
        // An indoor workout: duration but no route.
        buildHandoff(sessionId: 'indoor', points: const []),
      ],
    );
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    final summary = await service.syncPendingSessions();

    expect(summary.deferred, 2);
    expect(summary.skipped, 0);
    expect(transport.acknowledged, isEmpty);
    await service.dispose();
  });

  test('records no breadcrumbs when nothing is pending', () async {
    final diagnostics = RecordingDiagnostics();
    final service = WatchCompanionService(
      transport: FakeWatchTransport(),
      ingestionService: ingestion,
      readSettings: readSettings,
      diagnostics: diagnostics,
    );

    await service.syncPendingSessions();

    expect(diagnostics.events, isEmpty);
    await service.dispose();
  });

  test('records sync breadcrumbs when sessions are pending', () async {
    final diagnostics = RecordingDiagnostics();
    final service = WatchCompanionService(
      transport: FakeWatchTransport(handoffs: [buildHandoff()]),
      ingestionService: ingestion,
      readSettings: readSettings,
      diagnostics: diagnostics,
    );

    await service.syncPendingSessions();

    expect(
      diagnostics.events,
      containsAllInOrder([
        DiagnosticsEvents.watchSyncStarted,
        DiagnosticsEvents.watchSyncFinished,
      ]),
    );
    await service.dispose();
  });

  test('re-delivery of an ingested session is a duplicate', () async {
    final transport = FakeWatchTransport(handoffs: [buildHandoff()]);
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    await service.syncPendingSessions();
    final summary = await service.syncPendingSessions();

    expect(summary.ingested, 0);
    expect(summary.duplicates, 1);
    expect(transport.acknowledged, ['watch_session_1', 'watch_session_1']);
    await service.dispose();
  });

  test('an upload-queue failure does not escape the sync', () async {
    final transport = FakeWatchTransport(handoffs: [buildHandoff()]);
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
      onActivitiesIngested: () async => throw StateError('upload failed'),
    );

    final summary = await service.syncPendingSessions();

    expect(summary.ingested, 1);
    expect(transport.acknowledged, ['watch_session_1']);
    await service.dispose();
  });

  test('a transport event error does not escape', () async {
    final transport = FakeWatchTransport();
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    transport.controller.addError(StateError('native failure'));
    await pumpEventQueue();

    expect(transport.drainCount, 0);
    await service.dispose();
  });

  test('a transport failure leaves handoffs queued', () async {
    final transport = FakeWatchTransport(
      handoffs: [buildHandoff()],
      failDrain: true,
    );
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    final summary = await service.syncPendingSessions();

    expect(summary.ingested, 0);
    expect(transport.acknowledged, isEmpty);
    await service.dispose();
  });

  test('concurrent syncs share one run with a single follow-up pass', () async {
    final transport = FakeWatchTransport(handoffs: [buildHandoff()]);
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    final first = service.syncPendingSessions();
    final second = service.syncPendingSessions();
    final third = service.syncPendingSessions();
    expect(identical(first, second), isTrue);
    expect(identical(first, third), isTrue);

    final summary = await first;

    // The initial pass plus exactly one follow-up, however many requests
    // arrived while it ran. The follow-up sees the same session as a
    // duplicate, never a second activity.
    expect(transport.drainCount, 2);
    expect(summary.ingested, 1);
    expect(summary.duplicates, 1);
    await service.dispose();
  });

  test('a request during a drain schedules a follow-up pass', () async {
    final gate = Completer<void>();
    final transport = FakeWatchTransport()..drainGate = gate;
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    final first = service.syncPendingSessions();
    await pumpEventQueue();
    // The watch queues a session after the running pass read the list.
    transport
      ..handoffs = [buildHandoff()]
      ..drainGate = null;
    transport.controller.add(const WatchTransportEvent.handoffAvailable());
    await pumpEventQueue();
    gate.complete();

    final summary = await first;

    expect(transport.drainCount, 2);
    expect(summary.ingested, 1);
    expect(transport.acknowledged, ['watch_session_1']);
    await service.dispose();
  });

  test('discarding acknowledges every pending session unstored', () async {
    final transport = FakeWatchTransport(
      handoffs: [
        buildHandoff(),
        buildHandoff(sessionId: 'watch_session_2', isComplete: false),
      ],
    );
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    await service.discardPendingSessions();

    expect(transport.acknowledged, ['watch_session_1', 'watch_session_2']);
    expect(await repository.count(), 0);
    await service.dispose();
  });

  test('discarding waits for the sync pass in progress', () async {
    final gate = Completer<void>();
    final transport = FakeWatchTransport(handoffs: [buildHandoff()])
      ..drainGate = gate;
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    final sync = service.syncPendingSessions();
    await pumpEventQueue();
    final discard = service.discardPendingSessions();
    await pumpEventQueue();

    // The discard has not read the inbox while the sync still holds it.
    expect(transport.drainCount, 1);

    transport.drainGate = null;
    gate.complete();
    await sync;
    await discard;

    expect(transport.drainCount, 2);
    expect(await repository.count(), 1);
    await service.dispose();
  });

  test('a transport failure fails the discard', () async {
    final service = WatchCompanionService(
      transport: FakeWatchTransport(failDrain: true),
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    await expectLater(service.discardPendingSessions(), throwsStateError);
    await service.dispose();
  });

  test('a handoff-available event triggers a sync', () async {
    final transport = FakeWatchTransport(handoffs: [buildHandoff()]);
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    transport.controller.add(const WatchTransportEvent.handoffAvailable());
    // The ingestion writes files, which pumpEventQueue does not wait for.
    await transport.firstAcknowledgement.timeout(const Duration(seconds: 10));

    expect(transport.drainCount, 1);
    expect(transport.acknowledged, ['watch_session_1']);
    await service.dispose();
  });

  test('becoming reachable syncs pending handoffs', () async {
    final transport = FakeWatchTransport(handoffs: [buildHandoff()]);
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    transport.controller.add(
      const WatchTransportEvent.linkStatusChanged(WatchLinkStatus.connected),
    );
    await pumpEventQueue();

    expect(transport.drainCount, 1);
    await service.dispose();
  });

  test('an unreachable link does not trigger a sync', () async {
    final transport = FakeWatchTransport(handoffs: [buildHandoff()]);
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    transport.controller.add(
      const WatchTransportEvent.linkStatusChanged(WatchLinkStatus.disconnected),
    );
    await pumpEventQueue();

    expect(transport.drainCount, 0);
    await service.dispose();
  });

  test('dispose stops listening and releases the transport', () async {
    final transport = FakeWatchTransport(handoffs: [buildHandoff()]);
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
    );

    await service.dispose();

    expect(transport.disposed, isTrue);
    expect(await service.syncPendingSessions(), isA<WatchSyncSummary>());
    expect(transport.drainCount, 0);
  });

  test('the unsupported transport is inert', () async {
    const transport = UnsupportedWatchTransport();

    expect(await transport.linkStatus(), WatchLinkStatus.unsupported);
    expect(await transport.drainPendingHandoffs(), isEmpty);
    expect(await transport.drainPendingFitHandoffs(), isEmpty);
    await transport.acknowledgeHandoff('session_1');
    await transport.acknowledgeFitHandoff('fit_1');
    await transport.pushRoute(id: 'r', name: 'Loop', pointsJson: '[[0,0]]');
    await transport.deleteRoute('r');
    await transport.dispose();
  });

  test('ingests binary FIT handoffs including indoor pointCount == 0 and triggers upload', () async {
    final fitBytes = Uint8List.fromList(<int>[0x0E, 0x10, 0x2E, 0x46]);
    final fitHandoff = WatchFitHandoff(
      sessionId: 'fit-indoor-42',
      activityType: 'run',
      startedAt: DateTime.utc(2026, 6, 3, 9, 0),
      endedAt: DateTime.utc(2026, 6, 3, 9, 25),
      elapsedSeconds: 1500,
      distanceMeters: 4200.0,
      pointCount: 0,
      fitBytes: fitBytes,
    );
    final transport = FakeWatchTransport(fitHandoffs: [fitHandoff]);
    var uploadDrains = 0;
    final service = WatchCompanionService(
      transport: transport,
      ingestionService: ingestion,
      readSettings: readSettings,
      onActivitiesIngested: () async => uploadDrains++,
    );

    final summary = await service.syncPendingSessions();

    expect(summary.ingested, 1);
    expect(summary.failed, 0);
    expect(transport.acknowledgedFit, ['fit-indoor-42']);
    expect(uploadDrains, 1);
    final expectedId = WatchSessionIngestionService.localActivityIdForFit(
      fitHandoff,
    );
    final stored = await repository.get(expectedId);
    expect(stored, isNotNull);
    expect(stored!.gpxFileName, '$expectedId.fit');
    expect(stored.pointCount, 0);
    await service.dispose();
  });

  test(
    'discardPendingSessions acknowledges pending FIT handoffs too',
    () async {
      final fitHandoff = WatchFitHandoff(
        sessionId: 'fit-discard-1',
        activityType: 'ride',
        startedAt: DateTime.utc(2026, 6, 3, 9, 0),
        endedAt: DateTime.utc(2026, 6, 3, 9, 10),
        elapsedSeconds: 600,
        distanceMeters: 0,
        pointCount: 0,
        fitBytes: Uint8List.fromList(<int>[1, 2, 3]),
      );
      final transport = FakeWatchTransport(
        handoffs: [buildHandoff(sessionId: 'json-discard-1')],
        fitHandoffs: [fitHandoff],
      );
      final service = WatchCompanionService(
        transport: transport,
        ingestionService: ingestion,
        readSettings: readSettings,
      );

      await service.discardPendingSessions();

      expect(transport.acknowledged, ['json-discard-1']);
      expect(transport.acknowledgedFit, ['fit-discard-1']);
      expect(await repository.count(), 0);
      await service.dispose();
    },
  );
}

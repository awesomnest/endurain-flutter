import 'dart:async';

import 'package:endurain/core/diagnostics/diagnostics_service.dart';
import 'package:endurain/core/utils/serial_task_queue.dart';
import 'package:endurain/core/utils/single_flight.dart';
import 'package:endurain/features/watch/models/watch_fit_handoff.dart';
import 'package:endurain/features/watch/models/watch_health_handoff.dart';
import 'package:endurain/features/watch/models/watch_session_handoff.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/services/watch_session_ingestion_service.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';

/// Summary of one sync pass over the pending watch handoffs.
class WatchSyncSummary {
  const WatchSyncSummary({
    this.ingested = 0,
    this.duplicates = 0,
    this.skipped = 0,
    this.deferred = 0,
    this.failed = 0,
    this.healthBatchesSynced = 0,
  });

  final int ingested;
  final int duplicates;

  /// Empty sessions, acknowledged and dropped.
  final int skipped;

  /// Sessions left queued on the watch without being an error: still
  /// incomplete, unreadable by this app version, or without a GPS route.
  final int deferred;

  final int failed;

  /// Daily passive health batches uploaded to `POST /api/v1/health/sync/batch`.
  final int healthBatchesSynced;

  bool get hasNewActivities => ingested > 0;

  WatchSyncSummary operator +(WatchSyncSummary other) => WatchSyncSummary(
    ingested: ingested + other.ingested,
    duplicates: duplicates + other.duplicates,
    skipped: skipped + other.skipped,
    deferred: deferred + other.deferred,
    failed: failed + other.failed,
    healthBatchesSynced: healthBatchesSynced + other.healthBatchesSynced,
  );
}

/// App-lifetime coordinator that pulls finished sessions and daily passive
/// health batches off a paired watch and feeds them into the phone's pipeline.
class WatchCompanionService {
  WatchCompanionService({
    required WatchTransportAdapter transport,
    required WatchSessionIngestionService ingestionService,
    required Future<WatchSettings> Function() readSettings,
    Future<void> Function()? onActivitiesIngested,
    Future<bool> Function(Map<String, dynamic> batch)? uploadHealthBatch,
    DiagnosticsRecorder? diagnostics,
  }) : _transport = transport,
       _ingestionService = ingestionService,
       _readSettings = readSettings,
       _onActivitiesIngested = onActivitiesIngested,
       _uploadHealthBatch = uploadHealthBatch,
       _diagnostics = diagnostics ?? const NoopDiagnosticsRecorder() {
    _eventSubscription = _transport.events.listen(
      _handleEvent,
      // A transport-level failure must not escape as an uncaught async error:
      // the handoffs stay queued and the next sync pass retries them.
      onError: _recordFailure,
    );
  }

  final WatchTransportAdapter _transport;
  final WatchSessionIngestionService _ingestionService;
  final Future<WatchSettings> Function() _readSettings;
  final Future<void> Function()? _onActivitiesIngested;
  final Future<bool> Function(Map<String, dynamic> batch)? _uploadHealthBatch;
  final DiagnosticsRecorder _diagnostics;

  StreamSubscription<WatchTransportEvent>? _eventSubscription;

  /// Serializes the work that reads the inbox: sync passes and discards.
  final SerialTaskQueue _inboxWork = SerialTaskQueue();
  late final SingleFlight<WatchSyncSummary> _syncFlight =
      SingleFlight<WatchSyncSummary>(
        pass: () => _inboxWork.run(_runSync),
        combine: (total, next) => total + next,
        canContinue: () => !_disposed,
      );
  bool _disposed = false;

  /// Drains every pending JSON, `.fit`, and daily health handoff.
  Future<WatchSyncSummary> syncPendingSessions() => _syncFlight.run();

  /// Acknowledges every pending handoff without storing it.
  Future<void> discardPendingSessions() {
    return _inboxWork.run(() async {
      final handoffs = await _transport.drainPendingHandoffs();
      for (final handoff in handoffs) {
        await _transport.acknowledgeHandoff(handoff.sessionId);
      }
      final fitHandoffs = await _transport.drainPendingFitHandoffs();
      for (final handoff in fitHandoffs) {
        await _transport.acknowledgeFitHandoff(handoff.sessionId);
      }
      final healthHandoffs = await _transport.drainPendingHealthHandoffs();
      for (final handoff in healthHandoffs) {
        await _transport.acknowledgeHealthHandoff(handoff.dayKey);
      }
    });
  }

  Future<WatchSyncSummary> _runSync() async {
    if (_disposed) {
      return const WatchSyncSummary();
    }

    final handoffs = await _drainHandoffs();
    final fitHandoffs = await _drainFitHandoffs();
    final healthHandoffs = await _drainHealthHandoffs();
    final pendingCount =
        (handoffs?.length ?? 0) +
        (fitHandoffs?.length ?? 0) +
        (healthHandoffs?.length ?? 0);
    if (pendingCount == 0) {
      return const WatchSyncSummary();
    }
    _diagnostics.recordBreadcrumbSync(
      DiagnosticsEvents.watchSyncStarted,
      details: {'pending': pendingCount},
    );

    final counts = _SyncCounts();
    if (handoffs != null) {
      for (final handoff in handoffs) {
        final result = await _ingestionService.ingest(handoff);
        counts.record(result.outcome);
        if (result.isAcknowledgeable) {
          await _acknowledgeQuietly(
            () => _transport.acknowledgeHandoff(handoff.sessionId),
          );
        }
      }
    }
    if (fitHandoffs != null) {
      for (final fitHandoff in fitHandoffs) {
        final result = await _ingestionService.ingestFit(fitHandoff);
        counts.record(result.outcome);
        if (result.isAcknowledgeable) {
          await _acknowledgeQuietly(
            () => _transport.acknowledgeFitHandoff(fitHandoff.sessionId),
          );
        }
      }
    }
    final uploadHealth = _uploadHealthBatch;
    if (healthHandoffs != null && uploadHealth != null) {
      for (final healthHandoff in healthHandoffs) {
        try {
          final uploaded = await uploadHealth(healthHandoff.batch);
          if (uploaded) {
            counts.healthBatchesSynced++;
            await _acknowledgeQuietly(
              () => _transport.acknowledgeHealthHandoff(healthHandoff.dayKey),
            );
          }
        } catch (error) {
          _recordFailure(error);
        }
      }
    }

    final summary = counts.toSummary();
    _diagnostics.recordBreadcrumbSync(
      DiagnosticsEvents.watchSyncFinished,
      details: {
        'ingested': summary.ingested,
        'duplicates': summary.duplicates,
        'skipped': summary.skipped,
        'deferred': summary.deferred,
        'failed': summary.failed,
        'health_batches': summary.healthBatchesSynced,
      },
    );

    final onActivitiesIngested = _onActivitiesIngested;
    if (summary.hasNewActivities && onActivitiesIngested != null) {
      try {
        await onActivitiesIngested();
      } catch (error) {
        _recordFailure(error);
      }
    }
    return summary;
  }

  /// Sends the settings the watch apps follow to the paired watch.
  Future<void> publishSettings() async {
    if (_disposed) {
      return;
    }
    try {
      await _transport.publishSettings(await _readSettings());
    } catch (error) {
      _diagnostics.recordBreadcrumbSync(
        DiagnosticsEvents.watchSettingsFailed,
        details: {'type': error.runtimeType.toString()},
      );
    }
  }

  Future<void> _acknowledgeQuietly(Future<void> Function() acknowledge) async {
    try {
      await acknowledge();
    } catch (_) {
      // Intentionally ignored; the item is already persisted or synced.
    }
  }

  Future<List<WatchSessionHandoff>?> _drainHandoffs() async {
    try {
      return await _transport.drainPendingHandoffs();
    } catch (error) {
      _recordFailure(error);
      return null;
    }
  }

  Future<List<WatchFitHandoff>?> _drainFitHandoffs() async {
    try {
      return await _transport.drainPendingFitHandoffs();
    } catch (error) {
      _recordFailure(error);
      return null;
    }
  }

  Future<List<WatchHealthHandoff>?> _drainHealthHandoffs() async {
    try {
      return await _transport.drainPendingHealthHandoffs();
    } catch (error) {
      _recordFailure(error);
      return null;
    }
  }

  void _recordFailure(Object error) {
    _diagnostics.recordBreadcrumbSync(
      DiagnosticsEvents.watchSyncFailed,
      details: {'type': error.runtimeType.toString()},
    );
  }

  void _handleEvent(WatchTransportEvent event) {
    switch (event.type) {
      case WatchTransportEventType.linkStatusChanged:
        final status = event.linkStatus;
        if (status != null) {
          if (status.isReachable) {
            unawaited(syncPendingSessions());
          }
        }
      case WatchTransportEventType.handoffAvailable:
        unawaited(syncPendingSessions());
      case WatchTransportEventType.watchInfoChanged:
      case WatchTransportEventType.wearApkProgress:
        break;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    await _transport.dispose();
  }
}

class _SyncCounts {
  int ingested = 0;
  int duplicates = 0;
  int skipped = 0;
  int deferred = 0;
  int failed = 0;
  int healthBatchesSynced = 0;

  void record(WatchIngestionOutcome outcome) {
    switch (outcome) {
      case WatchIngestionOutcome.ingested:
        ingested++;
      case WatchIngestionOutcome.duplicate:
        duplicates++;
      case WatchIngestionOutcome.empty:
        skipped++;
      case WatchIngestionOutcome.incomplete:
      case WatchIngestionOutcome.unreadable:
      case WatchIngestionOutcome.noRoute:
        deferred++;
      case WatchIngestionOutcome.failed:
        failed++;
    }
  }

  WatchSyncSummary toSummary() => WatchSyncSummary(
    ingested: ingested,
    duplicates: duplicates,
    skipped: skipped,
    deferred: deferred,
    failed: failed,
    healthBatchesSynced: healthBatchesSynced,
  );
}

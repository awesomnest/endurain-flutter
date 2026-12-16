import 'package:endurain/app/app_infrastructure.dart';
import 'package:endurain/app/modules/activity_module.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/activity/services/movement_auto_pause_config.dart';
import 'package:endurain/features/watch/controllers/watch_settings_controller.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/repositories/watch_ingestion_ledger.dart';
import 'package:endurain/features/watch/repositories/watch_settings_repository.dart';
import 'package:endurain/features/watch/services/watch_companion_service.dart';
import 'package:endurain/features/watch/services/watch_route_service.dart';
import 'package:endurain/features/watch/services/watch_session_ingestion_service.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:endurain/features/watch/services/watch_transport_channel.dart';

/// Wires the companion-watch feature: the platform transport, the idempotent
/// session ingestion, route sync, settings storage, and the app-lifetime
/// coordinator that hands ingested activities to the existing upload queue.
class WatchModule {
  WatchModule({
    required AppInfrastructure infra,
    required ActivityModule activity,
    Future<({int maxHr, int restingHr})?> Function()? fetchServerHrZones,
    Future<bool> Function(Map<String, dynamic> batch)? uploadHealthBatch,
  }) : _infra = infra,
       _activity = activity,
       _fetchServerHrZones = fetchServerHrZones,
       _uploadHealthBatch = uploadHealthBatch;

  final AppInfrastructure _infra;
  final ActivityModule _activity;
  final Future<({int maxHr, int restingHr})?> Function()? _fetchServerHrZones;
  final Future<bool> Function(Map<String, dynamic> batch)? _uploadHealthBatch;

  late final WatchTransportAdapter _transport = createTransportAdapter();

  /// Shared watch transport adapter used by companion sync and OTA watch updates.
  WatchTransportAdapter get transport => _transport;

  /// Durable record of ingested watch sessions, used for deduplication and
  /// to let Health Sync skip workouts a watch session already covers.
  late final WatchIngestionLedger ledger = WatchIngestionLedger(
    preferences: _infra.preferences,
  );

  late final WatchSettingsRepository settingsRepository =
      WatchSettingsRepository(
        preferences: _infra.preferences,
        secureStorage: _infra.secureStorage,
      );

  late final WatchRouteService routeService = WatchRouteService(
    transport: _transport,
  );

  late final WatchSessionIngestionService ingestion =
      WatchSessionIngestionService(
        repository: _activity.localActivities,
        ledger: ledger,
        finalizer: _activity.finalizer,
        diagnostics: _infra.diagnostics,
      );

  /// App-lifetime coordinator. Consumers obtain it from the app scope and must
  /// NOT dispose it.
  late final WatchCompanionService companion = WatchCompanionService(
    transport: _transport,
    ingestionService: ingestion,
    readSettings: _readSettings,
    onActivitiesIngested: _activity.uploadQueue.drain,
    uploadHealthBatch: _uploadHealthBatch,
    diagnostics: _infra.diagnostics,
  );

  /// Creates a route-owned [WatchSettingsController] for the Watch settings screen.
  WatchSettingsController createSettingsController() {
    return WatchSettingsController(
      transport: _transport,
      routeService: routeService,
      localActivities: _activity.localActivities,
      settingsRepository: settingsRepository,
      readBaseSettings: _readBaseSettings,
      fetchServerHrZones: _fetchServerHrZones,
      syncPendingWatchData: companion.syncPendingSessions,
    );
  }

  Future<WatchSettings> _readBaseSettings() async =>
      watchSettingsFor(await _activity.autoPauseSettings.getConfig());

  /// The phone's auto-pause and companion preferences, which the watch follows.
  Future<WatchSettings> _readSettings() async {
    final base = await _readBaseSettings();
    final prefs = await settingsRepository.load();
    return WatchSettings(
      autoPauseEnabled: base.autoPauseEnabled,
      autoPauseDelaySeconds: base.autoPauseDelaySeconds,
      maxHr: prefs.maxHr,
      restingHr: prefs.restingHr,
      directUploadUrl: prefs.directUploadUrl,
      directUploadApiKey: prefs.directUploadApiKey,
      passiveHealthEnabled: prefs.passiveHealthEnabled,
    );
  }

  /// The [WatchSettings] that carry the phone's [autoPause] configuration.
  static WatchSettings watchSettingsFor(MovementAutoPauseConfig autoPause) =>
      WatchSettings(
        autoPauseEnabled: autoPause.enabled,
        autoPauseDelaySeconds: autoPause.pauseDelay.inSeconds,
      );

  /// Builds the watch transport for the current platform.
  WatchTransportAdapter createTransportAdapter() {
    if (isMobilePlatform) {
      return MethodChannelWatchTransport();
    }
    return const UnsupportedWatchTransport();
  }
}

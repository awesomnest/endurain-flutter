import 'dart:async';

import 'package:endurain/features/activity/models/local_activity_record.dart';
import 'package:endurain/features/activity/repositories/local_activity_repository.dart';
import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/repositories/watch_settings_repository.dart';
import 'package:endurain/features/watch/services/watch_companion_service.dart';
import 'package:endurain/features/watch/services/watch_route_service.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// State and actions for `WatchSettingsScreen`: live watch link status and
/// installed version, HR zone thresholds, optional Home-LAN direct upload
/// credentials, manual watch handoff sync, and pushing local GPX activities as
/// simplified watch breadcrumb routes.
class WatchSettingsController extends SafeNotifier {
  WatchSettingsController({
    required WatchTransportAdapter transport,
    required WatchRouteService routeService,
    required LocalActivityRepository localActivities,
    required WatchSettingsRepository settingsRepository,
    Future<WatchSettings> Function()? readBaseSettings,
    Future<({int maxHr, int restingHr})?> Function()? fetchServerHrZones,
    Future<WatchSyncSummary> Function()? syncPendingWatchData,
  }) : _transport = transport,
       _routeService = routeService,
       _localActivities = localActivities,
       _settingsRepository = settingsRepository,
       _readBaseSettings = readBaseSettings,
       _fetchServerHrZones = fetchServerHrZones,
       _syncPendingWatchData = syncPendingWatchData;

  static const int _routeActivityPageLimit = 50;

  final WatchTransportAdapter _transport;
  final WatchRouteService _routeService;
  final LocalActivityRepository _localActivities;
  final WatchSettingsRepository _settingsRepository;
  final Future<WatchSettings> Function()? _readBaseSettings;
  final Future<({int maxHr, int restingHr})?> Function()? _fetchServerHrZones;
  final Future<WatchSyncSummary> Function()? _syncPendingWatchData;

  StreamSubscription<WatchTransportEvent>? _eventSubscription;

  bool _isLoaded = false;
  bool _isSaving = false;
  bool _isSyncingServerHrZones = false;
  bool _isSyncingWatchData = false;
  String? _busyRouteId;
  WatchLinkStatus _linkStatus = WatchLinkStatus.unsupported;
  WatchDeviceInfo? _watchInfo;
  int? _maxHr;
  int? _restingHr;
  String? _directUploadUrl;
  String? _directUploadApiKey;
  bool _passiveHealthEnabled = true;
  List<LocalActivityRecord> _gpxActivities = const <LocalActivityRecord>[];
  Set<String> _pushedRouteIds = <String>{};
  String? _statusMessage;
  String? _errorMessage;

  bool get isLoaded => _isLoaded;
  bool get isSaving => _isSaving;
  bool get isSyncingServerHrZones => _isSyncingServerHrZones;
  bool get isSyncingWatchData => _isSyncingWatchData;
  bool get canSyncHrZonesFromServer => _fetchServerHrZones != null;
  bool get canSyncWatchData => _syncPendingWatchData != null;
  String? get busyRouteId => _busyRouteId;
  WatchLinkStatus get linkStatus => _linkStatus;
  WatchDeviceInfo? get watchInfo => _watchInfo;
  int? get maxHr => _maxHr;
  int? get restingHr => _restingHr;
  String? get directUploadUrl => _directUploadUrl;
  String? get directUploadApiKey => _directUploadApiKey;
  bool get passiveHealthEnabled => _passiveHealthEnabled;
  List<LocalActivityRecord> get gpxActivities => _gpxActivities;
  Set<String> get pushedRouteIds => Set<String>.unmodifiable(_pushedRouteIds);
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;

  Future<void> load() async {
    _eventSubscription ??= _transport.events.listen(
      _handleTransportEvent,
      onError: (_) {},
    );
    try {
      final results = await Future.wait<Object?>([
        _transport.linkStatus(),
        _settingsRepository.load(),
        _loadLocalGpxActivities(),
        _transport.watchInfo(),
      ]);
      if (isDisposed) {
        return;
      }
      _linkStatus = results[0]! as WatchLinkStatus;
      final prefs = results[1]! as WatchCompanionPreferences;
      _maxHr = prefs.maxHr;
      _restingHr = prefs.restingHr;
      _directUploadUrl = prefs.directUploadUrl;
      _directUploadApiKey = prefs.directUploadApiKey;
      _passiveHealthEnabled = prefs.passiveHealthEnabled;
      _pushedRouteIds = Set<String>.of(prefs.pushedRouteIds);
      _gpxActivities = results[2]! as List<LocalActivityRecord>;
      _watchInfo = results[3] as WatchDeviceInfo?;
      _errorMessage = null;
      if (_maxHr == null && _restingHr == null && _fetchServerHrZones != null) {
        await _autoPopulateHrZonesFromServer();
      }
    } catch (_) {
      if (isDisposed) {
        return;
      }
      _errorMessage = 'Could not load watch settings.';
    } finally {
      if (!isDisposed) {
        _isLoaded = true;
        notify();
      }
    }
  }

  Future<void> refreshLinkStatus() async {
    try {
      final results = await Future.wait<Object?>([
        _transport.linkStatus(),
        _transport.watchInfo(),
      ]);
      if (isDisposed) {
        return;
      }
      _linkStatus = results[0]! as WatchLinkStatus;
      _watchInfo = results[1] as WatchDeviceInfo?;
      _errorMessage = null;
      notify();
    } catch (_) {
      if (isDisposed) {
        return;
      }
      _errorMessage = 'Could not refresh watch connection status.';
      notify();
    }
  }

  /// Drains pending workouts and daily passive health batches from the watch.
  Future<bool> syncWatchDataNow() async {
    final sync = _syncPendingWatchData;
    if (sync == null || _isSyncingWatchData) {
      return false;
    }
    _isSyncingWatchData = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      final summary = await sync();
      final info = await _transport.watchInfo();
      if (isDisposed) {
        return true;
      }
      _watchInfo = info;
      if (summary.ingested > 0 || summary.healthBatchesSynced > 0) {
        _statusMessage =
            'Synced ${summary.ingested} workout(s) and '
            '${summary.healthBatchesSynced} health batch(es) from watch.';
      } else {
        _statusMessage =
            'Watch is up to date — no pending workouts or health batches.';
      }
      return true;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not sync pending data from the watch.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isSyncingWatchData = false;
        notify();
      }
    }
  }

  /// Persists and syncs the 24/7 passive health tracking toggle immediately.
  Future<bool> setPassiveHealthEnabled(bool enabled) {
    return saveAndPublishSettings(
      maxHr: _maxHr,
      restingHr: _restingHr,
      directUploadUrl: _directUploadUrl,
      directUploadApiKey: _directUploadApiKey,
      passiveHealthEnabled: enabled,
    );
  }

  /// Validates, persists, and publishes HR zones, 24/7 passive health toggle,
  /// and optional Home-LAN direct upload settings to the paired watch.
  Future<bool> saveAndPublishSettings({
    int? maxHr,
    int? restingHr,
    String? directUploadUrl,
    String? directUploadApiKey,
    bool? passiveHealthEnabled,
  }) async {
    final validationError = WatchCompanionPreferences.validateSettings(
      maxHr: maxHr,
      restingHr: restingHr,
      directUploadUrl: directUploadUrl,
    );
    if (validationError != null) {
      _errorMessage = validationError;
      _statusMessage = null;
      notify();
      return false;
    }

    _isSaving = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      final normalizedUrl = _normalizeOptionalText(directUploadUrl);
      final normalizedKey = _normalizeOptionalText(directUploadApiKey);
      final nextPassive = passiveHealthEnabled ?? _passiveHealthEnabled;
      await _persistAndPublish(
        maxHr: maxHr,
        restingHr: restingHr,
        directUploadUrl: normalizedUrl,
        directUploadApiKey: normalizedKey,
        passiveHealthEnabled: nextPassive,
      );
      if (isDisposed) {
        return true;
      }
      _maxHr = maxHr;
      _restingHr = restingHr;
      _directUploadUrl = normalizedUrl;
      _directUploadApiKey = normalizedKey;
      _passiveHealthEnabled = nextPassive;
      _statusMessage = 'Watch settings saved and synced.';
      return true;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not sync settings to the watch.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isSaving = false;
        notify();
      }
    }
  }

  /// Fetches the latest athlete HR zone thresholds from the Endurain server,
  /// saves them locally, and immediately publishes them to the paired watch.
  Future<bool> syncHrZonesFromServer() async {
    if (_fetchServerHrZones == null || _isSyncingServerHrZones || _isSaving) {
      return false;
    }
    _isSyncingServerHrZones = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      return await _applyFetchedServerHrZones(silent: false);
    } finally {
      if (!isDisposed) {
        _isSyncingServerHrZones = false;
        notify();
      }
    }
  }

  Future<void> _autoPopulateHrZonesFromServer() async {
    await _applyFetchedServerHrZones(silent: true);
  }

  Future<bool> _applyFetchedServerHrZones({required bool silent}) async {
    try {
      final zones = await _fetchServerHrZones?.call();
      if (isDisposed) {
        return false;
      }
      if (zones == null) {
        if (!silent) {
          _errorMessage = 'No athlete HR settings found on server.';
        }
        return false;
      }
      final validationError = WatchCompanionPreferences.validateSettings(
        maxHr: zones.maxHr,
        restingHr: zones.restingHr,
        directUploadUrl: _directUploadUrl,
      );
      if (validationError != null) {
        if (!silent) {
          _errorMessage = validationError;
        }
        return false;
      }
      await _persistAndPublish(
        maxHr: zones.maxHr,
        restingHr: zones.restingHr,
        directUploadUrl: _directUploadUrl,
        directUploadApiKey: _directUploadApiKey,
        passiveHealthEnabled: _passiveHealthEnabled,
      );
      if (isDisposed) {
        return true;
      }
      _maxHr = zones.maxHr;
      _restingHr = zones.restingHr;
      _statusMessage = 'HR zones synced from server and sent to watch.';
      return true;
    } catch (_) {
      if (!silent && !isDisposed) {
        _errorMessage = 'Could not sync HR zones from server.';
      }
      return false;
    }
  }

  Future<void> _persistAndPublish({
    required int? maxHr,
    required int? restingHr,
    required String? directUploadUrl,
    required String? directUploadApiKey,
    required bool passiveHealthEnabled,
  }) async {
    await _settingsRepository.saveSettings(
      maxHr: maxHr,
      restingHr: restingHr,
      directUploadUrl: directUploadUrl,
      directUploadApiKey: directUploadApiKey,
      passiveHealthEnabled: passiveHealthEnabled,
    );
    final base =
        await _readBaseSettings?.call() ??
        const WatchSettings(autoPauseEnabled: false, autoPauseDelaySeconds: 5);
    await _transport.publishSettings(
      WatchSettings(
        autoPauseEnabled: base.autoPauseEnabled,
        autoPauseDelaySeconds: base.autoPauseDelaySeconds,
        maxHr: maxHr,
        restingHr: restingHr,
        directUploadUrl: directUploadUrl,
        directUploadApiKey: directUploadApiKey,
        passiveHealthEnabled: passiveHealthEnabled,
      ),
    );
  }

  /// Reads the GPX file for [record], simplifies it via [WatchRouteService],
  /// and pushes it to the watch.
  Future<bool> pushActivityRoute(LocalActivityRecord record) async {
    if (_busyRouteId != null) {
      return false;
    }
    _busyRouteId = record.id;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      final gpx = await _localActivities.readGpxContents(record);
      final routeName = WatchRouteService.formatActivityRouteName(record);
      final pointCount = await _routeService.pushGpxRoute(
        id: record.id,
        name: routeName,
        gpx: gpx,
      );
      final updatedIds = Set<String>.of(_pushedRouteIds)..add(record.id);
      await _settingsRepository.savePushedRouteIds(updatedIds);
      if (isDisposed) {
        return true;
      }
      _pushedRouteIds = updatedIds;
      _statusMessage = 'Sent "$routeName" ($pointCount points) to watch.';
      return true;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not push route to watch.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _busyRouteId = null;
        notify();
      }
    }
  }

  /// Removes a previously pushed route from the watch.
  Future<bool> deletePushedRoute(String routeId) async {
    if (_busyRouteId != null) {
      return false;
    }
    _busyRouteId = routeId;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      await _routeService.deleteRoute(routeId);
      final updatedIds = Set<String>.of(_pushedRouteIds)..remove(routeId);
      await _settingsRepository.savePushedRouteIds(updatedIds);
      if (isDisposed) {
        return true;
      }
      _pushedRouteIds = updatedIds;
      _statusMessage = 'Removed route from watch.';
      return true;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not remove route from watch.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _busyRouteId = null;
        notify();
      }
    }
  }

  Future<List<LocalActivityRecord>> _loadLocalGpxActivities() async {
    final page = await _localActivities.listPage(
      offset: 0,
      limit: _routeActivityPageLimit,
    );
    final result = <LocalActivityRecord>[];
    for (final record in page) {
      if (!record.gpxFileName.toLowerCase().endsWith('.gpx') ||
          record.pointCount <= 0) {
        continue;
      }
      if (await _localActivities.hasGpx(record)) {
        result.add(record);
      }
    }
    return result;
  }

  String? _normalizeOptionalText(String? value) {
    final trimmed = value?.trim();
    return trimmed != null && trimmed.isNotEmpty ? trimmed : null;
  }

  void _handleTransportEvent(WatchTransportEvent event) {
    if (event.type == WatchTransportEventType.linkStatusChanged &&
        event.linkStatus != null) {
      _linkStatus = event.linkStatus!;
      notify();
      unawaited(_refreshWatchInfoQuietly());
    } else if (event.type == WatchTransportEventType.watchInfoChanged) {
      unawaited(_refreshWatchInfoQuietly());
    }
  }

  Future<void> _refreshWatchInfoQuietly() async {
    try {
      final info = await _transport.watchInfo();
      if (!isDisposed) {
        _watchInfo = info;
        notify();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(_eventSubscription?.cancel());
    _eventSubscription = null;
    super.dispose();
  }
}

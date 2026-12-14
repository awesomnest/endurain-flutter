import 'dart:async';

import 'package:endurain/features/activity/models/local_activity_record.dart';
import 'package:endurain/features/activity/repositories/local_activity_repository.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/repositories/watch_settings_repository.dart';
import 'package:endurain/features/watch/services/watch_route_service.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// State and actions for `WatchSettingsScreen`: live watch link status, HR
/// zone thresholds, optional Home-LAN direct upload credentials, and pushing
/// local GPX activities as simplified watch breadcrumb routes.
class WatchSettingsController extends SafeNotifier {
  WatchSettingsController({
    required WatchTransportAdapter transport,
    required WatchRouteService routeService,
    required LocalActivityRepository localActivities,
    required WatchSettingsRepository settingsRepository,
    Future<WatchSettings> Function()? readBaseSettings,
    Future<({int maxHr, int restingHr})?> Function()? fetchServerHrZones,
  }) : _transport = transport,
       _routeService = routeService,
       _localActivities = localActivities,
       _settingsRepository = settingsRepository,
       _readBaseSettings = readBaseSettings,
       _fetchServerHrZones = fetchServerHrZones;

  static const int _routeActivityPageLimit = 50;

  final WatchTransportAdapter _transport;
  final WatchRouteService _routeService;
  final LocalActivityRepository _localActivities;
  final WatchSettingsRepository _settingsRepository;
  final Future<WatchSettings> Function()? _readBaseSettings;
  final Future<({int maxHr, int restingHr})?> Function()? _fetchServerHrZones;

  StreamSubscription<WatchTransportEvent>? _eventSubscription;

  bool _isLoaded = false;
  bool _isSaving = false;
  bool _isSyncingServerHrZones = false;
  String? _busyRouteId;
  WatchLinkStatus _linkStatus = WatchLinkStatus.unsupported;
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
  bool get canSyncHrZonesFromServer => _fetchServerHrZones != null;
  String? get busyRouteId => _busyRouteId;
  WatchLinkStatus get linkStatus => _linkStatus;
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
      final status = await _transport.linkStatus();
      if (isDisposed) {
        return;
      }
      _linkStatus = status;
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
    final validationError = _validateSettings(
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
      await _settingsRepository.saveSettings(
        maxHr: maxHr,
        restingHr: restingHr,
        directUploadUrl: normalizedUrl,
        directUploadApiKey: normalizedKey,
        passiveHealthEnabled: nextPassive,
      );
      final base =
          await _readBaseSettings?.call() ??
          const WatchSettings(
            autoPauseEnabled: false,
            autoPauseDelaySeconds: 5,
          );
      await _transport.publishSettings(
        WatchSettings(
          autoPauseEnabled: base.autoPauseEnabled,
          autoPauseDelaySeconds: base.autoPauseDelaySeconds,
          maxHr: maxHr,
          restingHr: restingHr,
          directUploadUrl: normalizedUrl,
          directUploadApiKey: normalizedKey,
          passiveHealthEnabled: nextPassive,
        ),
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
    final fetch = _fetchServerHrZones;
    if (fetch == null || _isSyncingServerHrZones || _isSaving) {
      return false;
    }

    _isSyncingServerHrZones = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      final zones = await fetch();
      if (isDisposed) {
        return false;
      }
      if (zones == null) {
        _errorMessage = 'No athlete HR settings found on server.';
        return false;
      }
      final validationError = _validateSettings(
        maxHr: zones.maxHr,
        restingHr: zones.restingHr,
        directUploadUrl: _directUploadUrl,
      );
      if (validationError != null) {
        _errorMessage = validationError;
        return false;
      }
      await _persistAndPublishHrZones(
        maxHr: zones.maxHr,
        restingHr: zones.restingHr,
      );
      if (isDisposed) {
        return true;
      }
      _maxHr = zones.maxHr;
      _restingHr = zones.restingHr;
      _statusMessage = 'HR zones synced from server and sent to watch.';
      return true;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not sync HR zones from server.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isSyncingServerHrZones = false;
        notify();
      }
    }
  }

  Future<void> _autoPopulateHrZonesFromServer() async {
    try {
      final zones = await _fetchServerHrZones?.call();
      if (isDisposed || zones == null) {
        return;
      }
      final validationError = _validateSettings(
        maxHr: zones.maxHr,
        restingHr: zones.restingHr,
        directUploadUrl: _directUploadUrl,
      );
      if (validationError != null) {
        return;
      }
      await _persistAndPublishHrZones(
        maxHr: zones.maxHr,
        restingHr: zones.restingHr,
      );
      if (isDisposed) {
        return;
      }
      _maxHr = zones.maxHr;
      _restingHr = zones.restingHr;
      _statusMessage = 'HR zones synced from server and sent to watch.';
    } catch (_) {
      // Best-effort on load (guest mode, offline, or unconfigured server).
    }
  }

  Future<void> _persistAndPublishHrZones({
    required int maxHr,
    required int restingHr,
  }) async {
    await _settingsRepository.saveSettings(
      maxHr: maxHr,
      restingHr: restingHr,
      directUploadUrl: _directUploadUrl,
      directUploadApiKey: _directUploadApiKey,
      passiveHealthEnabled: _passiveHealthEnabled,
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
        directUploadUrl: _directUploadUrl,
        directUploadApiKey: _directUploadApiKey,
        passiveHealthEnabled: _passiveHealthEnabled,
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
      final routeName = _routeNameFor(record);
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

  String? _validateSettings({
    required int? maxHr,
    required int? restingHr,
    required String? directUploadUrl,
  }) {
    if (maxHr != null && (maxHr < 80 || maxHr > 250)) {
      return 'Max HR must be between 80 and 250 bpm.';
    }
    if (restingHr != null && (restingHr < 25 || restingHr > 150)) {
      return 'Resting HR must be between 25 and 150 bpm.';
    }
    if (maxHr != null && restingHr != null && restingHr >= maxHr) {
      return 'Resting HR must be lower than Max HR.';
    }
    final trimmedUrl = directUploadUrl?.trim() ?? '';
    if (trimmedUrl.isNotEmpty) {
      final parsed = Uri.tryParse(trimmedUrl);
      final validScheme =
          parsed != null &&
          (parsed.scheme == 'http' || parsed.scheme == 'https') &&
          parsed.host.isNotEmpty;
      if (!validScheme) {
        return 'Direct upload URL must start with http:// or https://.';
      }
    }
    return null;
  }

  String? _normalizeOptionalText(String? value) {
    final trimmed = value?.trim();
    return trimmed != null && trimmed.isNotEmpty ? trimmed : null;
  }

  String _routeNameFor(LocalActivityRecord record) {
    final date = record.startedAt.toLocal();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final km = (record.distanceMeters / 1000).toStringAsFixed(1);
    final sport = record.activityType.apiValue;
    final label = '${sport[0].toUpperCase()}${sport.substring(1)}';
    return '$label ${date.year}-$month-$day ($km km)';
  }

  void _handleTransportEvent(WatchTransportEvent event) {
    if (event.type == WatchTransportEventType.linkStatusChanged &&
        event.linkStatus != null) {
      _linkStatus = event.linkStatus!;
      notify();
    }
  }

  @override
  void dispose() {
    unawaited(_eventSubscription?.cancel());
    _eventSubscription = null;
    super.dispose();
  }
}

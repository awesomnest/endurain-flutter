import 'dart:convert';

import 'package:endurain/core/auth/secure_storage_service.dart';
import 'package:endurain/core/services/app_preferences_store.dart';

/// Persisted companion-watch preferences edited on `WatchSettingsScreen`.
///
/// Non-secret fields (`maxHr`, `restingHr`, `directUploadUrl`, and the set of
/// pushed route ids) live in [AppPreferencesStore]; the `activities:upload`
/// API key lives in [SecureStorageService].
class WatchCompanionPreferences {
  const WatchCompanionPreferences({
    this.maxHr,
    this.restingHr,
    this.directUploadUrl,
    this.directUploadApiKey,
    this.passiveHealthEnabled = true,
    this.pushedRouteIds = const <String>{},
  });

  final int? maxHr;
  final int? restingHr;
  final String? directUploadUrl;
  final String? directUploadApiKey;
  final bool passiveHealthEnabled;
  final Set<String> pushedRouteIds;

  /// Validates HR thresholds and optional Home-LAN direct upload URL scheme.
  static String? validateSettings({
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
}

/// Persists HR zone thresholds, optional Home-LAN direct upload credentials,
/// 24/7 passive health toggle, and pushed watch routes.
class WatchSettingsRepository {
  WatchSettingsRepository({
    required AppPreferencesStore preferences,
    required SecureStorageService secureStorage,
  }) : _preferences = preferences,
       _secureStorage = secureStorage;

  static const String _maxHrKey = 'endurain.watch.max_hr';
  static const String _restingHrKey = 'endurain.watch.resting_hr';
  static const String _directUploadUrlKey = 'endurain.watch.direct_upload_url';
  static const String _directUploadApiKeyKey =
      'endurain.watch.direct_upload_api_key';
  static const String _passiveHealthEnabledKey =
      'endurain.watch.passive_health_enabled';
  static const String _pushedRouteIdsKey = 'endurain.watch.pushed_route_ids';

  final AppPreferencesStore _preferences;
  final SecureStorageService _secureStorage;

  Future<WatchCompanionPreferences> load() async {
    final maxHrRaw = await _preferences.read(key: _maxHrKey);
    final restingHrRaw = await _preferences.read(key: _restingHrKey);
    final url = await _preferences.read(key: _directUploadUrlKey);
    final apiKey = await _secureStorage.read(key: _directUploadApiKeyKey);
    final passiveRaw = await _preferences.read(key: _passiveHealthEnabledKey);
    final pushedRaw = await _preferences.read(key: _pushedRouteIdsKey);

    final maxHr = int.tryParse(maxHrRaw ?? '');
    final restingHr = int.tryParse(restingHrRaw ?? '');
    final passiveEnabled = passiveRaw == null ? true : passiveRaw != 'false';
    return WatchCompanionPreferences(
      maxHr: maxHr != null && maxHr > 0 ? maxHr : null,
      restingHr: restingHr != null && restingHr > 0 ? restingHr : null,
      directUploadUrl: url != null && url.trim().isNotEmpty ? url.trim() : null,
      directUploadApiKey: apiKey != null && apiKey.trim().isNotEmpty
          ? apiKey.trim()
          : null,
      passiveHealthEnabled: passiveEnabled,
      pushedRouteIds: _decodeRouteIds(pushedRaw),
    );
  }

  Future<void> saveSettings({
    int? maxHr,
    int? restingHr,
    String? directUploadUrl,
    String? directUploadApiKey,
    bool passiveHealthEnabled = true,
  }) async {
    await _preferences.writeOrDelete(key: _maxHrKey, value: maxHr?.toString());
    await _preferences.writeOrDelete(
      key: _restingHrKey,
      value: restingHr?.toString(),
    );
    await _preferences.write(
      key: _passiveHealthEnabledKey,
      value: passiveHealthEnabled ? 'true' : 'false',
    );
    final trimmedUrl = directUploadUrl?.trim();
    await _preferences.writeOrDelete(
      key: _directUploadUrlKey,
      value: trimmedUrl != null && trimmedUrl.isNotEmpty ? trimmedUrl : null,
    );
    final trimmedKey = directUploadApiKey?.trim();
    if (trimmedKey != null && trimmedKey.isNotEmpty) {
      await _secureStorage.write(
        key: _directUploadApiKeyKey,
        value: trimmedKey,
      );
    } else {
      await _secureStorage.delete(key: _directUploadApiKeyKey);
    }
  }

  Future<void> savePushedRouteIds(Set<String> routeIds) async {
    final sorted = routeIds.toList()..sort();
    await _preferences.write(
      key: _pushedRouteIdsKey,
      value: jsonEncode(sorted),
    );
  }

  static Set<String> _decodeRouteIds(String? raw) {
    if (raw == null || raw.isEmpty) {
      return <String>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return <String>{};
      }
      return <String>{
        for (final item in decoded)
          if (item is String) item,
      };
    } on FormatException {
      return <String>{};
    }
  }
}

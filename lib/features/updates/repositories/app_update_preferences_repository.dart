import 'package:endurain/core/services/app_preferences_store.dart';

/// Persists in-app update check timestamps and dismissed release tags.
class AppUpdatePreferencesRepository {
  const AppUpdatePreferencesRepository({
    required AppPreferencesStore preferences,
  }) : _preferences = preferences;

  static const String _lastCheckedMsKey = 'app_update_last_checked_ms';
  static const String _dismissedTagKey = 'app_update_dismissed_tag';

  final AppPreferencesStore _preferences;

  /// Returns the timestamp of the last successful release check, if any.
  Future<DateTime?> readLastCheckedAt() async {
    final raw = await _preferences.read(key: _lastCheckedMsKey);
    if (raw == null) {
      return null;
    }
    final millis = int.tryParse(raw);
    if (millis == null) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  /// Persists the timestamp of the most recent release check.
  Future<void> writeLastCheckedAt(DateTime timestamp) {
    return _preferences.write(
      key: _lastCheckedMsKey,
      value: timestamp.millisecondsSinceEpoch.toString(),
    );
  }

  /// Returns the release tag whose update banner the user dismissed, if any.
  Future<String?> readDismissedTag() {
    return _preferences.read(key: _dismissedTagKey);
  }

  /// Persists [tag] so the home update banner stays dismissed for that release.
  Future<void> writeDismissedTag(String tag) {
    return _preferences.write(key: _dismissedTagKey, value: tag);
  }
}

import 'package:endurain/core/services/app_preferences_store.dart';
import 'package:material_ui/material_ui.dart';

/// Persists the user's selected app appearance ([ThemeMode]) in
/// [AppPreferencesStore].
///
/// A missing or unrecognized value defaults to [ThemeMode.system].
class ThemeSettingsRepository {
  const ThemeSettingsRepository({required this._preferences});

  static const _themeModeKey = 'app_theme_mode';

  final AppPreferencesStore _preferences;

  /// Reads the persisted [ThemeMode], defaulting to [ThemeMode.system].
  Future<ThemeMode> getThemeMode() async {
    final stored = await _preferences.read(key: _themeModeKey);
    return switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  /// Persists [mode], or removes the stored override for [ThemeMode.system].
  Future<void> setThemeMode(ThemeMode mode) {
    final value = switch (mode) {
      ThemeMode.system => null,
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
    };
    return _preferences.writeOrDelete(key: _themeModeKey, value: value);
  }
}

import 'package:endurain/features/settings/repositories/theme_settings_repository.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:material_ui/material_ui.dart';

/// App-wide selected [ThemeMode] (System, Light, or Dark).
///
/// Owned by the composition root so the root `App` can listen and rebuild
/// the app's Material and Cupertino themes immediately when the user switches
/// appearance in Settings.
class ThemeModeController extends SafeNotifier {
  ThemeModeController({required this._repository});

  final ThemeSettingsRepository _repository;

  ThemeMode _themeMode = ThemeMode.system;

  /// The active [ThemeMode], defaulting to [ThemeMode.system].
  ThemeMode get themeMode => _themeMode;

  /// Loads the persisted theme mode once at startup. On any read error the app
  /// silently falls back to [ThemeMode.system].
  Future<void> load() async {
    try {
      _themeMode = await _repository.getThemeMode();
    } catch (_) {
      _themeMode = ThemeMode.system;
    }
    notify();
  }

  /// Selects [mode], notifies listeners immediately, then persists the choice.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) {
      return;
    }
    _themeMode = mode;
    notify();
    await _repository.setThemeMode(mode);
  }
}

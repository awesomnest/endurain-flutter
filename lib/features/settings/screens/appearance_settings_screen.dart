import 'dart:async';

import 'package:endurain/features/settings/controllers/theme_mode_controller.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:material_ui/material_ui.dart';

/// User-facing label for a [ThemeMode] choice.
String themeModeDisplayName(ThemeMode mode) {
  return switch (mode) {
    ThemeMode.system => 'System',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };
}

/// Lets the user choose between System, Light, and Dark appearance.
///
/// Mirrors `UnitsSettingsScreen` and `LanguageSettingsScreen`: selections apply
/// immediately through the app-lifetime [ThemeModeController].
class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key, required this.controller});

  /// The app-lifetime theme preference this screen edits.
  final ThemeModeController controller;

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Appearance',
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final selected = controller.themeMode;
          return ListView(
            padding: readableContentPadding(context),
            children: [
              AdaptiveListSection(
                children: [
                  AdaptiveSelectableListTile(
                    title: themeModeDisplayName(ThemeMode.system),
                    subtitle: 'Follow device theme',
                    selected: selected == ThemeMode.system,
                    onTap: () =>
                        unawaited(controller.setThemeMode(ThemeMode.system)),
                  ),
                  AdaptiveSelectableListTile(
                    title: themeModeDisplayName(ThemeMode.light),
                    subtitle: 'Bright canvas with Midnight Navy chrome',
                    selected: selected == ThemeMode.light,
                    onTap: () =>
                        unawaited(controller.setThemeMode(ThemeMode.light)),
                  ),
                  AdaptiveSelectableListTile(
                    title: themeModeDisplayName(ThemeMode.dark),
                    subtitle: 'Midnight Navy dark mode with Maillot Jaune',
                    selected: selected == ThemeMode.dark,
                    onTap: () =>
                        unawaited(controller.setThemeMode(ThemeMode.dark)),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

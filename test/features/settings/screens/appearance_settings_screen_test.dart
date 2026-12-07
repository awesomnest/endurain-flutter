import 'package:endurain/features/settings/controllers/theme_mode_controller.dart';
import 'package:endurain/features/settings/repositories/theme_settings_repository.dart';
import 'package:endurain/features/settings/screens/appearance_settings_screen.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/tadej_brand_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_preferences_store.dart';

void main() {
  group('ThemeSettingsRepository & ThemeModeController', () {
    test(
      'defaults to ThemeMode.system and persists light/dark overrides',
      () async {
        final prefs = FakePreferencesStore();
        final repo = ThemeSettingsRepository(preferences: prefs);
        final controller = ThemeModeController(repository: repo);
        addTearDown(controller.dispose);

        await controller.load();
        expect(controller.themeMode, ThemeMode.system);

        await controller.setThemeMode(ThemeMode.dark);
        expect(controller.themeMode, ThemeMode.dark);
        expect(await repo.getThemeMode(), ThemeMode.dark);

        await controller.setThemeMode(ThemeMode.light);
        expect(controller.themeMode, ThemeMode.light);
        expect(await repo.getThemeMode(), ThemeMode.light);

        await controller.setThemeMode(ThemeMode.system);
        expect(controller.themeMode, ThemeMode.system);
        expect(await repo.getThemeMode(), ThemeMode.system);
      },
    );
  });

  group('AppearanceSettingsScreen', () {
    testWidgets('lets the user switch between System, Light, and Dark', (
      tester,
    ) async {
      final prefs = FakePreferencesStore();
      final controller = ThemeModeController(
        repository: ThemeSettingsRepository(preferences: prefs),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => AdaptiveApp(
            title: 'tadej',
            themeMode: controller.themeMode,
            home: AppearanceSettingsScreen(controller: controller),
          ),
        ),
      );

      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(controller.themeMode, ThemeMode.dark);

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(controller.themeMode, ThemeMode.light);
    });
  });

  group('TadejBrandLogo', () {
    testWidgets('renders mark and wordmark adapting to light and dark themes', (
      tester,
    ) async {
      await tester.pumpWidget(
        const AdaptiveApp(
          title: 'tadej',
          themeMode: ThemeMode.dark,
          home: Scaffold(body: Center(child: TadejBrandLogo())),
        ),
      );

      expect(find.text('tadej'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      final darkImage = tester.widget<Image>(find.byType(Image));
      expect(
        (darkImage.image as AssetImage).assetName,
        'assets/logo/brand_logo_dark_theme.png',
      );

      await tester.pumpWidget(
        const AdaptiveApp(
          title: 'tadej',
          themeMode: ThemeMode.light,
          home: Scaffold(body: Center(child: TadejBrandLogo())),
        ),
      );
      await tester.pumpAndSettle();

      final lightImage = tester.widget<Image>(find.byType(Image));
      expect(
        (lightImage.image as AssetImage).assetName,
        'assets/logo/brand_logo_light_theme.png',
      );
    });
  });
}

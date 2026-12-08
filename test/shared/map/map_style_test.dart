import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/services/map_settings_repository.dart';
import 'package:endurain/shared/map/map_style.dart';
import 'package:endurain/shared/map/map_tile_layer.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_preferences_store.dart';

void main() {
  group('MapStylePreference & resolveMapTileSource', () {
    test('fromStorageValue parses all values and defaults to auto', () {
      expect(
        MapStylePreference.fromStorageValue('auto'),
        MapStylePreference.auto,
      );
      expect(
        MapStylePreference.fromStorageValue('dark'),
        MapStylePreference.dark,
      );
      expect(
        MapStylePreference.fromStorageValue('light'),
        MapStylePreference.light,
      );
      expect(
        MapStylePreference.fromStorageValue('standard'),
        MapStylePreference.standard,
      );
      expect(
        MapStylePreference.fromStorageValue(null),
        MapStylePreference.auto,
      );
      expect(
        MapStylePreference.fromStorageValue('unknown'),
        MapStylePreference.auto,
      );
    });

    test('resolves CartoDB Dark/Light and configured Standard URLs', () {
      final dark = resolveMapTileSource(
        preference: MapStylePreference.dark,
        brightness: Brightness.light,
        standardTileServerUrl: MapConstants.defaultTileServerUrl,
        resolveStandardAttribution: resolveTileAttribution,
      );
      expect(dark.urlTemplate, cartoDarkTileUrl);
      expect(dark.attribution, cartoAttributionText);

      final light = resolveMapTileSource(
        preference: MapStylePreference.light,
        brightness: Brightness.dark,
        standardTileServerUrl: MapConstants.defaultTileServerUrl,
        resolveStandardAttribution: resolveTileAttribution,
      );
      expect(light.urlTemplate, cartoLightTileUrl);
      expect(light.attribution, cartoAttributionText);

      final autoDark = resolveMapTileSource(
        preference: MapStylePreference.auto,
        brightness: Brightness.dark,
        standardTileServerUrl: MapConstants.defaultTileServerUrl,
        resolveStandardAttribution: resolveTileAttribution,
      );
      expect(autoDark.urlTemplate, cartoDarkTileUrl);

      final autoLight = resolveMapTileSource(
        preference: MapStylePreference.auto,
        brightness: Brightness.light,
        standardTileServerUrl: MapConstants.defaultTileServerUrl,
        resolveStandardAttribution: resolveTileAttribution,
      );
      expect(autoLight.urlTemplate, cartoLightTileUrl);

      final standard = resolveMapTileSource(
        preference: MapStylePreference.standard,
        brightness: Brightness.dark,
        standardTileServerUrl: 'https://tiles.example/{z}/{x}/{y}.png',
        standardAttribution: 'Custom Credit',
        resolveStandardAttribution: resolveTileAttribution,
      );
      expect(standard.urlTemplate, 'https://tiles.example/{z}/{x}/{y}.png');
      expect(standard.attribution, 'Custom Credit');
      expect(standard.isOpenStreetMap, isFalse);
    });

    test('resolveMapIsDark honors explicit styles and theme brightness', () {
      expect(resolveMapIsDark(MapStylePreference.dark, Brightness.light), isTrue);
      expect(resolveMapIsDark(MapStylePreference.light, Brightness.dark), isFalse);
      expect(resolveMapIsDark(MapStylePreference.auto, Brightness.dark), isTrue);
      expect(resolveMapIsDark(MapStylePreference.auto, Brightness.light), isFalse);
      expect(
        resolveMapIsDark(MapStylePreference.standard, Brightness.dark),
        isTrue,
      );
    });

    test('MapSettingsRepository persists and caches MapStylePreference', () async {
      final prefs = FakePreferencesStore();
      final changes = TileServerUrlChanges();
      addTearDown(changes.dispose);
      final repo = MapSettingsRepository(preferences: prefs, changes: changes);
      var notifications = 0;
      changes.addListener(() => notifications++);

      expect(repo.cachedMapStyle, MapStylePreference.auto);
      expect(await repo.getMapStyle(), MapStylePreference.auto);

      await repo.setMapStyle(MapStylePreference.dark);
      expect(repo.cachedMapStyle, MapStylePreference.dark);
      expect(await repo.getMapStyle(), MapStylePreference.dark);
      expect(notifications, 1);

      final freshRepo = MapSettingsRepository(preferences: prefs);
      expect(await freshRepo.getMapStyle(), MapStylePreference.dark);
      expect(freshRepo.cachedMapStyle, MapStylePreference.dark);
    });

    testWidgets('buildMapTileLayers uses resolved CartoDB dark tile layer', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(0, 0),
                initialZoom: 3,
              ),
              children: buildMapTileLayers(
                tileServerUrl: MapConstants.defaultTileServerUrl,
                brightness: Brightness.dark,
                mapStyle: MapStylePreference.auto,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(tileLayer.urlTemplate, cartoDarkTileUrl);
      expect(find.byTooltip(cartoAttributionText), findsOneWidget);
    });
  });
}

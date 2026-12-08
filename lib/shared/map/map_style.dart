import 'package:endurain/core/constants/map_constants.dart';
import 'package:material_ui/material_ui.dart';

/// CartoDB Dark Matter raster tiles (retina `@2x`) for dark maps.
const String cartoDarkTileUrl =
    'https://a.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}@2x.png';

/// CartoDB Positron raster tiles (retina `@2x`) for light maps.
const String cartoLightTileUrl =
    'https://a.basemaps.cartocdn.com/light_all/{z}/{x}/{y}@2x.png';

/// Attribution required by CartoDB / OpenStreetMap basemaps.
const String cartoAttributionText = '© OpenStreetMap contributors © CARTO';

/// User-selected map basemap style across live maps, routes, and heatmaps.
enum MapStylePreference {
  auto('auto', 'Auto', 'Auto'),
  dark('dark', 'Dark', 'Dark'),
  light('light', 'Light', 'Light'),
  standard('standard', 'Standard', 'OSM');

  const MapStylePreference(this.storageValue, this.label, this.compactLabel);

  /// Stable identifier persisted in application preferences.
  final String storageValue;

  /// Full label shown in settings screens.
  final String label;

  /// Compact label shown in dense map toolbars (e.g. heatmap controls).
  final String compactLabel;

  /// Parses a stored preference string, falling back to [auto].
  static MapStylePreference fromStorageValue(String? value) {
    for (final style in MapStylePreference.values) {
      if (style.storageValue == value) {
        return style;
      }
    }
    return MapStylePreference.auto;
  }
}

/// Resolved raster tile URL and attribution credit for a [MapStylePreference].
@immutable
class ResolvedMapTileSource {
  const ResolvedMapTileSource({
    required this.urlTemplate,
    required this.attribution,
    required this.isOpenStreetMap,
  });

  final String urlTemplate;
  final String attribution;
  final bool isOpenStreetMap;
}

/// Returns whether a map using [preference] renders on a dark basemap under
/// the active theme [brightness].
bool resolveMapIsDark(MapStylePreference preference, Brightness brightness) {
  return switch (preference) {
    MapStylePreference.dark => true,
    MapStylePreference.light => false,
    MapStylePreference.auto ||
    MapStylePreference.standard => brightness == Brightness.dark,
  };
}

/// Resolves the effective raster tile URL and attribution credit for
/// [preference] and [brightness].
///
/// When [preference] is [MapStylePreference.auto] and [brightness] is omitted
/// (for legacy callers that do not pass theme brightness), falls back to the
/// configured [standardTileServerUrl] and [standardAttribution] to preserve
/// backwards compatibility.
ResolvedMapTileSource resolveMapTileSource({
  required MapStylePreference preference,
  required Brightness? brightness,
  required String standardTileServerUrl,
  String? standardAttribution,
  required String Function({
    required String tileServerUrl,
    String? attribution,
  })
  resolveStandardAttribution,
}) {
  final effectiveStyle = switch (preference) {
    MapStylePreference.auto when brightness == Brightness.dark =>
      MapStylePreference.dark,
    MapStylePreference.auto when brightness == Brightness.light =>
      MapStylePreference.light,
    MapStylePreference.auto => MapStylePreference.standard,
    _ => preference,
  };

  switch (effectiveStyle) {
    case MapStylePreference.dark:
      return const ResolvedMapTileSource(
        urlTemplate: cartoDarkTileUrl,
        attribution: cartoAttributionText,
        isOpenStreetMap: true,
      );
    case MapStylePreference.light:
      return const ResolvedMapTileSource(
        urlTemplate: cartoLightTileUrl,
        attribution: cartoAttributionText,
        isOpenStreetMap: true,
      );
    case MapStylePreference.standard:
    case MapStylePreference.auto:
      final credit = resolveStandardAttribution(
        tileServerUrl: standardTileServerUrl,
        attribution: standardAttribution,
      );
      return ResolvedMapTileSource(
        urlTemplate: standardTileServerUrl,
        attribution: credit,
        isOpenStreetMap: credit == MapAttributionConstants.openStreetMapText,
      );
  }
}

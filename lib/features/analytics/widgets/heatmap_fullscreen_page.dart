import 'dart:math' as math;

import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/heatmap_intensity_builder.dart';
import 'package:endurain/features/analytics/widgets/heatmap_controls_widget.dart';
import 'package:endurain/shared/map/map_style.dart';
import 'package:endurain/shared/map/map_tile_layer.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen interactive Activity Heatmap modal with zoom, recenter,
/// Heat/Sport mode switching, basemap style selector, and legend.
class HeatmapFullscreenPage extends StatefulWidget {
  const HeatmapFullscreenPage({
    super.key,
    required this.title,
    required this.tracks,
    required this.validTracks,
    required this.tileServerUrl,
    required this.tileAttribution,
    required this.urlLauncher,
    required this.initialColorMode,
    required this.initialMapStyle,
    required this.onColorModeChanged,
    required this.onMapStyleChanged,
  });

  final String title;
  final List<HeatmapTrack> tracks;
  final List<DecodedHeatmapTrack> validTracks;
  final String tileServerUrl;
  final String? tileAttribution;
  final UrlLauncherService urlLauncher;
  final HeatmapColorMode initialColorMode;
  final MapStylePreference initialMapStyle;
  final ValueChanged<HeatmapColorMode> onColorModeChanged;
  final ValueChanged<MapStylePreference> onMapStyleChanged;

  @override
  State<HeatmapFullscreenPage> createState() => _HeatmapFullscreenPageState();
}

class _HeatmapFullscreenPageState extends State<HeatmapFullscreenPage> {
  final MapController _mapController = MapController();
  late HeatmapColorMode _colorMode;
  late MapStylePreference _mapStyle;

  @override
  void initState() {
    super.initState();
    _colorMode = widget.initialColorMode;
    _mapStyle = widget.initialMapStyle;
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    final next = (camera.zoom + delta).clamp(
      MapConstants.minZoom,
      MapConstants.maxZoom,
    );
    _mapController.move(camera.center, next);
  }

  void _recenter() {
    final fit = buildHeatmapCameraFit(widget.tracks, padding: 48);
    if (fit != null) {
      _mapController.fitCamera(fit);
    } else if (widget.tracks.isNotEmpty) {
      _mapController.move(
        LatLng(widget.tracks.first.minLat, widget.tracks.first.minLon),
        MapConstants.defaultZoom,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final brightness = Theme.of(context).brightness;
    final isDark = resolveMapIsDark(_mapStyle, brightness);
    final polylines = _colorMode == HeatmapColorMode.heat
        ? HeatmapIntensityBuilder.buildHeatPolylines(
            widget.validTracks,
            isDark: isDark,
          )
        : HeatmapIntensityBuilder.buildSportPolylines(
            widget.validTracks,
            brand: brand,
            isDark: isDark,
          );

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: UIConstants.paddingMedium,
              vertical: UIConstants.paddingCompact,
            ),
            child: HeatmapControlsWidget(
              selectedDatePreset: HeatmapDatePreset.all,
              colorMode: _colorMode,
              onColorModeChanged: (mode) {
                setState(() => _colorMode = mode);
                widget.onColorModeChanged(mode);
              },
              mapStyle: _mapStyle,
              onMapStyleChanged: (style) {
                setState(() => _mapStyle = style);
                widget.onMapStyleChanged(style);
              },
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: buildHeatmapOptions(widget.tracks, padding: 48),
                  children: [
                    ...buildMapTileLayers(
                      tileServerUrl: widget.tileServerUrl,
                      attribution: widget.tileAttribution,
                      urlLauncher: widget.urlLauncher,
                      brightness: brightness,
                      mapStyle: _mapStyle,
                    ),
                    if (polylines.isNotEmpty)
                      PolylineLayer(polylines: polylines),
                  ],
                ),
                Positioned(
                  right: UIConstants.paddingStandard,
                  bottom: UIConstants.paddingLarge,
                  child: SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HeatmapMapActionButton(
                          icon: Icons.add_rounded,
                          tooltip: 'Zoom in',
                          onPressed: () => _zoomBy(1),
                        ),
                        const SizedBox(height: UIConstants.paddingCompact),
                        HeatmapMapActionButton(
                          icon: Icons.remove_rounded,
                          tooltip: 'Zoom out',
                          onPressed: () => _zoomBy(-1),
                        ),
                        const SizedBox(height: UIConstants.paddingCompact),
                        HeatmapMapActionButton(
                          icon: Icons.my_location_rounded,
                          tooltip: 'Recenter heatmap',
                          onPressed: _recenter,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(UIConstants.paddingMedium),
              child: HeatmapLegendBar(colorMode: _colorMode, isDark: isDark),
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating icon button overlaid on the inline and full-screen heatmap.
class HeatmapMapActionButton extends StatelessWidget {
  const HeatmapMapActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return Material(
      color: theme.cardColor.withValues(alpha: 0.94),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: brand.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onPressed,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 20, color: theme.colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

/// Computes a [CameraFit] bounding all [tracks], or null if zero-area.
CameraFit? buildHeatmapCameraFit(
  List<HeatmapTrack> tracks, {
  required double padding,
}) {
  if (tracks.isEmpty) return null;
  var minLat = tracks.first.minLat;
  var maxLat = tracks.first.maxLat;
  var minLon = tracks.first.minLon;
  var maxLon = tracks.first.maxLon;
  for (final track in tracks.skip(1)) {
    minLat = math.min(minLat, track.minLat);
    maxLat = math.max(maxLat, track.maxLat);
    minLon = math.min(minLon, track.minLon);
    maxLon = math.max(maxLon, track.maxLon);
  }
  final hasArea =
      (maxLat - minLat).abs() > 1e-5 || (maxLon - minLon).abs() > 1e-5;
  if (!hasArea) return null;
  return CameraFit.bounds(
    bounds: LatLngBounds(LatLng(minLat, minLon), LatLng(maxLat, maxLon)),
    padding: EdgeInsets.all(padding),
  );
}

/// Builds [MapOptions] framing [tracks] cleanly with [padding].
MapOptions buildHeatmapOptions(
  List<HeatmapTrack> tracks, {
  double padding = UIConstants.paddingLarge,
}) {
  final fit = buildHeatmapCameraFit(tracks, padding: padding);
  if (fit == null) {
    return MapOptions(
      initialCenter: LatLng(tracks.first.minLat, tracks.first.minLon),
      initialZoom: MapConstants.defaultZoom,
      minZoom: MapConstants.minZoom,
      maxZoom: MapConstants.maxZoom,
    );
  }
  return MapOptions(
    initialCameraFit: fit,
    minZoom: MapConstants.minZoom,
    maxZoom: MapConstants.maxZoom,
  );
}

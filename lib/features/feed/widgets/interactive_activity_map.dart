import 'dart:async';
import 'dart:math' as math;

import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/map_settings_repository.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/shared/map/map_style.dart';
import 'package:endurain/shared/map/map_tile_layer.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive route map backed by `flutter_map` and [buildMapTileLayers].
///
/// Honors custom tile-server and map-style settings from
/// [mapSettingsRepository], renders the route polyline with Start (green) and
/// Finish (Maglia Rosa pink) markers, auto-fits bounds, and offers **Recenter**
/// and **Full-Screen Map** actions.
class InteractiveActivityMap extends StatefulWidget {
  const InteractiveActivityMap({
    super.key,
    required this.points,
    this.title,
    this.height = 240,
    this.mapSettingsRepository,
    this.urlLauncher = const UrlLauncherService(),
    this.tileServerUrlOverride,
    this.tileAttributionOverride,
    this.mapStyleOverride,
  });

  final List<LatLng> points;
  final String? title;
  final double height;
  final MapSettingsRepository? mapSettingsRepository;
  final UrlLauncherService urlLauncher;
  final String? tileServerUrlOverride;
  final String? tileAttributionOverride;
  final MapStylePreference? mapStyleOverride;

  @override
  State<InteractiveActivityMap> createState() => _InteractiveActivityMapState();
}

class _InteractiveActivityMapState extends State<InteractiveActivityMap> {
  final MapController _mapController = MapController();
  late String _tileServerUrl;
  String? _tileAttribution;
  late MapStylePreference _mapStyle;

  @override
  void initState() {
    super.initState();
    _tileServerUrl =
        widget.tileServerUrlOverride ?? MapConstants.defaultTileServerUrl;
    _tileAttribution = widget.tileAttributionOverride;
    _mapStyle =
        widget.mapStyleOverride ??
        widget.mapSettingsRepository?.cachedMapStyle ??
        MapStylePreference.auto;
    widget.mapSettingsRepository?.changes?.addListener(_loadTileSettings);
    if (widget.mapSettingsRepository != null) {
      unawaited(_loadTileSettings());
    }
  }

  @override
  void didUpdateWidget(covariant InteractiveActivityMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mapStyleOverride != null &&
        widget.mapStyleOverride != oldWidget.mapStyleOverride) {
      _mapStyle = widget.mapStyleOverride!;
    }
    if (oldWidget.mapSettingsRepository != widget.mapSettingsRepository) {
      oldWidget.mapSettingsRepository?.changes?.removeListener(
        _loadTileSettings,
      );
      widget.mapSettingsRepository?.changes?.addListener(_loadTileSettings);
      if (widget.mapSettingsRepository != null) {
        unawaited(_loadTileSettings());
      }
    }
  }

  @override
  void dispose() {
    widget.mapSettingsRepository?.changes?.removeListener(_loadTileSettings);
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadTileSettings() async {
    final repo = widget.mapSettingsRepository;
    if (repo == null) {
      return;
    }
    try {
      final url = widget.tileServerUrlOverride ?? await repo.getTileServerUrl();
      final attribution =
          widget.tileAttributionOverride ?? await repo.getTileAttribution();
      final style = widget.mapStyleOverride ?? await repo.getMapStyle();
      if (!mounted) {
        return;
      }
      setState(() {
        _tileServerUrl = url;
        _tileAttribution = attribution;
        _mapStyle = style;
      });
    } catch (_) {
      // Keep current tile settings if repository read fails.
    }
  }

  void _recenter() {
    if (widget.points.isEmpty) {
      return;
    }
    final fit = _buildCameraFit(widget.points, padding: 28);
    if (fit != null) {
      _mapController.fitCamera(fit);
    } else {
      _mapController.move(widget.points.first, MapConstants.defaultZoom);
    }
  }

  void _openFullScreen() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullScreenActivityMapPage(
          points: widget.points,
          title: widget.title ?? 'Activity Map',
          tileServerUrl: _tileServerUrl,
          tileAttribution: _tileAttribution,
          mapStyle: _mapStyle,
          urlLauncher: widget.urlLauncher,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return const SizedBox.shrink();
    }
    final brand = BrandColors.of(context);
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        border: Border.all(color: brand.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          _RouteFlutterMap(
            controller: _mapController,
            points: widget.points,
            tileServerUrl: _tileServerUrl,
            tileAttribution: _tileAttribution,
            mapStyle: _mapStyle,
            urlLauncher: widget.urlLauncher,
            padding: 28,
          ),
          Positioned(
            top: UIConstants.paddingCompact,
            right: UIConstants.paddingCompact,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapControlButton(
                  icon: Icons.my_location_rounded,
                  tooltip: 'Recenter route',
                  onPressed: _recenter,
                ),
                const SizedBox(height: UIConstants.paddingCompact),
                _MapControlButton(
                  icon: Icons.open_in_full_rounded,
                  tooltip: 'Full-screen map',
                  onPressed: _openFullScreen,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenActivityMapPage extends StatefulWidget {
  const _FullScreenActivityMapPage({
    required this.points,
    required this.title,
    required this.tileServerUrl,
    required this.tileAttribution,
    required this.mapStyle,
    required this.urlLauncher,
  });

  final List<LatLng> points;
  final String title;
  final String tileServerUrl;
  final String? tileAttribution;
  final MapStylePreference mapStyle;
  final UrlLauncherService urlLauncher;

  @override
  State<_FullScreenActivityMapPage> createState() =>
      _FullScreenActivityMapPageState();
}

class _FullScreenActivityMapPageState
    extends State<_FullScreenActivityMapPage> {
  final MapController _mapController = MapController();

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _recenter() {
    final fit = _buildCameraFit(widget.points, padding: 48);
    if (fit != null) {
      _mapController.fitCamera(fit);
    } else if (widget.points.isNotEmpty) {
      _mapController.move(widget.points.first, MapConstants.defaultZoom);
    }
  }

  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    final nextZoom = (camera.zoom + delta).clamp(
      MapConstants.minZoom,
      MapConstants.maxZoom,
    );
    _mapController.move(camera.center, nextZoom);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          _RouteFlutterMap(
            controller: _mapController,
            points: widget.points,
            tileServerUrl: widget.tileServerUrl,
            tileAttribution: widget.tileAttribution,
            mapStyle: widget.mapStyle,
            urlLauncher: widget.urlLauncher,
            padding: 48,
          ),
          Positioned(
            right: UIConstants.paddingStandard,
            bottom: UIConstants.paddingLarge,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MapControlButton(
                    icon: Icons.add_rounded,
                    tooltip: 'Zoom in',
                    onPressed: () => _zoomBy(1),
                  ),
                  const SizedBox(height: UIConstants.paddingCompact),
                  _MapControlButton(
                    icon: Icons.remove_rounded,
                    tooltip: 'Zoom out',
                    onPressed: () => _zoomBy(-1),
                  ),
                  const SizedBox(height: UIConstants.paddingCompact),
                  _MapControlButton(
                    icon: Icons.my_location_rounded,
                    tooltip: 'Recenter route',
                    onPressed: _recenter,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteFlutterMap extends StatelessWidget {
  const _RouteFlutterMap({
    required this.controller,
    required this.points,
    required this.tileServerUrl,
    required this.tileAttribution,
    required this.mapStyle,
    required this.urlLauncher,
    required this.padding,
  });

  final MapController controller;
  final List<LatLng> points;
  final String tileServerUrl;
  final String? tileAttribution;
  final MapStylePreference mapStyle;
  final UrlLauncherService urlLauncher;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final fit = _buildCameraFit(points, padding: padding);
    final options = fit != null
        ? MapOptions(
            initialCameraFit: fit,
            minZoom: MapConstants.minZoom,
            maxZoom: MapConstants.maxZoom,
          )
        : MapOptions(
            initialCenter: points.first,
            initialZoom: MapConstants.defaultZoom,
            minZoom: MapConstants.minZoom,
            maxZoom: MapConstants.maxZoom,
          );

    return FlutterMap(
      mapController: controller,
      options: options,
      children: [
        ...buildMapTileLayers(
          tileServerUrl: tileServerUrl,
          attribution: tileAttribution,
          urlLauncher: urlLauncher,
          brightness: Theme.of(context).brightness,
          mapStyle: mapStyle,
        ),
        if (points.length >= 2)
          PolylineLayer(
            polylines: <Polyline>[
              Polyline(
                points: points,
                strokeWidth: ActivityRouteConstants.strokeWidth + 2.5,
                color: AppThemeTokens.brandDark.withValues(alpha: 0.75),
              ),
              Polyline(
                points: points,
                strokeWidth: ActivityRouteConstants.strokeWidth,
                color: AppThemeTokens.brandYellow,
              ),
            ],
          ),
        MarkerLayer(
          markers: <Marker>[
            _endpointMarker(point: points.first, color: brand.goal),
            if (points.length > 1)
              _endpointMarker(
                point: points.last,
                color: AppThemeTokens.brandPink,
              ),
          ],
        ),
      ],
    );
  }

  Marker _endpointMarker({required LatLng point, required Color color}) {
    return Marker(
      point: point,
      width: 18,
      height: 18,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: Colors.black26, blurRadius: 3),
          ],
        ),
      ),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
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

CameraFit? _buildCameraFit(List<LatLng> points, {required double padding}) {
  if (points.length < 2) {
    return null;
  }
  var minLat = points.first.latitude;
  var maxLat = points.first.latitude;
  var minLon = points.first.longitude;
  var maxLon = points.first.longitude;

  for (final pt in points.skip(1)) {
    minLat = math.min(minLat, pt.latitude);
    maxLat = math.max(maxLat, pt.latitude);
    minLon = math.min(minLon, pt.longitude);
    maxLon = math.max(maxLon, pt.longitude);
  }

  final hasArea =
      (maxLat - minLat).abs() > 1e-5 || (maxLon - minLon).abs() > 1e-5;
  if (!hasArea) {
    return null;
  }
  return CameraFit.bounds(
    bounds: LatLngBounds(LatLng(minLat, minLon), LatLng(maxLat, maxLon)),
    padding: EdgeInsets.all(padding),
  );
}

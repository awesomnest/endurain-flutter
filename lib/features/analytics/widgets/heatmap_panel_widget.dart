import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/heatmap_intensity_builder.dart';
import 'package:endurain/features/analytics/services/polyline_decoder.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/heatmap_controls_widget.dart';
import 'package:endurain/features/analytics/widgets/heatmap_fullscreen_page.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/map/map_style.dart';
import 'package:endurain/shared/map/map_tile_layer.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Renders simplified GPS activity tracks on a `FlutterMap` with spatial
/// frequency-weighted heat tiers, sport color mode, date presets, Light/Dark
/// basemap switching, recenter, and a full-screen modal view.
class HeatmapPanelWidget extends StatefulWidget {
  const HeatmapPanelWidget({
    super.key,
    required this.data,
    this.tileServerUrl = MapConstants.defaultTileServerUrl,
    this.tileAttribution,
    this.urlLauncher = const UrlLauncherService(),
    this.mapStyle,
    this.onMapStyleChanged,
    this.selectedDatePreset = HeatmapDatePreset.all,
    this.customStartDate,
    this.customEndDate,
    this.onDatePresetChanged,
    this.onCustomDateRangeChanged,
  });

  final HeatmapData? data;
  final String tileServerUrl;
  final String? tileAttribution;
  final UrlLauncherService urlLauncher;
  final MapStylePreference? mapStyle;
  final ValueChanged<MapStylePreference>? onMapStyleChanged;
  final HeatmapDatePreset selectedDatePreset;
  final String? customStartDate;
  final String? customEndDate;
  final ValueChanged<HeatmapDatePreset>? onDatePresetChanged;
  final void Function(String startDate, String endDate)?
  onCustomDateRangeChanged;

  @override
  State<HeatmapPanelWidget> createState() => _HeatmapPanelWidgetState();
}

class _HeatmapPanelWidgetState extends State<HeatmapPanelWidget> {
  final MapController _mapController = MapController();
  HeatmapColorMode _colorMode = HeatmapColorMode.heat;
  late MapStylePreference _localMapStyle;

  @override
  void initState() {
    super.initState();
    _localMapStyle = widget.mapStyle ?? MapStylePreference.auto;
  }

  @override
  void didUpdateWidget(covariant HeatmapPanelWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mapStyle != null && widget.mapStyle != oldWidget.mapStyle) {
      _localMapStyle = widget.mapStyle!;
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  MapStylePreference get _activeMapStyle => widget.mapStyle ?? _localMapStyle;

  void _handleMapStyleChanged(MapStylePreference style) {
    setState(() => _localMapStyle = style);
    widget.onMapStyleChanged?.call(style);
  }

  void _recenter(List<HeatmapTrack> tracks) {
    final fit = buildHeatmapCameraFit(tracks, padding: UIConstants.paddingLarge);
    if (fit != null) {
      _mapController.fitCamera(fit);
    } else if (tracks.isNotEmpty) {
      _mapController.move(
        LatLng(tracks.first.minLat, tracks.first.minLon),
        MapConstants.defaultZoom,
      );
    }
  }

  void _openFullScreen(
    HeatmapData heatmap,
    List<DecodedHeatmapTrack> validTracks,
  ) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => HeatmapFullscreenPage(
          title: 'Activity Heatmap · ${formatSportLabel(heatmap.sportCategory)}',
          tracks: heatmap.tracks,
          validTracks: validTracks,
          tileServerUrl: widget.tileServerUrl,
          tileAttribution: widget.tileAttribution,
          urlLauncher: widget.urlLauncher,
          initialColorMode: _colorMode,
          initialMapStyle: _activeMapStyle,
          onColorModeChanged: (mode) {
            if (mounted) setState(() => _colorMode = mode);
          },
          onMapStyleChanged: (style) {
            if (mounted) _handleMapStyleChanged(style);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final heatmap = widget.data;
    final brand = BrandColors.of(context);
    final brightness = Theme.of(context).brightness;
    final isDark = resolveMapIsDark(_activeMapStyle, brightness);

    final controls = HeatmapControlsWidget(
      selectedDatePreset: widget.selectedDatePreset,
      customStartDate: widget.customStartDate,
      customEndDate: widget.customEndDate,
      onDatePresetChanged: widget.onDatePresetChanged,
      onCustomDateRangeChanged: widget.onCustomDateRangeChanged,
      colorMode: _colorMode,
      onColorModeChanged: (mode) => setState(() => _colorMode = mode),
      mapStyle: _activeMapStyle,
      onMapStyleChanged: _handleMapStyleChanged,
    );

    if (heatmap == null || heatmap.tracks.isEmpty) {
      return AnalyticsCard(
        padding: const EdgeInsets.all(UIConstants.paddingMedium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Activity Heatmap',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
                const SizedBox(width: 4),
                const HeatmapInfoButton(),
              ],
            ),
            if (widget.onDatePresetChanged != null ||
                widget.onCustomDateRangeChanged != null) ...[
              const SizedBox(height: UIConstants.paddingCompact),
              controls,
            ],
            const SizedBox(height: UIConstants.paddingSmall),
            const AdaptiveEmptyStateText(
              message: 'No GPS tracks available to plot on the heatmap.',
            ),
          ],
        ),
      );
    }

    final validTracks = <DecodedHeatmapTrack>[
      for (final track in heatmap.tracks)
        () {
          final pts = decodePolyline(track.polyline);
          return DecodedHeatmapTrack(
            activityId: track.activityId,
            sportCategory: track.sportCategory,
            points: pts,
          );
        }(),
    ].where((entry) => entry.points.length >= 2).toList(growable: false);

    final earliestDate = heatmap.tracks
        .map((t) => t.activityDate)
        .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    final latestDate = heatmap.tracks
        .map((t) => t.activityDate)
        .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    final dateRangeText = earliestDate == latestDate
        ? earliestDate
        : '$earliestDate – $latestDate';

    final polylines = _colorMode == HeatmapColorMode.heat
        ? HeatmapIntensityBuilder.buildHeatPolylines(
            validTracks,
            isDark: isDark,
          )
        : HeatmapIntensityBuilder.buildSportPolylines(
            validTracks,
            brand: brand,
            isDark: isDark,
          );

    return AnalyticsCard(
      padding: const EdgeInsets.all(UIConstants.paddingMedium),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'Activity Heatmap · ${formatSportLabel(heatmap.sportCategory)}',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeItem,
                    fontWeight: FontWeight.w700,
                    color: analyticsTextColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const HeatmapInfoButton(),
              const Spacer(),
              Text(
                '${heatmap.trackCount} tracks',
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                  color: brand.brand,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${validTracks.length} routes · $dateRangeText',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              color: analyticsMutedColor(context),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          controls,
          const SizedBox(height: UIConstants.paddingCompact),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
            child: SizedBox(
              height: 340,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: buildHeatmapOptions(heatmap.tracks),
                    children: [
                      ...buildMapTileLayers(
                        tileServerUrl: widget.tileServerUrl,
                        attribution: widget.tileAttribution,
                        urlLauncher: widget.urlLauncher,
                        brightness: brightness,
                        mapStyle: _activeMapStyle,
                      ),
                      if (polylines.isNotEmpty)
                        PolylineLayer(polylines: polylines),
                    ],
                  ),
                  Positioned(
                    top: UIConstants.paddingCompact,
                    right: UIConstants.paddingCompact,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HeatmapMapActionButton(
                          key: const ValueKey<String>('heatmap-recenter-btn'),
                          icon: Icons.my_location_rounded,
                          tooltip: 'Recenter heatmap',
                          onPressed: () => _recenter(heatmap.tracks),
                        ),
                        const SizedBox(height: UIConstants.paddingCompact),
                        HeatmapMapActionButton(
                          key: const ValueKey<String>('heatmap-fullscreen-btn'),
                          icon: Icons.open_in_full_rounded,
                          tooltip: 'Full-screen heatmap',
                          onPressed: () =>
                              _openFullScreen(heatmap, validTracks),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          HeatmapLegendBar(colorMode: _colorMode, isDark: isDark),
        ],
      ),
    );
  }
}

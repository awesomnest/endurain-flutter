import 'dart:math' as math;

import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/polyline_decoder.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/map/map_tile_layer.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Renders all simplified GPS activity tracks on a `FlutterMap` using
/// semi-transparent overlapping polylines so frequent routes glow brighter.
class HeatmapPanelWidget extends StatelessWidget {
  const HeatmapPanelWidget({
    super.key,
    required this.data,
    this.tileServerUrl = MapConstants.defaultTileServerUrl,
    this.tileAttribution,
    this.urlLauncher = const UrlLauncherService(),
  });

  final HeatmapData? data;
  final String tileServerUrl;
  final String? tileAttribution;
  final UrlLauncherService urlLauncher;

  @override
  Widget build(BuildContext context) {
    final heatmap = data;
    if (heatmap == null || heatmap.tracks.isEmpty) {
      return AnalyticsCard(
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
                const TrainingMetricInfoButton(
                  topic: TrainingMetricInfoTopic.heatmap,
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingSmall),
            const AdaptiveEmptyStateText(
              message: 'No GPS tracks available to plot on the heatmap.',
            ),
          ],
        ),
      );
    }

    final brand = BrandColors.of(context);
    final decodedTracks = <({HeatmapTrack track, List<LatLng> points})>[
      for (final track in heatmap.tracks)
        (track: track, points: decodePolyline(track.polyline)),
    ];
    final validTracks = [
      for (final entry in decodedTracks)
        if (entry.points.length >= 2) entry,
    ];

    final earliestDate = heatmap.tracks
        .map((t) => t.activityDate)
        .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    final latestDate = heatmap.tracks
        .map((t) => t.activityDate)
        .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);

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
              const TrainingMetricInfoButton(
                topic: TrainingMetricInfoTopic.heatmap,
              ),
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
          const SizedBox(height: UIConstants.paddingSmall),
          Text(
            '$earliestDate – $latestDate · '
            '${validTracks.length} plotted (${heatmap.tracks.first.activityId})',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeCaption,
              color: analyticsMutedColor(context),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
            child: SizedBox(
              height: 320,
              child: FlutterMap(
                options: _mapOptions(heatmap.tracks),
                children: [
                  ...buildMapTileLayers(
                    tileServerUrl: tileServerUrl,
                    attribution: tileAttribution,
                    urlLauncher: urlLauncher,
                  ),
                  PolylineLayer(
                    polylines: [
                      for (final entry in validTracks)
                        Polyline(
                          points: entry.points,
                          strokeWidth: 3.0,
                          color: _trackColor(entry.track.sportCategory, brand),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  MapOptions _mapOptions(List<HeatmapTrack> tracks) {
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
    if (!hasArea) {
      return MapOptions(
        initialCenter: LatLng(minLat, minLon),
        initialZoom: MapConstants.defaultZoom,
        minZoom: MapConstants.minZoom,
        maxZoom: MapConstants.maxZoom,
      );
    }

    return MapOptions(
      initialCameraFit: CameraFit.bounds(
        bounds: LatLngBounds(LatLng(minLat, minLon), LatLng(maxLat, maxLon)),
        padding: const EdgeInsets.all(UIConstants.paddingLarge),
      ),
      minZoom: MapConstants.minZoom,
      maxZoom: MapConstants.maxZoom,
    );
  }

  static Color _trackColor(String sportCategory, BrandColors brand) {
    final base = switch (sportCategory) {
      'run' => brand.hr,
      'ride' => brand.brand,
      'swim' => brand.info,
      'walk' => brand.goal,
      _ => brand.effort,
    };
    return base.withValues(alpha: 0.45);
  }
}

import 'dart:math' as math;

import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/services/segment_range_math.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Live metrics pills (Distance, Climb, Avg Grade, Route Share) shown in
/// `SegmentCreatorScreen`.
class SegmentStatsPillRow extends StatelessWidget {
  const SegmentStatsPillRow({
    super.key,
    required this.stats,
    required this.brand,
  });

  final SegmentRangeStats stats;
  final BrandColors brand;

  @override
  Widget build(BuildContext context) {
    final gradeText = stats.averageGradePercent == null
        ? '—'
        : '${stats.averageGradePercent! >= 0 ? '+' : ''}'
              '${stats.averageGradePercent!.toStringAsFixed(1)}%';
    final pills = <(String, String)>[
      ('Distance', formatAnalyticsDistance(stats.distanceMeters)),
      ('Climb', '+${formatAnalyticsElevation(stats.elevationGainMeters)}'),
      ('Avg Grade', gradeText),
      ('Route Share', '${stats.routeSharePercent.toStringAsFixed(0)}%'),
    ];
    return Wrap(
      spacing: UIConstants.paddingCompact,
      runSpacing: UIConstants.paddingCompact,
      children: [
        for (final (label, value) in pills)
          DecoratedBox(
            decoration: BoxDecoration(
              color: analyticsCardColor(context),
              borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
              border: Border.all(
                color: brand.hairline,
                width: AppThemeTokens.hairlineWidth,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      color: analyticsMutedColor(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: AppThemeTokens.fontSizeBody,
                      color: analyticsTextColor(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// `-`/`+` single-point nudge buttons for fine-tuning segment start/end bounds.
class SegmentNudgeControls extends StatelessWidget {
  const SegmentNudgeControls({
    super.key,
    required this.label,
    required this.color,
    required this.onMinus,
    required this.onPlus,
    required this.keyPrefix,
  });

  final String label;
  final Color color;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
            color: analyticsTextColor(context),
          ),
        ),
        IconButton(
          key: ValueKey<String>('$keyPrefix-minus'),
          icon: const Icon(Icons.remove_circle_outline, size: 20),
          visualDensity: VisualDensity.compact,
          onPressed: onMinus,
        ),
        IconButton(
          key: ValueKey<String>('$keyPrefix-plus'),
          icon: const Icon(Icons.add_circle_outline, size: 20),
          visualDensity: VisualDensity.compact,
          onPressed: onPlus,
        ),
      ],
    );
  }
}

/// Computes a [CameraFit] bounding [points], or null if zero-area.
CameraFit? buildSegmentBoundsFit(
  List<LatLng> points, {
  required double padding,
}) {
  if (points.length < 2) return null;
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
  if (!hasArea) return null;
  return CameraFit.bounds(
    bounds: LatLngBounds(LatLng(minLat, minLon), LatLng(maxLat, maxLon)),
    padding: EdgeInsets.all(padding),
  );
}

/// Builds initial [MapOptions] framing [points] for the segment creator map.
MapOptions buildSegmentMapOptions(List<LatLng> points) {
  final fit = buildSegmentBoundsFit(points, padding: 28);
  if (fit != null) {
    return MapOptions(
      initialCameraFit: fit,
      minZoom: MapConstants.minZoom,
      maxZoom: MapConstants.maxZoom,
    );
  }
  return MapOptions(
    initialCenter: points.isEmpty
        ? const LatLng(
            MapConstants.defaultLatitude,
            MapConstants.defaultLongitude,
          )
        : points.first,
    initialZoom: MapConstants.defaultZoom,
    minZoom: MapConstants.minZoom,
    maxZoom: MapConstants.maxZoom,
  );
}

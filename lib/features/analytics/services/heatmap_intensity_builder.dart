import 'dart:math' as math;

import 'package:endurain/core/theme/brand_colors.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// A decoded GPS track with its owning [activityId] and [sportCategory].
@immutable
class DecodedHeatmapTrack {
  const DecodedHeatmapTrack({
    required this.activityId,
    required this.sportCategory,
    required this.points,
  });

  final String activityId;
  final String sportCategory;
  final List<LatLng> points;
}

/// A contiguous polyline run bucketed into one of 4 frequency tiers:
/// - `1`: Explored (1x)
/// - `2`: Familiar (2–4x)
/// - `3`: Frequent (5–9x)
/// - `4`: Core Route (10+x)
@immutable
class HeatmapTierSegment {
  const HeatmapTierSegment({required this.tier, required this.points});

  final int tier;
  final List<LatLng> points;
}

/// Spatial-grid segment frequency counter and bottom-to-top polyline builder
/// for the Activity Heatmap.
///
/// Tracks are projected onto a ~`0.0004` degree spatial grid (~40 m). Grid
/// cells are deduplicated per [DecodedHeatmapTrack.activityId] so looping over
/// the same block inside a single workout only counts once. Contiguous edges
/// sharing a frequency tier are merged into runs and drawn from tier 1
/// (Explored) up to tier 4 (Core Route) with subtle glow halos on hot routes.
class HeatmapIntensityBuilder {
  const HeatmapIntensityBuilder._();

  /// Spatial grid bucket size in decimal degrees (~44 m in latitude).
  static const double gridCellDegrees = 0.0004;

  /// Maps a unique-activity visit [count] to its 1..4 intensity tier.
  static int tierForCount(int count) {
    if (count >= 10) return 4;
    if (count >= 5) return 3;
    if (count >= 2) return 2;
    return 1;
  }

  /// Counts unique activities per spatial grid cell and buckets contiguous
  /// track segments into tiers `1..4`.
  static List<HeatmapTierSegment> computeTierSegments(
    List<DecodedHeatmapTrack> tracks,
  ) {
    if (tracks.isEmpty) return const <HeatmapTierSegment>[];

    final cellCounts = <String, int>{};
    final visitedByActivity = <String, Set<String>>{};

    for (final track in tracks) {
      final pts = track.points;
      if (pts.length < 2) continue;
      final seen = visitedByActivity.putIfAbsent(
        track.activityId,
        () => <String>{},
      );
      for (var i = 0; i < pts.length - 1; i++) {
        _recordSegmentCells(pts[i], pts[i + 1], seen, cellCounts);
      }
    }

    final runsByTier = <int, List<HeatmapTierSegment>>{
      1: <HeatmapTierSegment>[],
      2: <HeatmapTierSegment>[],
      3: <HeatmapTierSegment>[],
      4: <HeatmapTierSegment>[],
    };

    for (final track in tracks) {
      final pts = track.points;
      if (pts.length < 2) continue;

      int? activeTier;
      List<LatLng>? activePoints;

      for (var i = 0; i < pts.length - 1; i++) {
        final a = pts[i];
        final b = pts[i + 1];
        final key = _cellKey(
          (a.latitude + b.latitude) * 0.5,
          (a.longitude + b.longitude) * 0.5,
        );
        final tier = tierForCount(cellCounts[key] ?? 1);

        if (activeTier == tier && activePoints != null) {
          activePoints.add(b);
        } else {
          if (activeTier != null &&
              activePoints != null &&
              activePoints.length >= 2) {
            runsByTier[activeTier]!.add(
              HeatmapTierSegment(
                tier: activeTier,
                points: List<LatLng>.unmodifiable(activePoints),
              ),
            );
          }
          activeTier = tier;
          activePoints = <LatLng>[a, b];
        }
      }

      if (activeTier != null &&
          activePoints != null &&
          activePoints.length >= 2) {
        runsByTier[activeTier]!.add(
          HeatmapTierSegment(
            tier: activeTier,
            points: List<LatLng>.unmodifiable(activePoints),
          ),
        );
      }
    }

    return <HeatmapTierSegment>[
      ...runsByTier[1]!,
      ...runsByTier[2]!,
      ...runsByTier[3]!,
      ...runsByTier[4]!,
    ];
  }

  /// Builds bottom-to-top frequency-weighted polylines for [tracks].
  ///
  /// Ordering: Tier 1 (1x cyan/blue) -> Tier 2 (2–4x yellow/amber) ->
  /// Tier 3 (5–9x orange halo + core) -> Tier 4 (10+x pink halo + bright core).
  static List<Polyline> buildHeatPolylines(
    List<DecodedHeatmapTrack> tracks, {
    required bool isDark,
  }) {
    final segments = computeTierSegments(tracks);
    if (segments.isEmpty) return const <Polyline>[];

    final tier1 = <List<LatLng>>[];
    final tier2 = <List<LatLng>>[];
    final tier3 = <List<LatLng>>[];
    final tier4 = <List<LatLng>>[];

    for (final seg in segments) {
      switch (seg.tier) {
        case 1:
          tier1.add(seg.points);
        case 2:
          tier2.add(seg.points);
        case 3:
          tier3.add(seg.points);
        default:
          tier4.add(seg.points);
      }
    }

    final polylines = <Polyline>[];

    // Tier 1: Explored (1x) — crisp cyan/blue.
    final t1Color = heatTierColor(1, isDark: isDark);
    for (final pts in tier1) {
      polylines.add(
        Polyline(
          points: pts,
          strokeWidth: isDark ? 2.2 : 2.5,
          color: t1Color.withValues(alpha: isDark ? 0.56 : 0.65),
        ),
      );
    }

    // Tier 2: Familiar (2–4x) — warm yellow/amber.
    final t2Color = heatTierColor(2, isDark: isDark);
    for (final pts in tier2) {
      polylines.add(
        Polyline(
          points: pts,
          strokeWidth: isDark ? 2.8 : 3.0,
          color: t2Color.withValues(alpha: isDark ? 0.78 : 0.84),
        ),
      );
    }

    // Tier 3: Frequent (5–9x) — orange subtle halo + sharp core.
    final t3Color = heatTierColor(3, isDark: isDark);
    for (final pts in tier3) {
      polylines.add(
        Polyline(
          points: pts,
          strokeWidth: 6.4,
          color: t3Color.withValues(alpha: isDark ? 0.24 : 0.20),
        ),
      );
    }
    for (final pts in tier3) {
      polylines.add(
        Polyline(
          points: pts,
          strokeWidth: 3.3,
          color: t3Color.withValues(alpha: 0.92),
        ),
      );
    }

    // Tier 4: Core Route (10+x) — Maglia Rosa pink halo + bright hot core.
    final t4Halo = heatTierColor(4, isDark: isDark);
    final t4Core = isDark ? const Color(0xFFFFE4F2) : const Color(0xFFBE185D);
    for (final pts in tier4) {
      polylines.add(
        Polyline(
          points: pts,
          strokeWidth: 8.6,
          color: t4Halo.withValues(alpha: isDark ? 0.36 : 0.28),
        ),
      );
    }
    for (final pts in tier4) {
      polylines.add(
        Polyline(
          points: pts,
          strokeWidth: 3.6,
          color: t4Core.withValues(alpha: 0.96),
        ),
      );
    }

    return polylines;
  }

  /// Builds sport-colored polylines for [tracks].
  static List<Polyline> buildSportPolylines(
    List<DecodedHeatmapTrack> tracks, {
    required BrandColors brand,
    required bool isDark,
  }) {
    final alpha = isDark ? 0.62 : 0.54;
    return <Polyline>[
      for (final track in tracks)
        if (track.points.length >= 2)
          Polyline(
            points: track.points,
            strokeWidth: 3.0,
            color: sportTrackColor(
              track.sportCategory,
              brand,
            ).withValues(alpha: alpha),
          ),
    ];
  }

  /// Swatch color representing intensity [tier] (`1..4`) for legends & lines.
  static Color heatTierColor(int tier, {required bool isDark}) {
    return switch (tier) {
      1 => isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
      2 => isDark ? const Color(0xFFFACC15) : const Color(0xFFD97706),
      3 => isDark ? const Color(0xFFFB923C) : const Color(0xFFEA580C),
      _ => isDark ? const Color(0xFFF472B6) : const Color(0xFFDB2777),
    };
  }

  /// Base color for one sport category in Sport heatmap mode.
  static Color sportTrackColor(String sportCategory, BrandColors brand) {
    return switch (sportCategory) {
      'run' => brand.hr,
      'ride' => brand.brand,
      'swim' => brand.info,
      'walk' => brand.goal,
      _ => brand.effort,
    };
  }

  static void _recordSegmentCells(
    LatLng a,
    LatLng b,
    Set<String> seenInActivity,
    Map<String, int> cellCounts,
  ) {
    final dLat = (b.latitude - a.latitude).abs();
    final dLon = (b.longitude - a.longitude).abs();
    final span = math.max(dLat, dLon);
    final steps = math.max(1, math.min(16, (span / gridCellDegrees).ceil()));

    for (var step = 0; step < steps; step++) {
      final t = (step + 0.5) / steps;
      final lat = a.latitude + (b.latitude - a.latitude) * t;
      final lon = a.longitude + (b.longitude - a.longitude) * t;
      final key = _cellKey(lat, lon);
      if (seenInActivity.add(key)) {
        cellCounts[key] = (cellCounts[key] ?? 0) + 1;
      }
    }
  }

  static String _cellKey(double lat, double lon) {
    final latBin = (lat / gridCellDegrees).floor();
    final lonBin = (lon / gridCellDegrees).floor();
    return '$latBin:$lonBin';
  }
}

import 'dart:math' as math;

import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Live metrics computed for a carved `[startPos..endPos]` GPS segment slice.
@immutable
class SegmentRangeStats {
  const SegmentRangeStats({
    required this.distanceMeters,
    required this.elevationGainMeters,
    required this.averageGradePercent,
    required this.routeSharePercent,
    required this.startStreamIndex,
    required this.endStreamIndex,
  });

  final double distanceMeters;
  final double elevationGainMeters;
  final double? averageGradePercent;
  final double routeSharePercent;
  final int startStreamIndex;
  final int endStreamIndex;
}

/// Great-circle Haversine distance between [a] and [b] in meters.
double haversineDistanceMeters(LatLng a, LatLng b) {
  const earthRadiusMeters = 6371000.0;
  final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
  final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
  final lat1 = a.latitude * math.pi / 180.0;
  final lat2 = b.latitude * math.pi / 180.0;
  final sinLat = math.sin(dLat / 2.0);
  final sinLon = math.sin(dLon / 2.0);
  final h = sinLat * sinLat + math.cos(lat1) * math.cos(lat2) * sinLon * sinLon;
  final c = 2.0 * math.atan2(math.sqrt(h), math.sqrt(math.max(0.0, 1.0 - h)));
  return earthRadiusMeters * c;
}

/// Computes distance, positive elevation gain, average grade %, and route
/// share % for the inclusive slice `[startPos..endPos]` of [points].
SegmentRangeStats computeSegmentRangeStats(
  List<IndexedMapPoint> points, {
  required int startPos,
  required int endPos,
}) {
  if (points.length < 2) {
    final idx = points.isEmpty ? 0 : points.first.index;
    return SegmentRangeStats(
      distanceMeters: 0,
      elevationGainMeters: 0,
      averageGradePercent: null,
      routeSharePercent: 0,
      startStreamIndex: idx,
      endStreamIndex: idx,
    );
  }

  final maxIdx = points.length - 1;
  final start = startPos.clamp(0, maxIdx - 1);
  final end = endPos.clamp(start + 1, maxIdx);

  var totalDistance = 0.0;
  var sliceDistance = 0.0;
  var elevationGain = 0.0;
  double? firstElevation;
  double? lastElevation;

  for (var i = 0; i < points.length; i++) {
    if (i > 0) {
      final stepMeters = haversineDistanceMeters(
        points[i - 1].point,
        points[i].point,
      );
      totalDistance += stepMeters;
      if (i > start && i <= end) {
        sliceDistance += stepMeters;
        final prevEle = points[i - 1].elevationMeters;
        final currEle = points[i].elevationMeters;
        if (prevEle != null && currEle != null && currEle > prevEle) {
          elevationGain += currEle - prevEle;
        }
      }
    }
    if (i >= start && i <= end) {
      final ele = points[i].elevationMeters;
      if (ele != null) {
        firstElevation ??= ele;
        lastElevation = ele;
      }
    }
  }

  final avgGrade =
      (firstElevation != null && lastElevation != null && sliceDistance > 0)
      ? ((lastElevation - firstElevation) / sliceDistance) * 100.0
      : null;
  final routeShare = totalDistance > 0
      ? (sliceDistance / totalDistance) * 100.0
      : 0.0;

  return SegmentRangeStats(
    distanceMeters: sliceDistance,
    elevationGainMeters: elevationGain,
    averageGradePercent: avgGrade,
    routeSharePercent: routeShare,
    startStreamIndex: points[start].index,
    endStreamIndex: points[end].index,
  );
}

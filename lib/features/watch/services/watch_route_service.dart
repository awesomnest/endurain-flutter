import 'dart:convert';
import 'dart:math' as math;

import 'package:endurain/features/activity/models/local_activity_record.dart';
import 'package:endurain/features/activity/services/gpx_route_parser.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:latlong2/latlong.dart';

/// Simplifies GPX tracks with Douglas-Peucker and pushes or removes compact
/// breadcrumb routes on the paired watch (`/endurain/route/<hex>`).
class WatchRouteService {
  const WatchRouteService({
    required WatchTransportAdapter transport,
    GpxRouteParser parser = const GpxRouteParser(),
  }) : _transport = transport,
       _parser = parser;

  static const double defaultToleranceMeters = 10.0;
  static const int defaultMaxPoints = 500;
  static const double _metersPerDegreeLat = 111320.0;

  final WatchTransportAdapter _transport;
  final GpxRouteParser _parser;

  /// Formats a concise display title for [record] on the watch route picker.
  static String formatActivityRouteName(LocalActivityRecord record) {
    final date = record.startedAt.toLocal();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final km = (record.distanceMeters / 1000).toStringAsFixed(1);
    final sport = record.activityType.apiValue;
    final label = '${sport[0].toUpperCase()}${sport.substring(1)}';
    return '$label ${date.year}-$month-$day ($km km)';
  }

  /// Parses [gpx], simplifies its coordinates, and pushes the resulting
  /// breadcrumb route to the watch.
  ///
  /// Returns the number of simplified points sent. Throws [FormatException]
  /// when [gpx] contains no valid track points.
  Future<int> pushGpxRoute({
    required String id,
    required String name,
    required String gpx,
    double toleranceMeters = defaultToleranceMeters,
    int maxPoints = defaultMaxPoints,
  }) async {
    final parsed = _parser.parse(gpx);
    if (parsed == null || parsed.points.isEmpty) {
      throw const FormatException(
        'GPX document contains no valid track points',
      );
    }
    final simplified = simplify(
      parsed.points,
      toleranceMeters: toleranceMeters,
      maxPoints: maxPoints,
    );
    final pointsJson = encodePointsJson(simplified);
    await _transport.pushRoute(id: id, name: name, pointsJson: pointsJson);
    return simplified.length;
  }

  /// Removes a previously pushed route from the paired watch.
  Future<void> deleteRoute(String id) => _transport.deleteRoute(id);

  /// Simplifies [points] using iterative Douglas-Peucker with a perpendicular
  /// distance tolerance in meters.
  ///
  /// If the simplified result still exceeds [maxPoints], tolerance is scaled
  /// up until the point count fits within the watch budget (falling back to
  /// uniform sampling that always retains the first and last points).
  static List<LatLng> simplify(
    List<LatLng> points, {
    double toleranceMeters = defaultToleranceMeters,
    int maxPoints = defaultMaxPoints,
  }) {
    if (points.length <= 2) {
      return List<LatLng>.of(points);
    }
    final targetMax = maxPoints < 2 ? 2 : maxPoints;
    var tolerance = toleranceMeters < 0 ? 0.0 : toleranceMeters;
    var result = _douglasPeucker(points, tolerance);
    var attempts = 0;
    while (result.length > targetMax && attempts < 12) {
      tolerance = tolerance <= 0 ? 5.0 : tolerance * 2.0;
      result = _douglasPeucker(points, tolerance);
      attempts++;
    }
    if (result.length > targetMax) {
      return _uniformSubsample(result, targetMax);
    }
    return result;
  }

  /// Encodes [points] as the compact JSON array `[[lat, lon], ...]` expected
  /// by the Wear OS route asset payload.
  static String encodePointsJson(List<LatLng> points) {
    final encoded = <List<double>>[
      for (final point in points)
        <double>[
          _roundCoordinate(point.latitude),
          _roundCoordinate(point.longitude),
        ],
    ];
    return jsonEncode(encoded);
  }

  static double _roundCoordinate(double value) =>
      (value * 1000000).roundToDouble() / 1000000;

  static List<LatLng> _douglasPeucker(
    List<LatLng> points,
    double toleranceMeters,
  ) {
    final keep = List<bool>.filled(points.length, false);
    keep[0] = true;
    keep[points.length - 1] = true;

    final stack = <(int, int)>[(0, points.length - 1)];
    while (stack.isNotEmpty) {
      final (start, end) = stack.removeLast();
      if (end - start <= 1) {
        continue;
      }
      var maxDistance = -1.0;
      var maxIndex = -1;
      final a = points[start];
      final b = points[end];
      for (var i = start + 1; i < end; i++) {
        final distance = _pointToSegmentMeters(points[i], a, b);
        if (distance > maxDistance) {
          maxDistance = distance;
          maxIndex = i;
        }
      }
      if (maxIndex != -1 && maxDistance > toleranceMeters) {
        keep[maxIndex] = true;
        stack.add((start, maxIndex));
        stack.add((maxIndex, end));
      }
    }

    return <LatLng>[
      for (var i = 0; i < points.length; i++)
        if (keep[i]) points[i],
    ];
  }

  /// Equirectangular planar distance in meters from [p] to segment [a]-[b].
  static double _pointToSegmentMeters(LatLng p, LatLng a, LatLng b) {
    final midLatRad = ((a.latitude + b.latitude) * 0.5) * math.pi / 180.0;
    final cosLat = math.cos(midLatRad);

    final bx = (b.longitude - a.longitude) * _metersPerDegreeLat * cosLat;
    final by = (b.latitude - a.latitude) * _metersPerDegreeLat;
    final px = (p.longitude - a.longitude) * _metersPerDegreeLat * cosLat;
    final py = (p.latitude - a.latitude) * _metersPerDegreeLat;

    final lenSq = bx * bx + by * by;
    if (lenSq <= 0.0) {
      return math.sqrt(px * px + py * py);
    }
    final t = ((px * bx + py * by) / lenSq).clamp(0.0, 1.0);
    final dx = px - t * bx;
    final dy = py - t * by;
    return math.sqrt(dx * dx + dy * dy);
  }

  static List<LatLng> _uniformSubsample(List<LatLng> points, int maxPoints) {
    final result = <LatLng>[points.first];
    final step = (points.length - 1) / (maxPoints - 1);
    for (var i = 1; i < maxPoints - 1; i++) {
      result.add(points[(i * step).round()]);
    }
    result.add(points.last);
    return result;
  }
}

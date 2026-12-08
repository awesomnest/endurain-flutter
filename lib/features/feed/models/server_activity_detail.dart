import 'dart:math' as math;

import 'package:endurain/features/feed/models/feed_json_helpers.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

export 'package:endurain/features/feed/models/feed_json_helpers.dart'
    show decodeGooglePolyline;

/// Selectable time-series metrics rendered by the activity stream chart.
enum ActivityStreamMetric {
  elevation,
  heartRate,
  power,
  speed,
  pace,
  cadence,
  temperature,
}

/// Horizontal axis domain for the telemetry stream chart.
enum StreamXAxisMode { time, distance }

/// One sample in a numeric activity telemetry stream.
@immutable
class StreamSample {
  const StreamSample({
    required this.index,
    required this.value,
    this.elapsedSeconds,
  });

  final int index;
  final double value;
  final double? elapsedSeconds;
}

/// One GPS waypoint from the raw `map` stream retaining its original 0-based
/// `stream_waypoints` index and optional aligned elevation in meters.
@immutable
class IndexedMapPoint {
  const IndexedMapPoint({
    required this.index,
    required this.point,
    this.elevationMeters,
  });

  final int index;
  final LatLng point;
  final double? elevationMeters;
}

/// Decoded GPS track and telemetry streams from
/// `GET /api/v1/activities/{id}/streams`.
@immutable
class ServerActivityStreams {
  const ServerActivityStreams({
    this.mapPoints = const <LatLng>[],
    this.indexedMapPoints = const <IndexedMapPoint>[],
    this.elevation = const <StreamSample>[],
    this.heartRate = const <StreamSample>[],
    this.power = const <StreamSample>[],
    this.speed = const <StreamSample>[],
    this.pace = const <StreamSample>[],
    this.cadence = const <StreamSample>[],
    this.temperature = const <StreamSample>[],
  });

  static const ServerActivityStreams empty = ServerActivityStreams();

  final List<LatLng> mapPoints;
  final List<IndexedMapPoint> indexedMapPoints;
  final List<StreamSample> elevation;
  final List<StreamSample> heartRate;
  final List<StreamSample> power;
  final List<StreamSample> speed;
  final List<StreamSample> pace;
  final List<StreamSample> cadence;
  final List<StreamSample> temperature;

  /// Non-empty numeric telemetry metrics in display order.
  List<ActivityStreamMetric> get availableMetrics => <ActivityStreamMetric>[
    if (elevation.isNotEmpty) ActivityStreamMetric.elevation,
    if (heartRate.isNotEmpty) ActivityStreamMetric.heartRate,
    if (power.isNotEmpty) ActivityStreamMetric.power,
    if (speed.isNotEmpty) ActivityStreamMetric.speed,
    if (pace.isNotEmpty) ActivityStreamMetric.pace,
    if (cadence.isNotEmpty) ActivityStreamMetric.cadence,
    if (temperature.isNotEmpty) ActivityStreamMetric.temperature,
  ];

  List<StreamSample> samplesFor(ActivityStreamMetric metric) {
    return switch (metric) {
      ActivityStreamMetric.elevation => elevation,
      ActivityStreamMetric.heartRate => heartRate,
      ActivityStreamMetric.power => power,
      ActivityStreamMetric.speed => speed,
      ActivityStreamMetric.pace => pace,
      ActivityStreamMetric.cadence => cadence,
      ActivityStreamMetric.temperature => temperature,
    };
  }

  factory ServerActivityStreams.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    if (rawItems is! List) return ServerActivityStreams.empty;

    List<Object?>? rawMapWaypoints;
    List<Object?>? rawElevationWaypoints;
    var elevation = const <StreamSample>[];
    var heartRate = const <StreamSample>[];
    var power = const <StreamSample>[];
    var speed = const <StreamSample>[];
    var pace = const <StreamSample>[];
    var cadence = const <StreamSample>[];
    var temperature = const <StreamSample>[];

    for (final entry in rawItems) {
      if (entry is! Map) continue;
      final stream = entry.map((k, v) => MapEntry(k.toString(), v));
      final type = _normalizeStreamType(stream['stream_type']);
      final waypoints = stream['stream_waypoints'];
      if (type == null || waypoints is! List) continue;
      switch (type) {
        case 'map':
          rawMapWaypoints = waypoints;
        case 'elevation':
          rawElevationWaypoints = waypoints;
          elevation = _parseNumericWaypoints(waypoints, 'ele');
        case 'heart_rate':
          heartRate = _parseNumericWaypoints(waypoints, 'hr');
        case 'power':
          power = _parseNumericWaypoints(waypoints, 'power');
        case 'speed':
          speed = _parseNumericWaypoints(waypoints, 'vel');
        case 'pace':
          pace = _parseNumericWaypoints(waypoints, 'pace');
        case 'cadence':
          cadence = _parseNumericWaypoints(waypoints, 'cad');
        case 'temperature':
          temperature = _parseNumericWaypoints(waypoints, 'temp');
      }
    }

    final indexedMapPoints = rawMapWaypoints == null
        ? const <IndexedMapPoint>[]
        : _parseIndexedMapWaypoints(rawMapWaypoints, rawElevationWaypoints);
    final mapPoints = indexedMapPoints.isEmpty
        ? const <LatLng>[]
        : List<LatLng>.unmodifiable(<LatLng>[
            for (final pt in indexedMapPoints) pt.point,
          ]);

    return ServerActivityStreams(
      mapPoints: mapPoints,
      indexedMapPoints: indexedMapPoints,
      elevation: elevation,
      heartRate: heartRate,
      power: power,
      speed: speed,
      pace: pace,
      cadence: cadence,
      temperature: temperature,
    );
  }
}

/// One lap / split from `ActivityDetailRead.laps.items`.
@immutable
class ServerActivityLap {
  const ServerActivityLap({
    this.totalDistance,
    this.totalElapsedTime,
    this.totalTimerTime,
    this.enhancedAvgSpeed,
    this.enhancedAvgPace,
    this.avgHeartRate,
    this.avgPower,
    this.totalAscent,
    this.avgCadence,
  });

  final double? totalDistance;
  final double? totalElapsedTime;
  final double? totalTimerTime;
  final double? enhancedAvgSpeed;
  final double? enhancedAvgPace;
  final int? avgHeartRate;
  final int? avgPower;
  final int? totalAscent;
  final int? avgCadence;

  double? get activeTimeSeconds => totalTimerTime ?? totalElapsedTime;

  factory ServerActivityLap.fromJson(Map<String, dynamic> json) {
    return ServerActivityLap(
      totalDistance: readFeedDouble(json['total_distance']),
      totalElapsedTime: readFeedDouble(json['total_elapsed_time']),
      totalTimerTime: readFeedDouble(json['total_timer_time']),
      enhancedAvgSpeed: readFeedDouble(json['enhanced_avg_speed']),
      enhancedAvgPace: readFeedDouble(json['enhanced_avg_pace']),
      avgHeartRate: readFeedInt(json['avg_heart_rate']),
      avgPower: readFeedInt(json['avg_power']),
      totalAscent: readFeedInt(json['total_ascent']),
      avgCadence: readFeedInt(json['avg_cadence']),
    );
  }
}

/// Computed physiological analytics from
/// `GET /api/v1/analytics/activities/{activity_id}`.
@immutable
class ServerActivityAnalytics {
  const ServerActivityAnalytics({
    this.trimp,
    this.hrss,
    this.pss,
    this.rtss,
    this.stressScore,
    this.stressSource,
    this.intensityFactor,
    this.hrZonesSeconds = const <double>[],
    this.powerZonesSeconds = const <double>[],
    this.paceZonesSeconds = const <double>[],
    this.simplifiedPolyline,
  });

  final double? trimp;
  final double? hrss;
  final double? pss;
  final double? rtss;
  final double? stressScore;
  final String? stressSource;
  final double? intensityFactor;
  final List<double> hrZonesSeconds;
  final List<double> powerZonesSeconds;
  final List<double> paceZonesSeconds;
  final String? simplifiedPolyline;

  bool get hasHrZones => hrZonesSeconds.any((seconds) => seconds > 0);
  bool get hasPowerZones => powerZonesSeconds.any((seconds) => seconds > 0);
  bool get hasPaceZones => paceZonesSeconds.any((seconds) => seconds > 0);
  bool get hasZones => hasHrZones || hasPowerZones || hasPaceZones;

  factory ServerActivityAnalytics.fromJson(Map<String, dynamic> json) {
    return ServerActivityAnalytics(
      trimp: readFeedDouble(json['trimp']),
      hrss: readFeedDouble(json['hrss']),
      pss: readFeedDouble(json['pss']),
      rtss: readFeedDouble(json['rtss']),
      stressScore: readFeedDouble(json['stress_score']),
      stressSource: readFeedString(json['stress_source']),
      intensityFactor: readFeedDouble(json['intensity_factor']),
      hrZonesSeconds: readFeedDoubleList(json['hr_zones_seconds']),
      powerZonesSeconds: readFeedDoubleList(json['power_zones_seconds']),
      paceZonesSeconds: readFeedDoubleList(json['pace_zones_seconds']),
      simplifiedPolyline: readFeedString(json['simplified_polyline']),
    );
  }
}

/// Combined activity detail payload from `GET /api/v1/activities/{id}/detail`.
@immutable
class ServerActivityDetail {
  const ServerActivityDetail({
    required this.activity,
    this.owner,
    this.laps = const <ServerActivityLap>[],
  });

  final ServerActivitySummary activity;
  final FeedUserProfile? owner;
  final List<ServerActivityLap> laps;

  factory ServerActivityDetail.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
  }) {
    final rawOwner = json['owner'];
    final owner = rawOwner is Map
        ? FeedUserProfile.fromJson(
            rawOwner.map((k, v) => MapEntry(k.toString(), v)),
            resolveAssetUrl: resolveAssetUrl,
          )
        : null;

    final rawActivity = json['activity'];
    final activityMap = rawActivity is Map
        ? rawActivity.map((k, v) => MapEntry(k.toString(), v))
        : const <String, dynamic>{};
    final activity = ServerActivitySummary.fromJson(
      activityMap,
      resolveAssetUrl: resolveAssetUrl,
      owner: owner,
    );

    final rawLaps = json['laps'];
    final laps = <ServerActivityLap>[];
    if (rawLaps is Map) {
      final rawItems = rawLaps['items'];
      if (rawItems is List) {
        for (final entry in rawItems) {
          if (entry is Map) {
            laps.add(
              ServerActivityLap.fromJson(
                entry.map((k, v) => MapEntry(k.toString(), v)),
              ),
            );
          }
        }
      }
    }

    return ServerActivityDetail(
      activity: activity,
      owner: owner,
      laps: List<ServerActivityLap>.unmodifiable(laps),
    );
  }
}

String? _normalizeStreamType(Object? value) {
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    return normalized.isEmpty ? null : normalized;
  }
  return switch (value) {
    1 => 'heart_rate',
    2 => 'power',
    3 => 'cadence',
    4 => 'elevation',
    5 => 'speed',
    6 => 'pace',
    7 => 'map',
    8 => 'temperature',
    _ => null,
  };
}

List<IndexedMapPoint> _parseIndexedMapWaypoints(
  List<Object?> waypoints,
  List<Object?>? elevationWaypoints,
) {
  final alignedEle =
      elevationWaypoints != null && elevationWaypoints.length == waypoints.length
      ? elevationWaypoints
      : null;
  final points = <IndexedMapPoint>[];
  for (var i = 0; i < waypoints.length; i++) {
    final entry = waypoints[i];
    if (entry is! Map) continue;
    final lat = readFeedDouble(entry['lat']);
    final lon = readFeedDouble(entry['lon']);
    if (lat == null || lon == null) continue;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) continue;
    double? ele = readFeedDouble(entry['ele']);
    if (ele == null && alignedEle != null && alignedEle[i] is Map) {
      ele = readFeedDouble((alignedEle[i] as Map)['ele']);
    }
    points.add(
      IndexedMapPoint(index: i, point: LatLng(lat, lon), elevationMeters: ele),
    );
  }
  return List<IndexedMapPoint>.unmodifiable(points);
}

List<StreamSample> _parseNumericWaypoints(
  List<Object?> waypoints,
  String valueKey,
) {
  final samples = <StreamSample>[];
  DateTime? firstTimestamp;
  for (final entry in waypoints) {
    if (entry is! Map) continue;
    final value = readFeedDouble(entry[valueKey]);
    if (value == null) continue;
    final rawTime = entry['time'];
    double? elapsed;
    if (rawTime is num && rawTime.isFinite) {
      elapsed = rawTime.toDouble();
    } else if (rawTime is String && rawTime.trim().isNotEmpty) {
      final timestamp = DateTime.tryParse(rawTime.trim());
      if (timestamp != null) {
        firstTimestamp ??= timestamp;
        elapsed = timestamp.difference(firstTimestamp).inMilliseconds / 1000.0;
      }
    }
    samples.add(
      StreamSample(
        index: samples.length,
        value: value,
        elapsedSeconds: elapsed,
      ),
    );
  }
  return List<StreamSample>.unmodifiable(samples);
}

/// Computes cumulative distance in meters for [sampleCount] evenly indexed
/// telemetry samples, using:
/// 1. Haversine distances along [mapPoints] (resampled to [sampleCount]), else
/// 2. Speed integration (`speed * dt`) along [speedSamples] (resampled), else
/// 3. Linear distribution `0 .. totalDistanceMeters`.
List<double> computeCumulativeDistances({
  required List<LatLng> mapPoints,
  required List<StreamSample> speedSamples,
  required int sampleCount,
  required double? totalDistanceMeters,
}) {
  if (sampleCount <= 0) return const <double>[];
  if (sampleCount == 1) return const <double>[0.0];

  final hasTotalDistance =
      totalDistanceMeters != null &&
      totalDistanceMeters.isFinite &&
      totalDistanceMeters > 0;

  if (mapPoints.length >= 2) {
    final cumulative = <double>[0.0];
    var total = 0.0;
    for (var i = 1; i < mapPoints.length; i++) {
      total += _haversineMeters(mapPoints[i - 1], mapPoints[i]);
      cumulative.add(total);
    }
    if (total > 0) {
      final scaled = hasTotalDistance
          ? _scaleSeries(cumulative, totalDistanceMeters / total)
          : cumulative;
      return _resampleSeries(scaled, sampleCount);
    }
  }

  if (speedSamples.length >= 2) {
    final cumulative = <double>[0.0];
    var total = 0.0;
    for (var i = 1; i < speedSamples.length; i++) {
      final prev = speedSamples[i - 1];
      final curr = speedSamples[i];
      final dt =
          (curr.elapsedSeconds != null &&
              prev.elapsedSeconds != null &&
              curr.elapsedSeconds! > prev.elapsedSeconds!)
          ? (curr.elapsedSeconds! - prev.elapsedSeconds!)
          : 1.0;
      total += math.max(0.0, (prev.value + curr.value) * 0.5) * dt;
      cumulative.add(total);
    }
    if (total > 0) {
      final scaled = hasTotalDistance
          ? _scaleSeries(cumulative, totalDistanceMeters / total)
          : cumulative;
      return _resampleSeries(scaled, sampleCount);
    }
  }

  if (hasTotalDistance) {
    return List<double>.unmodifiable(<double>[
      for (var i = 0; i < sampleCount; i++)
        totalDistanceMeters * i / (sampleCount - 1),
    ]);
  }
  return const <double>[];
}

List<double> _scaleSeries(List<double> values, double factor) =>
    <double>[for (final v in values) v * factor];

double _haversineMeters(LatLng a, LatLng b) {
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

List<double> _resampleSeries(List<double> source, int targetCount) {
  if (source.length == targetCount) return List<double>.unmodifiable(source);
  final maxSourceIndex = source.length - 1;
  final result = <double>[];
  for (var i = 0; i < targetCount; i++) {
    final pos = (i / (targetCount - 1)) * maxSourceIndex;
    final lower = pos.floor();
    final upper = math.min(maxSourceIndex, lower + 1);
    final t = pos - lower;
    result.add(source[lower] + (source[upper] - source[lower]) * t);
  }
  return List<double>.unmodifiable(result);
}

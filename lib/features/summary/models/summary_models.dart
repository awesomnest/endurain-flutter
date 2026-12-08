import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

/// Time period supported by `GET /api/v1/activities/summaries`.
enum SummaryPeriod {
  week('week', 'Week'),
  month('month', 'Month'),
  year('year', 'Year'),
  lifetime('lifetime', 'Lifetime');

  const SummaryPeriod(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

/// Inspectable metric for the summary bar breakdown chart.
enum SummaryMetric {
  distance('Distance'),
  duration('Time'),
  elevation('Climb'),
  calories('Calories'),
  count('Count');

  const SummaryMetric(this.label);

  final String label;
}

/// Aggregate activity totals shared across summary responses and breakdown rows.
@immutable
class SummaryMetrics {
  const SummaryMetrics({
    this.totalDistance = 0,
    this.totalDuration = 0,
    this.totalElevationGain = 0,
    this.activityCount = 0,
    this.totalCalories = 0,
  });

  final double totalDistance;
  final double totalDuration;
  final double totalElevationGain;
  final int activityCount;
  final double totalCalories;

  double valueFor(SummaryMetric metric) => switch (metric) {
    SummaryMetric.distance => totalDistance,
    SummaryMetric.duration => totalDuration,
    SummaryMetric.elevation => totalElevationGain,
    SummaryMetric.calories => totalCalories,
    SummaryMetric.count => activityCount.toDouble(),
  };

  factory SummaryMetrics.fromJson(Map<String, dynamic> json) {
    return SummaryMetrics(
      totalDistance: jsonDouble(json['total_distance']) ?? 0,
      totalDuration: jsonDouble(json['total_duration']) ?? 0,
      totalElevationGain: jsonDouble(json['total_elevation_gain']) ?? 0,
      activityCount: jsonInt(json['activity_count']) ?? 0,
      totalCalories: jsonDouble(json['total_calories']) ?? 0,
    );
  }
}

/// One time bucket inside `breakdown` (day of week, week of month, month, year).
@immutable
class SummaryBreakdownRow {
  const SummaryBreakdownRow({
    required this.label,
    required this.metrics,
  });

  final String label;
  final SummaryMetrics metrics;

  factory SummaryBreakdownRow.fromJson(
    SummaryPeriod period,
    Map<String, dynamic> json,
  ) {
    final metrics = SummaryMetrics.fromJson(json);
    switch (period) {
      case SummaryPeriod.week:
        final day = jsonInt(json['day_of_week']) ?? 0;
        const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        final label = day >= 0 && day < days.length ? days[day] : 'D$day';
        return SummaryBreakdownRow(label: label, metrics: metrics);
      case SummaryPeriod.month:
        final week = jsonInt(json['week_number']) ?? 1;
        return SummaryBreakdownRow(label: 'W$week', metrics: metrics);
      case SummaryPeriod.year:
        final month = jsonInt(json['month_number']) ?? 1;
        const months = [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
        ];
        final label =
            month >= 1 && month <= months.length ? months[month - 1] : '$month';
        return SummaryBreakdownRow(label: label, metrics: metrics);
      case SummaryPeriod.lifetime:
        final year = jsonInt(json['year_number']) ?? 0;
        return SummaryBreakdownRow(label: '$year', metrics: metrics);
    }
  }
}

/// Metrics grouped by sport type from `type_breakdown`.
@immutable
class SummaryTypeRow {
  const SummaryTypeRow({required this.activityType, required this.metrics});

  final String activityType;
  final SummaryMetrics metrics;

  factory SummaryTypeRow.fromJson(Map<String, dynamic> json) {
    return SummaryTypeRow(
      activityType: jsonString(json['activity_type']) ?? 'workout',
      metrics: SummaryMetrics.fromJson(json),
    );
  }
}

/// Parsed response from `GET /api/v1/activities/summaries`.
@immutable
class ActivitySummaryData {
  const ActivitySummaryData({
    required this.totals,
    required this.breakdown,
    required this.typeBreakdown,
  });

  final SummaryMetrics totals;
  final List<SummaryBreakdownRow> breakdown;
  final List<SummaryTypeRow> typeBreakdown;

  factory ActivitySummaryData.fromJson(
    SummaryPeriod period,
    Map<String, dynamic> json,
  ) {
    final rawBreakdown = json['breakdown'];
    final breakdown = <SummaryBreakdownRow>[
      if (rawBreakdown is List)
        for (final item in rawBreakdown)
          if (item is Map<String, dynamic>)
            SummaryBreakdownRow.fromJson(period, item)
          else if (item is Map)
            SummaryBreakdownRow.fromJson(
              period,
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
    ];

    final rawTypes = json['type_breakdown'];
    final typeBreakdown = <SummaryTypeRow>[
      if (rawTypes is List)
        for (final item in rawTypes)
          if (item is Map<String, dynamic>)
            SummaryTypeRow.fromJson(item)
          else if (item is Map)
            SummaryTypeRow.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
    ];

    return ActivitySummaryData(
      totals: SummaryMetrics.fromJson(json),
      breakdown: breakdown,
      typeBreakdown: typeBreakdown,
    );
  }
}

/// Lightweight activity item parsed from `GET /api/v1/activities` for month
/// calendar day inspection.
@immutable
class CalendarDayActivity {
  const CalendarDayActivity({
    required this.id,
    required this.name,
    required this.activityType,
    required this.startTime,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.elevationGainMeters,
    required this.calories,
  });

  final String id;
  final String name;
  final String activityType;
  final DateTime startTime;
  final double distanceMeters;
  final double durationSeconds;
  final double elevationGainMeters;
  final double calories;

  factory CalendarDayActivity.fromJson(Map<String, dynamic> json) {
    final startRaw = jsonString(json['start_time']) ?? '';
    final parsedStart = DateTime.tryParse(startRaw)?.toLocal() ?? DateTime.now();
    final duration =
        jsonDouble(json['total_timer_time']) ??
        jsonDouble(json['total_elapsed_time']) ??
        0;
    return CalendarDayActivity(
      id: jsonRequiredString(json['id'], 'id'),
      name: jsonString(json['name']) ?? 'Workout',
      activityType: jsonString(json['activity_type']) ?? 'workout',
      startTime: parsedStart,
      distanceMeters: jsonDouble(json['distance']) ?? 0,
      durationSeconds: duration,
      elevationGainMeters: jsonDouble(json['elevation_gain']) ?? 0,
      calories: jsonDouble(json['calories']) ?? 0,
    );
  }
}

/// Formats distance in meters into `km` or `mi`.
String formatSummaryDistance(double meters, {bool isImperial = false}) {
  if (isImperial) {
    final miles = UnitConversions.metersToMiles(meters);
    return '${miles.toStringAsFixed(miles >= 100 ? 0 : 1)} mi';
  }
  final km = UnitConversions.metersToKilometers(meters);
  return '${km.toStringAsFixed(km >= 100 ? 0 : 1)} km';
}

/// Formats duration in seconds into `Xh Ym` or `Ym`.
String formatSummaryDuration(double seconds) {
  final total = seconds.round().clamp(0, 1 << 30);
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  if (hours > 0) return '${hours}h ${minutes}m';
  return '${minutes}m';
}

/// Formats elevation gain in meters into `m` or `ft`.
String formatSummaryElevation(double meters, {bool isImperial = false}) {
  if (isImperial) {
    return '${UnitConversions.metersToFeet(meters).round()} ft';
  }
  return '${meters.round()} m';
}

/// Formats a single [SummaryMetric] value for KPI cards and chart inspection.
String formatSummaryMetricValue(
  SummaryMetric metric,
  double value, {
  bool isImperial = false,
}) {
  return switch (metric) {
    SummaryMetric.distance => formatSummaryDistance(
      value,
      isImperial: isImperial,
    ),
    SummaryMetric.duration => formatSummaryDuration(value),
    SummaryMetric.elevation => formatSummaryElevation(
      value,
      isImperial: isImperial,
    ),
    SummaryMetric.calories => '${value.round()} kcal',
    SummaryMetric.count => '${value.round()}',
  };
}

/// Human-readable label for a backend `activity_type` slug.
String formatSummaryActivityType(String slug) {
  if (slug.isEmpty) return 'Workout';
  return slug
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}

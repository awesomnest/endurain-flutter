import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

export 'package:endurain/features/analytics/models/analytics_rewind_models.dart';

/// Date-range presets supported by the Activity Heatmap filter bar.
enum HeatmapDatePreset {
  all('All'),
  lastMonth('Last Month'),
  last90Days('90d'),
  thisYear('This Year'),
  lastYear('Last Year'),
  custom('Custom');

  const HeatmapDatePreset(this.label);

  final String label;

  /// Resolves inclusive ISO (`YYYY-MM-DD`) start/end dates relative to [now].
  ({String? startDate, String? endDate}) resolveDateRange(DateTime now) {
    final today = DateTime.utc(now.year, now.month, now.day);
    String fmt(DateTime d) {
      final y = d.year.toString().padLeft(4, '0');
      final m = d.month.toString().padLeft(2, '0');
      final day = d.day.toString().padLeft(2, '0');
      return '$y-$m-$day';
    }

    return switch (this) {
      HeatmapDatePreset.all ||
      HeatmapDatePreset.custom => (startDate: null, endDate: null),
      HeatmapDatePreset.lastMonth => (
        startDate: fmt(today.subtract(const Duration(days: 30))),
        endDate: fmt(today),
      ),
      HeatmapDatePreset.last90Days => (
        startDate: fmt(today.subtract(const Duration(days: 90))),
        endDate: fmt(today),
      ),
      HeatmapDatePreset.thisYear => (
        startDate: fmt(DateTime.utc(today.year, 1, 1)),
        endDate: fmt(today),
      ),
      HeatmapDatePreset.lastYear => (
        startDate: fmt(DateTime.utc(today.year - 1, 1, 1)),
        endDate: fmt(DateTime.utc(today.year - 1, 12, 31)),
      ),
    };
  }
}

/// A single simplified GPS track returned by `/api/v1/analytics/heatmap`.
@immutable
class HeatmapTrack {
  const HeatmapTrack({
    required this.activityId,
    required this.activityDate,
    required this.sportCategory,
    required this.polyline,
    required this.minLat,
    required this.maxLat,
    required this.minLon,
    required this.maxLon,
  });

  factory HeatmapTrack.fromJson(Map<String, dynamic> json) {
    return HeatmapTrack(
      activityId: jsonRequiredString(json['activity_id'], 'activity_id'),
      activityDate: jsonRequiredString(json['activity_date'], 'activity_date'),
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      polyline: jsonRequiredString(json['polyline'], 'polyline'),
      minLat: _requireDouble(json['min_lat'], 'min_lat'),
      maxLat: _requireDouble(json['max_lat'], 'max_lat'),
      minLon: _requireDouble(json['min_lon'], 'min_lon'),
      maxLon: _requireDouble(json['max_lon'], 'max_lon'),
    );
  }

  final String activityId;
  final String activityDate;
  final String sportCategory;
  final String polyline;
  final double minLat;
  final double maxLat;
  final double minLon;
  final double maxLon;
}

/// Response payload for `GET /api/v1/analytics/heatmap`.
@immutable
class HeatmapData {
  const HeatmapData({
    required this.sportCategory,
    required this.trackCount,
    required this.tracks,
  });

  factory HeatmapData.fromJson(Map<String, dynamic> json) {
    final rawTracks = _requireList(json['tracks'], 'tracks');
    return HeatmapData(
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      trackCount: _requireInt(json['track_count'], 'track_count'),
      tracks: [
        for (final item in rawTracks) HeatmapTrack.fromJson(_requireMap(item)),
      ],
    );
  }

  final String sportCategory;
  final int trackCount;
  final List<HeatmapTrack> tracks;
}

/// A private GPS segment returned by `GET /api/v1/analytics/segments`.
@immutable
class PrivateSegmentItem {
  const PrivateSegmentItem({
    required this.id,
    required this.name,
    required this.description,
    required this.sportCategory,
    required this.distanceM,
    required this.elevationGainM,
    required this.polyline,
    required this.createdAt,
    required this.version,
  });

  factory PrivateSegmentItem.fromJson(Map<String, dynamic> json) {
    return PrivateSegmentItem(
      id: jsonRequiredString(json['id'], 'id'),
      name: jsonRequiredString(json['name'], 'name'),
      description: jsonString(json['description']),
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      distanceM: _requireDouble(json['distance_m'], 'distance_m'),
      elevationGainM: _requireDouble(
        json['elevation_gain_m'],
        'elevation_gain_m',
      ),
      polyline: jsonRequiredString(json['polyline'], 'polyline'),
      createdAt: jsonRequiredDateTime(json['created_at'], 'created_at'),
      version: jsonInt(json['version']) ?? 1,
    );
  }

  final String id;
  final String name;
  final String? description;
  final String sportCategory;
  final double distanceM;
  final double elevationGainM;
  final String polyline;
  final DateTime createdAt;
  final int version;
}

/// A matched traversal returned by `GET /api/v1/analytics/segments/{id}/efforts`.
@immutable
class SegmentEffortItem {
  const SegmentEffortItem({
    required this.id,
    required this.segmentId,
    required this.activityId,
    required this.elapsedSeconds,
    required this.movingSeconds,
    required this.averageHr,
    required this.averagePower,
    required this.averageSpeed,
    required this.achievedAt,
  });

  factory SegmentEffortItem.fromJson(Map<String, dynamic> json) {
    return SegmentEffortItem(
      id: jsonRequiredString(json['id'], 'id'),
      segmentId: jsonRequiredString(json['segment_id'], 'segment_id'),
      activityId: jsonRequiredString(json['activity_id'], 'activity_id'),
      elapsedSeconds: _requireDouble(
        json['elapsed_seconds'],
        'elapsed_seconds',
      ),
      movingSeconds: _requireDouble(json['moving_seconds'], 'moving_seconds'),
      averageHr: jsonDouble(json['average_hr']),
      averagePower: jsonDouble(json['average_power']),
      averageSpeed: jsonDouble(json['average_speed']),
      achievedAt: jsonRequiredDateTime(json['achieved_at'], 'achieved_at'),
    );
  }

  final String id;
  final String segmentId;
  final String activityId;
  final double elapsedSeconds;
  final double movingSeconds;
  final double? averageHr;
  final double? averagePower;
  final double? averageSpeed;
  final DateTime achievedAt;
}

/// Response payload for `POST /api/v1/analytics/segments/{id}/rematch`.
@immutable
class SegmentRematchResult {
  const SegmentRematchResult({
    required this.segmentId,
    required this.effortsMatched,
  });

  factory SegmentRematchResult.fromJson(Map<String, dynamic> json) {
    return SegmentRematchResult(
      segmentId: jsonRequiredString(json['segment_id'], 'segment_id'),
      effortsMatched: _requireInt(json['efforts_matched'], 'efforts_matched'),
    );
  }

  final String segmentId;
  final int effortsMatched;
}

/// Single distance-threshold bin in an Eddington histogram.
@immutable
class EddingtonHistogramBin {
  const EddingtonHistogramBin({
    required this.distanceKm,
    required this.daysCompleted,
    required this.daysNeeded,
  });

  factory EddingtonHistogramBin.fromJson(Map<String, dynamic> json) {
    return EddingtonHistogramBin(
      distanceKm: _requireInt(json['distance_km'], 'distance_km'),
      daysCompleted: _requireInt(json['days_completed'], 'days_completed'),
      daysNeeded: _requireInt(json['days_needed'], 'days_needed'),
    );
  }

  final int distanceKm;
  final int daysCompleted;
  final int daysNeeded;
}

/// Response payload for `GET /api/v1/analytics/eddington`.
@immutable
class EddingtonData {
  const EddingtonData({
    required this.sportCategory,
    required this.eddingtonNumber,
    required this.daysNeededForNext,
    required this.totalActiveDays,
    required this.histogram,
  });

  factory EddingtonData.fromJson(Map<String, dynamic> json) {
    final rawHistogram = _requireList(json['histogram'], 'histogram');
    return EddingtonData(
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      eddingtonNumber: _requireInt(
        json['eddington_number'],
        'eddington_number',
      ),
      daysNeededForNext: _requireInt(
        json['days_needed_for_next'],
        'days_needed_for_next',
      ),
      totalActiveDays: _requireInt(
        json['total_active_days'],
        'total_active_days',
      ),
      histogram: [
        for (final item in rawHistogram)
          EddingtonHistogramBin.fromJson(_requireMap(item)),
      ],
    );
  }

  final String sportCategory;
  final int eddingtonNumber;
  final int daysNeededForNext;
  final int totalActiveDays;
  final List<EddingtonHistogramBin> histogram;
}

/// Daily activity totals in a calendar year summary.
@immutable
class CalendarDaySummary {
  const CalendarDaySummary({
    required this.date,
    required this.activityCount,
    required this.distanceM,
    required this.movingTimeS,
    required this.elevationGainM,
    required this.stressScore,
    required this.sports,
  });

  factory CalendarDaySummary.fromJson(Map<String, dynamic> json) {
    final rawSports = _requireList(json['sports'], 'sports');
    return CalendarDaySummary(
      date: jsonRequiredString(json['date'], 'date'),
      activityCount: _requireInt(json['activity_count'], 'activity_count'),
      distanceM: _requireDouble(json['distance_m'], 'distance_m'),
      movingTimeS: _requireDouble(json['moving_time_s'], 'moving_time_s'),
      elevationGainM: _requireDouble(
        json['elevation_gain_m'],
        'elevation_gain_m',
      ),
      stressScore: _requireDouble(json['stress_score'], 'stress_score'),
      sports: [
        for (final item in rawSports) jsonRequiredString(item, 'sports'),
      ],
    );
  }

  final String date;
  final int activityCount;
  final double distanceM;
  final double movingTimeS;
  final double elevationGainM;
  final double stressScore;
  final List<String> sports;
}

/// Response payload for `GET /api/v1/analytics/calendar`.
@immutable
class CalendarData {
  const CalendarData({
    required this.year,
    required this.sportCategory,
    required this.activeDays,
    required this.longestStreakDays,
    required this.currentStreakDays,
    required this.days,
  });

  factory CalendarData.fromJson(Map<String, dynamic> json) {
    final rawDays = _requireList(json['days'], 'days');
    return CalendarData(
      year: _requireInt(json['year'], 'year'),
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      activeDays: _requireInt(json['active_days'], 'active_days'),
      longestStreakDays: _requireInt(
        json['longest_streak_days'],
        'longest_streak_days',
      ),
      currentStreakDays: _requireInt(
        json['current_streak_days'],
        'current_streak_days',
      ),
      days: [
        for (final item in rawDays)
          CalendarDaySummary.fromJson(_requireMap(item)),
      ],
    );
  }

  final int year;
  final String sportCategory;
  final int activeDays;
  final int longestStreakDays;
  final int currentStreakDays;
  final List<CalendarDaySummary> days;
}

int _requireInt(Object? value, String field) {
  final parsed = jsonInt(value);
  if (parsed != null) return parsed;
  throw FormatException('Invalid required integer field: $field');
}

double _requireDouble(Object? value, String field) {
  final parsed = jsonDouble(value);
  if (parsed != null) return parsed;
  throw FormatException('Invalid required double field: $field');
}

List<Object?> _requireList(Object? value, String field) {
  if (value is List<Object?>) return value;
  throw FormatException('Invalid required list field: $field');
}

Map<String, dynamic> _requireMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const FormatException('Expected JSON object');
}

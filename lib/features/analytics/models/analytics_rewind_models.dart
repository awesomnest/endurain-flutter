import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

/// Per-sport yearly totals for the Year-in-Review summary.
@immutable
class RewindSportBreakdown {
  const RewindSportBreakdown({
    required this.sportCategory,
    required this.activityCount,
    required this.distanceM,
    required this.movingTimeS,
    required this.elevationGainM,
    required this.stressScore,
  });

  factory RewindSportBreakdown.fromJson(Map<String, dynamic> json) {
    return RewindSportBreakdown(
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      activityCount: _requireInt(json['activity_count'], 'activity_count'),
      distanceM: _requireDouble(json['distance_m'], 'distance_m'),
      movingTimeS: _requireDouble(json['moving_time_s'], 'moving_time_s'),
      elevationGainM: _requireDouble(
        json['elevation_gain_m'],
        'elevation_gain_m',
      ),
      stressScore: _requireDouble(json['stress_score'], 'stress_score'),
    );
  }

  final String sportCategory;
  final int activityCount;
  final double distanceM;
  final double movingTimeS;
  final double elevationGainM;
  final double stressScore;
}

/// Standout activity highlight in Year-in-Review.
@immutable
class RewindHighlight {
  const RewindHighlight({
    required this.activityId,
    required this.activityDate,
    required this.sportCategory,
    required this.value,
  });

  factory RewindHighlight.fromJson(Map<String, dynamic> json) {
    return RewindHighlight(
      activityId: jsonRequiredString(json['activity_id'], 'activity_id'),
      activityDate: jsonRequiredString(json['activity_date'], 'activity_date'),
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      value: _requireDouble(json['value'], 'value'),
    );
  }

  final String activityId;
  final String activityDate;
  final String sportCategory;
  final double value;
}

/// Response payload for `GET /api/v1/analytics/rewind`.
@immutable
class RewindData {
  const RewindData({
    required this.year,
    required this.totalActivities,
    required this.totalDistanceM,
    required this.totalMovingTimeS,
    required this.totalElevationGainM,
    required this.totalStressScore,
    required this.activeDays,
    required this.longestStreakDays,
    required this.mostActiveMonth,
    required this.bySport,
    required this.longestDistanceActivity,
    required this.biggestClimbActivity,
    required this.hardestEffortActivity,
    required this.peakCtl,
    required this.eddingtonRunKm,
    required this.eddingtonRideKm,
    required this.personalRecordsCount,
  });

  factory RewindData.fromJson(Map<String, dynamic> json) {
    final rawBySport = _requireList(json['by_sport'], 'by_sport');
    return RewindData(
      year: _requireInt(json['year'], 'year'),
      totalActivities: _requireInt(
        json['total_activities'],
        'total_activities',
      ),
      totalDistanceM: _requireDouble(
        json['total_distance_m'],
        'total_distance_m',
      ),
      totalMovingTimeS: _requireDouble(
        json['total_moving_time_s'],
        'total_moving_time_s',
      ),
      totalElevationGainM: _requireDouble(
        json['total_elevation_gain_m'],
        'total_elevation_gain_m',
      ),
      totalStressScore: _requireDouble(
        json['total_stress_score'],
        'total_stress_score',
      ),
      activeDays: _requireInt(json['active_days'], 'active_days'),
      longestStreakDays: _requireInt(
        json['longest_streak_days'],
        'longest_streak_days',
      ),
      mostActiveMonth: jsonInt(json['most_active_month']),
      bySport: [
        for (final item in rawBySport)
          RewindSportBreakdown.fromJson(_requireMap(item)),
      ],
      longestDistanceActivity: _optionalHighlight(
        json['longest_distance_activity'],
      ),
      biggestClimbActivity: _optionalHighlight(json['biggest_climb_activity']),
      hardestEffortActivity: _optionalHighlight(
        json['hardest_effort_activity'],
      ),
      peakCtl: _requireDouble(json['peak_ctl'], 'peak_ctl'),
      eddingtonRunKm: _requireInt(json['eddington_run_km'], 'eddington_run_km'),
      eddingtonRideKm: _requireInt(
        json['eddington_ride_km'],
        'eddington_ride_km',
      ),
      personalRecordsCount: _requireInt(
        json['personal_records_count'],
        'personal_records_count',
      ),
    );
  }

  final int year;
  final int totalActivities;
  final double totalDistanceM;
  final double totalMovingTimeS;
  final double totalElevationGainM;
  final double totalStressScore;
  final int activeDays;
  final int longestStreakDays;
  final int? mostActiveMonth;
  final List<RewindSportBreakdown> bySport;
  final RewindHighlight? longestDistanceActivity;
  final RewindHighlight? biggestClimbActivity;
  final RewindHighlight? hardestEffortActivity;
  final double peakCtl;
  final int eddingtonRunKm;
  final int eddingtonRideKm;
  final int personalRecordsCount;
}

RewindHighlight? _optionalHighlight(Object? value) {
  if (value == null) return null;
  return RewindHighlight.fromJson(_requireMap(value));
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

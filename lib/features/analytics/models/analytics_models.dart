import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

export 'package:endurain/features/analytics/models/analytics_extended_models.dart';
export 'package:endurain/features/analytics/models/athlete_settings_record.dart';

/// Top-level sections exposed in the Mobile Analytics screen.
enum AnalyticsSection {
  fitness,
  zones,
  progressions,
  heatmap,
  segments,
  rewind,
}

/// Sport category query filter accepted by analytics endpoints.
enum AnalyticsSportFilter {
  all('all'),
  run('run'),
  ride('ride'),
  swim('swim'),
  walk('walk'),
  other('other');

  const AnalyticsSportFilter(this.apiValue);

  final String apiValue;
}

/// Elevate-style training form classification derived from TSB (CTL - ATL).
enum AnalyticsFormZone {
  overload('overload'),
  optimal('optimal'),
  neutral('neutral'),
  fresh('fresh'),
  transition('transition');

  const AnalyticsFormZone(this.apiValue);

  final String apiValue;

  static AnalyticsFormZone fromApiValue(String value) {
    for (final zone in AnalyticsFormZone.values) {
      if (zone.apiValue == value) return zone;
    }
    return AnalyticsFormZone.neutral;
  }
}

/// Physiological metric for zone distribution queries.
enum AnalyticsZoneMetric {
  hr('hr'),
  power('power'),
  pace('pace');

  const AnalyticsZoneMetric(this.apiValue);

  final String apiValue;

  static AnalyticsZoneMetric fromApiValue(String value) {
    for (final metric in AnalyticsZoneMetric.values) {
      if (metric.apiValue == value) return metric;
    }
    return AnalyticsZoneMetric.hr;
  }
}

/// Cumulative metric tracked in year-over-year progression curves.
enum AnalyticsProgressionMetric {
  distance('distance'),
  time('time'),
  elapsedTime('elapsed_time'),
  elevation('elevation'),
  elevationLoss('elevation_loss'),
  count('count'),
  stress('stress'),
  calories('calories');

  const AnalyticsProgressionMetric(this.apiValue);

  final String apiValue;

  static AnalyticsProgressionMetric fromApiValue(String value) {
    for (final metric in AnalyticsProgressionMetric.values) {
      if (metric.apiValue == value) return metric;
    }
    return AnalyticsProgressionMetric.distance;
  }
}

/// Single day in the CTL/ATL/TSB fitness trend curve.
@immutable
class FitnessTrendPoint {
  const FitnessTrendPoint({
    required this.date,
    required this.stressScore,
    required this.ctl,
    required this.atl,
    required this.tsb,
    required this.formZone,
  });

  factory FitnessTrendPoint.fromJson(Map<String, dynamic> json) {
    return FitnessTrendPoint(
      date: jsonRequiredString(json['date'], 'date'),
      stressScore: _requireDouble(json['stress_score'], 'stress_score'),
      ctl: _requireDouble(json['ctl'], 'ctl'),
      atl: _requireDouble(json['atl'], 'atl'),
      tsb: _requireDouble(json['tsb'], 'tsb'),
      formZone: AnalyticsFormZone.fromApiValue(
        jsonRequiredString(json['form_zone'], 'form_zone'),
      ),
    );
  }

  final String date;
  final double stressScore;
  final double ctl;
  final double atl;
  final double tsb;
  final AnalyticsFormZone formZone;
}

/// Response payload for `GET /api/v1/analytics/fitness-trend`.
@immutable
class FitnessTrendData {
  const FitnessTrendData({
    required this.startDate,
    required this.endDate,
    required this.sportCategory,
    required this.currentCtl,
    required this.currentAtl,
    required this.currentTsb,
    required this.currentFormZone,
    required this.points,
  });

  factory FitnessTrendData.fromJson(Map<String, dynamic> json) {
    final rawPoints = _requireList(json['points'], 'points');
    return FitnessTrendData(
      startDate: jsonRequiredString(json['start_date'], 'start_date'),
      endDate: jsonRequiredString(json['end_date'], 'end_date'),
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      currentCtl: _requireDouble(json['current_ctl'], 'current_ctl'),
      currentAtl: _requireDouble(json['current_atl'], 'current_atl'),
      currentTsb: _requireDouble(json['current_tsb'], 'current_tsb'),
      currentFormZone: AnalyticsFormZone.fromApiValue(
        jsonRequiredString(json['current_form_zone'], 'current_form_zone'),
      ),
      points: [
        for (final item in rawPoints)
          FitnessTrendPoint.fromJson(_requireMap(item)),
      ],
    );
  }

  final String startDate;
  final String endDate;
  final String sportCategory;
  final double currentCtl;
  final double currentAtl;
  final double currentTsb;
  final AnalyticsFormZone currentFormZone;
  final List<FitnessTrendPoint> points;
}

/// Aggregated time spent in one physiological training zone.
@immutable
class ZoneDistributionBucket {
  const ZoneDistributionBucket({
    required this.zone,
    required this.label,
    required this.minValue,
    required this.maxValue,
    required this.seconds,
    required this.percentage,
  });

  factory ZoneDistributionBucket.fromJson(Map<String, dynamic> json) {
    return ZoneDistributionBucket(
      zone: _requireInt(json['zone'], 'zone'),
      label: jsonRequiredString(json['label'], 'label'),
      minValue: jsonDouble(json['min_value']),
      maxValue: jsonDouble(json['max_value']),
      seconds: _requireDouble(json['seconds'], 'seconds'),
      percentage: _requireDouble(json['percentage'], 'percentage'),
    );
  }

  final int zone;
  final String label;
  final double? minValue;
  final double? maxValue;
  final double seconds;
  final double percentage;
}

/// Response payload for `GET /api/v1/analytics/zones`.
@immutable
class ZoneDistributionData {
  const ZoneDistributionData({
    required this.metric,
    required this.sportCategory,
    required this.days,
    required this.totalSeconds,
    required this.zones,
  });

  factory ZoneDistributionData.fromJson(Map<String, dynamic> json) {
    final rawZones = _requireList(json['zones'], 'zones');
    return ZoneDistributionData(
      metric: AnalyticsZoneMetric.fromApiValue(
        jsonRequiredString(json['metric'], 'metric'),
      ),
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      days: _requireInt(json['days'], 'days'),
      totalSeconds: _requireDouble(json['total_seconds'], 'total_seconds'),
      zones: [
        for (final item in rawZones)
          ZoneDistributionBucket.fromJson(_requireMap(item)),
      ],
    );
  }

  final AnalyticsZoneMetric metric;
  final String sportCategory;
  final int days;
  final double totalSeconds;
  final List<ZoneDistributionBucket> zones;
}

/// Cumulative metric value at one day of a calendar year.
@immutable
class YearProgressionPoint {
  const YearProgressionPoint({
    required this.dayOfYear,
    required this.cumulativeValue,
  });

  factory YearProgressionPoint.fromJson(Map<String, dynamic> json) {
    return YearProgressionPoint(
      dayOfYear: _requireInt(json['day_of_year'], 'day_of_year'),
      cumulativeValue: _requireDouble(
        json['cumulative_value'],
        'cumulative_value',
      ),
    );
  }

  final int dayOfYear;
  final double cumulativeValue;
}

/// Cumulative progression curve for a single calendar year.
@immutable
class YearProgressionSeries {
  const YearProgressionSeries({
    required this.year,
    required this.totalValue,
    required this.points,
  });

  factory YearProgressionSeries.fromJson(Map<String, dynamic> json) {
    final rawPoints = _requireList(json['points'], 'points');
    return YearProgressionSeries(
      year: _requireInt(json['year'], 'year'),
      totalValue: _requireDouble(json['total_value'], 'total_value'),
      points: [
        for (final item in rawPoints)
          YearProgressionPoint.fromJson(_requireMap(item)),
      ],
    );
  }

  final int year;
  final double totalValue;
  final List<YearProgressionPoint> points;
}

/// Response payload for `GET /api/v1/analytics/year-progressions`.
@immutable
class YearProgressionsData {
  const YearProgressionsData({
    required this.metric,
    required this.sportCategory,
    required this.years,
  });

  factory YearProgressionsData.fromJson(Map<String, dynamic> json) {
    final rawYears = _requireList(json['years'], 'years');
    return YearProgressionsData(
      metric: AnalyticsProgressionMetric.fromApiValue(
        jsonRequiredString(json['metric'], 'metric'),
      ),
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      years: [
        for (final item in rawYears)
          YearProgressionSeries.fromJson(_requireMap(item)),
      ],
    );
  }

  final AnalyticsProgressionMetric metric;
  final String sportCategory;
  final List<YearProgressionSeries> years;
}

/// A single best distance or peak power effort from one activity.
@immutable
class BestEffortItem {
  const BestEffortItem({
    required this.id,
    required this.activityId,
    required this.sportCategory,
    required this.effortKey,
    required this.elapsedSeconds,
    required this.averagePower,
    required this.distanceM,
    required this.achievedAt,
  });

  factory BestEffortItem.fromJson(Map<String, dynamic> json) {
    return BestEffortItem(
      id: jsonRequiredString(json['id'], 'id'),
      activityId: jsonRequiredString(json['activity_id'], 'activity_id'),
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      effortKey: jsonRequiredString(json['effort_key'], 'effort_key'),
      elapsedSeconds: _requireDouble(
        json['elapsed_seconds'],
        'elapsed_seconds',
      ),
      averagePower: jsonDouble(json['average_power']),
      distanceM: _requireDouble(json['distance_m'], 'distance_m'),
      achievedAt: jsonRequiredDateTime(json['achieved_at'], 'achieved_at'),
    );
  }

  final String id;
  final String activityId;
  final String sportCategory;
  final String effortKey;
  final double elapsedSeconds;
  final double? averagePower;
  final double distanceM;
  final DateTime achievedAt;
}

/// Personal record and top effort history for one target effort.
@immutable
class BestEffortRecord {
  const BestEffortRecord({
    required this.sportCategory,
    required this.effortKey,
    required this.best,
    required this.history,
  });

  factory BestEffortRecord.fromJson(Map<String, dynamic> json) {
    final rawHistory = _requireList(json['history'], 'history');
    return BestEffortRecord(
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      effortKey: jsonRequiredString(json['effort_key'], 'effort_key'),
      best: BestEffortItem.fromJson(_requireMap(json['best'])),
      history: [
        for (final item in rawHistory)
          BestEffortItem.fromJson(_requireMap(item)),
      ],
    );
  }

  final String sportCategory;
  final String effortKey;
  final BestEffortItem best;
  final List<BestEffortItem> history;
}

/// Response payload for `GET /api/v1/analytics/best-efforts`.
@immutable
class BestEffortsData {
  const BestEffortsData({required this.sportCategory, required this.records});

  factory BestEffortsData.fromJson(Map<String, dynamic> json) {
    final rawRecords = _requireList(json['records'], 'records');
    return BestEffortsData(
      sportCategory: jsonRequiredString(
        json['sport_category'],
        'sport_category',
      ),
      records: [
        for (final item in rawRecords)
          BestEffortRecord.fromJson(_requireMap(item)),
      ],
    );
  }

  final String sportCategory;
  final List<BestEffortRecord> records;
}

/// Response payload for `POST /api/v1/analytics/recompute`.
@immutable
class RecomputeResult {
  const RecomputeResult({
    required this.activitiesProcessed,
    required this.segmentsMatched,
  });

  factory RecomputeResult.fromJson(Map<String, dynamic> json) {
    return RecomputeResult(
      activitiesProcessed: _requireInt(
        json['activities_processed'],
        'activities_processed',
      ),
      segmentsMatched: _requireInt(
        json['segments_matched'],
        'segments_matched',
      ),
    );
  }

  final int activitiesProcessed;
  final int segmentsMatched;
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

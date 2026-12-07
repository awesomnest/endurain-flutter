import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

/// Effective-dated physiological threshold profile returned by
/// `/api/v1/analytics/athlete-settings`.
@immutable
class AthleteSettingsRecord {
  const AthleteSettingsRecord({
    required this.id,
    required this.effectiveFrom,
    required this.maxHr,
    required this.restingHr,
    required this.lthr,
    required this.ftpWatts,
    required this.runningThresholdPaceSecKm,
    required this.weightKg,
    required this.version,
  });

  factory AthleteSettingsRecord.fromJson(Map<String, dynamic> json) {
    return AthleteSettingsRecord(
      id: jsonRequiredString(json['id'], 'id'),
      effectiveFrom: jsonRequiredString(
        json['effective_from'],
        'effective_from',
      ),
      maxHr: _requireInt(json['max_hr'], 'max_hr'),
      restingHr: _requireInt(json['resting_hr'], 'resting_hr'),
      lthr: jsonInt(json['lthr']),
      ftpWatts: jsonInt(json['ftp_watts']),
      runningThresholdPaceSecKm: jsonInt(json['running_threshold_pace_sec_km']),
      weightKg: jsonDouble(json['weight_kg']),
      version: jsonInt(json['version']) ?? 1,
    );
  }

  final String id;
  final String effectiveFrom;
  final int maxHr;
  final int restingHr;
  final int? lthr;
  final int? ftpWatts;
  final int? runningThresholdPaceSecKm;
  final double? weightKg;
  final int version;
}

int _requireInt(Object? value, String field) {
  final parsed = jsonInt(value);
  if (parsed != null) return parsed;
  throw FormatException('Invalid required integer field: $field');
}

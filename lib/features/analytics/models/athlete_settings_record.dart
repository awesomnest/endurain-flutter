import 'dart:convert';
import 'dart:math' as math;

import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

/// Single physiological training zone bound matching backend `ZoneBound`
/// (`{"name": ..., "min": ..., "max": ...}`).
@immutable
class ZoneBoundModel {
  const ZoneBoundModel({required this.name, this.min, this.max});

  factory ZoneBoundModel.fromJson(Map<String, dynamic> json) {
    return ZoneBoundModel(
      name: jsonRequiredString(json['name'], 'name'),
      min: jsonDouble(json['min']),
      max: jsonDouble(json['max']),
    );
  }

  final String name;
  final double? min;
  final double? max;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'min': min,
    'max': max,
  };

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ZoneBoundModel &&
            other.name == name &&
            other.min == min &&
            other.max == max;
  }

  @override
  int get hashCode => Object.hash(name, min, max);
}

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
    this.hrZones,
    this.powerZones,
    this.paceZones,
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
      hrZones: _parseZoneList(json['hr_zones_json']),
      powerZones: _parseZoneList(json['power_zones_json']),
      paceZones: _parseZoneList(json['pace_zones_json']),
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
  final List<ZoneBoundModel>? hrZones;
  final List<ZoneBoundModel>? powerZones;
  final List<ZoneBoundModel>? paceZones;

  bool get hasCustomHrZones => hrZones != null && hrZones!.isNotEmpty;
  bool get hasCustomPowerZones => powerZones != null && powerZones!.isNotEmpty;
  bool get hasCustomPaceZones => paceZones != null && paceZones!.isNotEmpty;
}

/// Computes 5 standard Heart Rate zones (in bpm) anchored to [lthr] when
/// provided, or Karvonen Heart Rate Reserve (`maxHr - restingHr`) otherwise.
List<ZoneBoundModel> defaultHrZones(int maxHr, int restingHr, {int? lthr}) {
  final safeMax = math.max(100, maxHr);
  final safeRest = math.min(safeMax - 10, math.max(25, restingHr));

  final double z1Max;
  final double z2Max;
  final double z3Max;
  final double z4Max;
  if (lthr != null && lthr > safeRest && lthr <= safeMax) {
    z1Max = (lthr * 0.81).roundToDouble();
    z2Max = (lthr * 0.89).roundToDouble();
    z3Max = (lthr * 0.93).roundToDouble();
    z4Max = lthr.toDouble();
  } else {
    final hrr = safeMax - safeRest;
    z1Max = (safeRest + hrr * 0.60).roundToDouble();
    z2Max = (safeRest + hrr * 0.70).roundToDouble();
    z3Max = (safeRest + hrr * 0.80).roundToDouble();
    z4Max = (safeRest + hrr * 0.90).roundToDouble();
  }

  return List<ZoneBoundModel>.unmodifiable(<ZoneBoundModel>[
    ZoneBoundModel(name: 'Z1 Recovery', min: null, max: z1Max),
    ZoneBoundModel(name: 'Z2 Aerobic', min: z1Max, max: z2Max),
    ZoneBoundModel(name: 'Z3 Tempo', min: z2Max, max: z3Max),
    ZoneBoundModel(name: 'Z4 Threshold', min: z3Max, max: z4Max),
    ZoneBoundModel(name: 'Z5 Anaerobic', min: z4Max, max: safeMax.toDouble()),
  ]);
}

/// Computes 7 standard Coggan cycling Power zones (in watts) from [ftpWatts].
List<ZoneBoundModel> defaultPowerZones(int ftpWatts) {
  final ftp = math.max(50, ftpWatts);
  final z1Max = (ftp * 0.55).roundToDouble();
  final z2Max = (ftp * 0.75).roundToDouble();
  final z3Max = (ftp * 0.90).roundToDouble();
  final z4Max = (ftp * 1.05).roundToDouble();
  final z5Max = (ftp * 1.20).roundToDouble();
  final z6Max = (ftp * 1.50).roundToDouble();

  return List<ZoneBoundModel>.unmodifiable(<ZoneBoundModel>[
    ZoneBoundModel(name: 'Z1 Active Recovery', min: null, max: z1Max),
    ZoneBoundModel(name: 'Z2 Endurance', min: z1Max, max: z2Max),
    ZoneBoundModel(name: 'Z3 Tempo', min: z2Max, max: z3Max),
    ZoneBoundModel(name: 'Z4 Threshold', min: z3Max, max: z4Max),
    ZoneBoundModel(name: 'Z5 VO2 Max', min: z4Max, max: z5Max),
    ZoneBoundModel(name: 'Z6 Anaerobic', min: z5Max, max: z6Max),
    ZoneBoundModel(name: 'Z7 Neuromuscular', min: z6Max, max: null),
  ]);
}

/// Computes 5 standard running Pace zones (in sec/km, where lower values are
/// faster) anchored to [thresholdPaceSecKm].
List<ZoneBoundModel> defaultPaceZones(int thresholdPaceSecKm) {
  final t = math.max(120, thresholdPaceSecKm);
  final recoveryFloor = (t * 1.29).roundToDouble();
  final easyFast = (t * 1.14).roundToDouble();
  final tempoFast = (t * 1.06).roundToDouble();
  final thresholdFast = (t * 0.99).roundToDouble();

  return List<ZoneBoundModel>.unmodifiable(<ZoneBoundModel>[
    ZoneBoundModel(name: 'Z1 Recovery', min: recoveryFloor, max: null),
    ZoneBoundModel(name: 'Z2 Easy', min: easyFast, max: recoveryFloor),
    ZoneBoundModel(name: 'Z3 Tempo', min: tempoFast, max: easyFast),
    ZoneBoundModel(name: 'Z4 Threshold', min: thresholdFast, max: tempoFast),
    ZoneBoundModel(name: 'Z5 VO2 Max', min: null, max: thresholdFast),
  ]);
}

/// Formats seconds per kilometer as `m:ss` (e.g., `255` -> `'4:15'`).
String formatPaceInputMmSs(double secPerKm) {
  final total = secPerKm.round();
  if (total <= 0) return '';
  final minutes = total ~/ 60;
  final seconds = (total % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

/// Parses either `M:SS` (e.g., `'4:15'`) or raw integer seconds (`'255'`).
int? parsePaceInputSecPerKm(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final direct = int.tryParse(trimmed);
  if (direct != null) return direct;
  final parts = trimmed.split(':');
  if (parts.length != 2) return null;
  final minutes = int.tryParse(parts[0].trim());
  final seconds = int.tryParse(parts[1].trim());
  if (minutes == null ||
      seconds == null ||
      minutes < 0 ||
      seconds < 0 ||
      seconds >= 60) {
    return null;
  }
  return minutes * 60 + seconds;
}

List<ZoneBoundModel>? _parseZoneList(Object? raw) {
  if (raw == null) return null;
  Object? decoded = raw;
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      return null;
    }
  }
  if (decoded is! List<Object?>) return null;
  final result = <ZoneBoundModel>[];
  for (final item in decoded) {
    if (item is Map<String, dynamic>) {
      result.add(ZoneBoundModel.fromJson(item));
    } else if (item is Map) {
      result.add(
        ZoneBoundModel.fromJson(item.map((k, v) => MapEntry(k.toString(), v))),
      );
    }
  }
  return result.isEmpty ? null : List<ZoneBoundModel>.unmodifiable(result);
}

int _requireInt(Object? value, String field) {
  final parsed = jsonInt(value);
  if (parsed != null) return parsed;
  throw FormatException('Invalid required integer field: $field');
}

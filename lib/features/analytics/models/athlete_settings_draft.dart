import 'package:endurain/features/analytics/models/athlete_settings_record.dart';
import 'package:flutter/foundation.dart';

/// Validated values entered in `AthleteSettingsEditorScreen`.
@immutable
class AthleteSettingsDraft {
  const AthleteSettingsDraft({
    required this.effectiveFrom,
    required this.maxHr,
    required this.restingHr,
    required this.lthr,
    required this.ftpWatts,
    required this.runningThresholdPaceSecKm,
    required this.weightKg,
    this.hrZones,
    this.powerZones,
    this.paceZones,
  });

  final String effectiveFrom;
  final int maxHr;
  final int restingHr;
  final int? lthr;
  final int? ftpWatts;
  final int? runningThresholdPaceSecKm;
  final double? weightKg;
  final List<ZoneBoundModel>? hrZones;
  final List<ZoneBoundModel>? powerZones;
  final List<ZoneBoundModel>? paceZones;
}

/// Raw text values for a single editable zone row prior to validation.
@immutable
class RawZoneBoundInput {
  const RawZoneBoundInput({
    required this.name,
    required this.minText,
    required this.maxText,
  });

  final String name;
  final String minText;
  final String maxText;
}

final RegExp _isoDatePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Parses and validates all athlete threshold & custom zone inputs from
/// `AthleteSettingsEditorScreen`.
({String? error, AthleteSettingsDraft? draft}) validateAthleteSettingsInput({
  required String effectiveFromText,
  required String maxHrText,
  required String restingHrText,
  required String lthrText,
  required String ftpText,
  required String paceText,
  required String weightText,
  required List<RawZoneBoundInput> hrZoneInputs,
  required List<RawZoneBoundInput> powerZoneInputs,
  required List<RawZoneBoundInput> paceZoneInputs,
}) {
  final effectiveFrom = effectiveFromText.trim();
  if (!_isoDatePattern.hasMatch(effectiveFrom) ||
      DateTime.tryParse(effectiveFrom) == null) {
    return (error: 'Use YYYY-MM-DD for Effective From.', draft: null);
  }

  final maxHr = int.tryParse(maxHrText.trim());
  if (maxHr == null || maxHr < 100 || maxHr > 250) {
    return (error: 'Max HR must be between 100 and 250 bpm.', draft: null);
  }

  final restingHr = int.tryParse(restingHrText.trim());
  if (restingHr == null || restingHr < 25 || restingHr > 150) {
    return (error: 'Resting HR must be between 25 and 150 bpm.', draft: null);
  }
  if (restingHr >= maxHr) {
    return (error: 'Resting HR must be lower than Max HR.', draft: null);
  }

  final trimmedLthr = lthrText.trim();
  final lthr = trimmedLthr.isEmpty ? null : int.tryParse(trimmedLthr);
  if (trimmedLthr.isNotEmpty &&
      (lthr == null ||
          lthr < 80 ||
          lthr > 240 ||
          lthr <= restingHr ||
          lthr > maxHr)) {
    return (
      error: 'LTHR must be between Resting HR and Max HR (80-240 bpm).',
      draft: null,
    );
  }

  final trimmedFtp = ftpText.trim();
  final ftpWatts = trimmedFtp.isEmpty ? null : int.tryParse(trimmedFtp);
  if (trimmedFtp.isNotEmpty &&
      (ftpWatts == null || ftpWatts < 50 || ftpWatts > 1000)) {
    return (error: 'FTP must be between 50 and 1000 W.', draft: null);
  }

  final trimmedPace = paceText.trim();
  final paceSecKm = trimmedPace.isEmpty
      ? null
      : parsePaceInputSecPerKm(trimmedPace);
  if (trimmedPace.isNotEmpty &&
      (paceSecKm == null || paceSecKm < 120 || paceSecKm > 900)) {
    return (
      error: 'Threshold pace must be 120-900 sec/km (or M:SS like 4:15).',
      draft: null,
    );
  }

  final trimmedWeight = weightText.trim();
  final weightKg = trimmedWeight.isEmpty
      ? null
      : double.tryParse(trimmedWeight);
  if (trimmedWeight.isNotEmpty &&
      (weightKg == null || weightKg < 20.0 || weightKg > 300.0)) {
    return (error: 'Weight must be between 20 and 300 kg.', draft: null);
  }

  final hrResult = _parseZones(hrZoneInputs, label: 'HR', isPace: false);
  if (hrResult.error != null) return (error: hrResult.error, draft: null);

  final powerResult = _parseZones(
    powerZoneInputs,
    label: 'Power',
    isPace: false,
  );
  if (powerResult.error != null) return (error: powerResult.error, draft: null);

  final paceResult = _parseZones(paceZoneInputs, label: 'Pace', isPace: true);
  if (paceResult.error != null) return (error: paceResult.error, draft: null);

  return (
    error: null,
    draft: AthleteSettingsDraft(
      effectiveFrom: effectiveFrom,
      maxHr: maxHr,
      restingHr: restingHr,
      lthr: lthr,
      ftpWatts: ftpWatts,
      runningThresholdPaceSecKm: paceSecKm,
      weightKg: weightKg,
      hrZones: hrResult.zones,
      powerZones: powerResult.zones,
      paceZones: paceResult.zones,
    ),
  );
}

({String? error, List<ZoneBoundModel>? zones}) _parseZones(
  List<RawZoneBoundInput> inputs, {
  required String label,
  required bool isPace,
}) {
  if (inputs.isEmpty) {
    return (error: null, zones: null);
  }
  final parsed = <ZoneBoundModel>[];
  for (final row in inputs) {
    final minText = row.minText.trim();
    final maxText = row.maxText.trim();
    double? minVal;
    double? maxVal;
    if (minText.isNotEmpty) {
      minVal = isPace
          ? parsePaceInputSecPerKm(minText)?.toDouble()
          : double.tryParse(minText);
      if (minVal == null || !minVal.isFinite || minVal < 0) {
        return (error: 'Invalid min value in $label ${row.name}.', zones: null);
      }
    }
    if (maxText.isNotEmpty) {
      maxVal = isPace
          ? parsePaceInputSecPerKm(maxText)?.toDouble()
          : double.tryParse(maxText);
      if (maxVal == null || !maxVal.isFinite || maxVal < 0) {
        return (error: 'Invalid max value in $label ${row.name}.', zones: null);
      }
    }
    if (minVal != null && maxVal != null && minVal > maxVal) {
      return (error: '$label ${row.name} min must be ≤ max.', zones: null);
    }
    parsed.add(ZoneBoundModel(name: row.name, min: minVal, max: maxVal));
  }
  return (error: null, zones: List<ZoneBoundModel>.unmodifiable(parsed));
}

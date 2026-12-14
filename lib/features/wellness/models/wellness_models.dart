/// Interval windows supported by `/api/v1/health/*/chart`.
enum WellnessInterval {
  last7Days,
  last30Days,
  last90Days,
  lastYear,
  allTime;

  String get apiValue => switch (this) {
    WellnessInterval.last7Days => 'last_7_days',
    WellnessInterval.last30Days => 'last_30_days',
    WellnessInterval.last90Days => 'last_90_days',
    WellnessInterval.lastYear => 'last_year',
    WellnessInterval.allTime => 'all_time',
  };

  String get label => switch (this) {
    WellnessInterval.last7Days => '7D',
    WellnessInterval.last30Days => '30D',
    WellnessInterval.last90Days => '90D',
    WellnessInterval.lastYear => '1Y',
    WellnessInterval.allTime => 'All',
  };
}

/// Metrics displayed on the interactive Wellness trend chart.
enum WellnessMetric {
  steps('Steps'),
  sleep('Sleep'),
  restingHr('Resting HR'),
  weight('Weight'),
  water('Water');

  const WellnessMetric(this.label);

  final String label;
}

class WellnessChartPoint {
  const WellnessChartPoint({required this.date, required this.value});

  final String date;
  final double value;

  factory WellnessChartPoint.fromJson(Map<String, dynamic> json) {
    return WellnessChartPoint(
      date: (json['date'] ?? '').toString(),
      value: _asDouble(json['value']) ?? 0,
    );
  }
}

class WellnessStepsRecord {
  const WellnessStepsRecord({
    required this.date,
    required this.steps,
    required this.source,
  });

  final String date;
  final int steps;
  final String source;

  factory WellnessStepsRecord.fromJson(Map<String, dynamic> json) {
    return WellnessStepsRecord(
      date: (json['date'] ?? '').toString(),
      steps: _asInt(json['steps']) ?? 0,
      source: (json['source'] ?? 'manual').toString(),
    );
  }
}

class WellnessSleepStage {
  const WellnessSleepStage({
    required this.stageType,
    required this.durationSeconds,
  });

  final String stageType;
  final int durationSeconds;

  factory WellnessSleepStage.fromJson(Map<String, dynamic> json) {
    return WellnessSleepStage(
      stageType: (json['stage_type'] ?? 'light').toString(),
      durationSeconds: _asInt(json['duration_seconds']) ?? 0,
    );
  }
}

class WellnessSleepRecord {
  const WellnessSleepRecord({
    required this.id,
    required this.date,
    required this.source,
    this.sleepStartLocal,
    this.sleepEndLocal,
    this.totalSleepSeconds,
    this.deepSleepSeconds,
    this.lightSleepSeconds,
    this.remSleepSeconds,
    this.awakeSleepSeconds,
    this.napTimeSeconds,
    this.sleepScoreOverall,
    this.restingHeartRate,
    this.avgHeartRate,
    this.minHeartRate,
    this.maxHeartRate,
    this.awakeCount,
    this.stages = const <WellnessSleepStage>[],
  });

  final String id;
  final String date;
  final String source;
  final String? sleepStartLocal;
  final String? sleepEndLocal;
  final int? totalSleepSeconds;
  final int? deepSleepSeconds;
  final int? lightSleepSeconds;
  final int? remSleepSeconds;
  final int? awakeSleepSeconds;
  final int? napTimeSeconds;
  final int? sleepScoreOverall;
  final int? restingHeartRate;
  final int? avgHeartRate;
  final int? minHeartRate;
  final int? maxHeartRate;
  final int? awakeCount;
  final List<WellnessSleepStage> stages;

  factory WellnessSleepRecord.fromJson(Map<String, dynamic> json) {
    final rawStages = json['sleep_stages'];
    final parsedStages = <WellnessSleepStage>[
      if (rawStages is List)
        for (final item in rawStages)
          if (item is Map)
            WellnessSleepStage.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
    ];
    return WellnessSleepRecord(
      id: (json['id'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      source: (json['source'] ?? 'manual').toString(),
      sleepStartLocal: json['sleep_start_time_local']?.toString(),
      sleepEndLocal: json['sleep_end_time_local']?.toString(),
      totalSleepSeconds: _asInt(json['total_sleep_seconds']),
      deepSleepSeconds: _asInt(json['deep_sleep_seconds']),
      lightSleepSeconds: _asInt(json['light_sleep_seconds']),
      remSleepSeconds: _asInt(json['rem_sleep_seconds']),
      awakeSleepSeconds: _asInt(json['awake_sleep_seconds']),
      napTimeSeconds: _asInt(json['nap_time_seconds']),
      sleepScoreOverall: _asInt(json['sleep_score_overall']),
      restingHeartRate: _asInt(json['resting_heart_rate']),
      avgHeartRate: _asInt(json['avg_heart_rate']),
      minHeartRate: _asInt(json['min_heart_rate']),
      maxHeartRate: _asInt(json['max_heart_rate']),
      awakeCount: _asInt(json['awake_count']),
      stages: parsedStages,
    );
  }
}

class WellnessWeightRecord {
  const WellnessWeightRecord({
    required this.id,
    required this.date,
    required this.weightKg,
    required this.source,
    required this.version,
    this.bmi,
    this.bodyFatPercent,
  });

  final String id;
  final String date;
  final double weightKg;
  final String source;
  final int version;
  final double? bmi;
  final double? bodyFatPercent;

  factory WellnessWeightRecord.fromJson(Map<String, dynamic> json) {
    return WellnessWeightRecord(
      id: (json['id'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      weightKg: _asDouble(json['weight_kg']) ?? 0,
      source: (json['source'] ?? 'manual').toString(),
      version: _asInt(json['version']) ?? 1,
      bmi: _asDouble(json['bmi']),
      bodyFatPercent: _asDouble(json['body_fat_percent']),
    );
  }
}

class WellnessWaterRecord {
  const WellnessWaterRecord({
    required this.id,
    required this.date,
    required this.amountMl,
    required this.source,
    required this.version,
  });

  final String id;
  final String date;
  final double amountMl;
  final String source;
  final int version;

  factory WellnessWaterRecord.fromJson(Map<String, dynamic> json) {
    return WellnessWaterRecord(
      id: (json['id'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      amountMl: _asDouble(json['amount_ml']) ?? 0,
      source: (json['source'] ?? 'manual').toString(),
      version: _asInt(json['version']) ?? 1,
    );
  }
}

class WellnessTargets {
  const WellnessTargets({
    required this.version,
    this.steps,
    this.sleepSeconds,
    this.weightKg,
    this.waterMl,
  });

  final int version;
  final int? steps;
  final int? sleepSeconds;
  final double? weightKg;
  final double? waterMl;

  factory WellnessTargets.fromJson(Map<String, dynamic> json) {
    return WellnessTargets(
      version: _asInt(json['version']) ?? 1,
      steps: _asInt(json['steps']),
      sleepSeconds: _asInt(json['sleep_seconds']),
      weightKg: _asDouble(json['weight_kg']),
      waterMl: _asDouble(json['water_ml']),
    );
  }
}

int? _asInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw is String) return int.tryParse(raw);
  return null;
}

double? _asDouble(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw);
  return null;
}

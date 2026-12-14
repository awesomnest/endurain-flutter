/// One daily passive health batch (steps + nightly sleep) handed off from
/// the paired Wear OS watch via `/endurain/health_handoff/<hex>`.
class WatchHealthHandoff {
  const WatchHealthHandoff({required this.dayKey, required this.batch});

  /// Calendar date string (`YYYY-MM-DD`) identifying the day on the watch.
  final String dayKey;

  /// Ready-to-POST JSON body matching `POST /api/v1/health/sync/batch`.
  final Map<String, dynamic> batch;

  /// Parses one channel map `{'dayKey': '...', 'batch': {...}}`.
  /// Throws [FormatException] when required fields are missing or malformed.
  factory WatchHealthHandoff.fromChannelMap(Map<Object?, Object?> raw) {
    final dayKey = raw['dayKey'];
    final batchRaw = raw['batch'];
    if (dayKey is! String || dayKey.trim().isEmpty || batchRaw is! Map) {
      throw const FormatException('Malformed watch health handoff payload');
    }
    return WatchHealthHandoff(
      dayKey: dayKey.trim(),
      batch: _deepCastMap(batchRaw),
    );
  }

  static Map<String, dynamic> _deepCastMap(Map<Object?, Object?> source) {
    final result = <String, dynamic>{};
    for (final entry in source.entries) {
      if (entry.key is! String) continue;
      result[entry.key! as String] = _deepCastValue(entry.value);
    }
    return result;
  }

  static Object? _deepCastValue(Object? value) {
    if (value is Map) {
      return _deepCastMap(value);
    }
    if (value is List) {
      return value.map(_deepCastValue).toList(growable: false);
    }
    return value;
  }
}

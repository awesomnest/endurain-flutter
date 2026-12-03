import 'dart:typed_data';

import 'package:endurain/core/utils/json_parsing.dart';

/// One binary `.fit` workout handed over from Wear OS via
/// `/endurain/fit_handoff/<hex>`.
///
/// Unlike legacy GPX JSON handoffs, a binary `.fit` file may carry zero GPS
/// points (for example an indoor treadmill, spin, or strength workout) and
/// still be ingested and uploaded directly to the Endurain server.
class WatchFitHandoff {
  const WatchFitHandoff({
    required this.sessionId,
    required this.activityType,
    required this.startedAt,
    required this.endedAt,
    required this.elapsedSeconds,
    required this.distanceMeters,
    required this.pointCount,
    required this.fitBytes,
  });

  final String sessionId;
  final String activityType;
  final DateTime startedAt;
  final DateTime endedAt;
  final int elapsedSeconds;
  final double distanceMeters;
  final int pointCount;
  final Uint8List fitBytes;

  /// Parses one channel map produced by `WatchFitInbox.readChannelPayloads`.
  ///
  /// Throws [FormatException] when required metadata or binary bytes are
  /// missing or malformed.
  factory WatchFitHandoff.fromChannelMap(Map<dynamic, dynamic> map) {
    final sessionId = jsonRequiredString(map['session_id'], 'session_id');
    final startedAt = jsonRequiredDateTime(map['started_at'], 'started_at');
    final endedAt = jsonDateTime(map['ended_at']) ?? startedAt;
    final activityType = jsonString(map['activity_type']) ?? 'other';
    final elapsedSeconds = jsonInt(map['elapsed_seconds']) ?? 0;
    final distanceMeters = jsonDouble(map['distance_meters']) ?? 0.0;
    final pointCount = jsonInt(map['point_count']) ?? 0;

    final rawBytes = map['fit_bytes'];
    final Uint8List fitBytes;
    if (rawBytes is Uint8List) {
      fitBytes = rawBytes;
    } else if (rawBytes is List<int>) {
      fitBytes = Uint8List.fromList(rawBytes);
    } else {
      throw const FormatException('Missing watch FIT payload: fit_bytes');
    }

    return WatchFitHandoff(
      sessionId: sessionId,
      activityType: activityType,
      startedAt: startedAt,
      endedAt: endedAt,
      elapsedSeconds: elapsedSeconds < 0 ? 0 : elapsedSeconds,
      distanceMeters: distanceMeters < 0 ? 0.0 : distanceMeters,
      pointCount: pointCount < 0 ? 0 : pointCount,
      fitBytes: fitBytes,
    );
  }
}

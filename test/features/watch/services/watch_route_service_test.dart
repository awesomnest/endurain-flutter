import 'dart:convert';

import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_fit_handoff.dart';
import 'package:endurain/features/watch/models/watch_health_handoff.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_session_handoff.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/services/watch_route_service.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _RecordingRouteTransport implements WatchTransportAdapter {
  final Map<String, ({String name, String pointsJson})> pushed =
      <String, ({String name, String pointsJson})>{};
  final List<String> deleted = <String>[];

  @override
  Stream<WatchTransportEvent> get events => const Stream.empty();

  @override
  Future<WatchLinkStatus> linkStatus() async => WatchLinkStatus.connected;

  @override
  Future<WatchDeviceInfo?> watchInfo() async => null;

  @override
  Future<void> pushWearApk(String filePath) async {}

  @override
  Future<List<WatchSessionHandoff>> drainPendingHandoffs() async => const [];

  @override
  Future<void> acknowledgeHandoff(String sessionId) async {}

  @override
  Future<List<WatchFitHandoff>> drainPendingFitHandoffs() async => const [];

  @override
  Future<void> acknowledgeFitHandoff(String sessionId) async {}

  @override
  Future<List<WatchHealthHandoff>> drainPendingHealthHandoffs() async =>
      const [];

  @override
  Future<void> acknowledgeHealthHandoff(String dayKey) async {}

  @override
  Future<void> publishSettings(WatchSettings settings) async {}

  @override
  Future<void> pushRoute({
    required String id,
    required String name,
    required String pointsJson,
  }) async {
    pushed[id] = (name: name, pointsJson: pointsJson);
  }

  @override
  Future<void> deleteRoute(String id) async {
    deleted.add(id);
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  group('WatchRouteService', () {
    test('collapses collinear points down to endpoints', () {
      const points = <LatLng>[
        LatLng(41.0000, -8.0000),
        LatLng(41.0010, -8.0000),
        LatLng(41.0020, -8.0000),
        LatLng(41.0030, -8.0000),
        LatLng(41.0040, -8.0000),
      ];

      final simplified = WatchRouteService.simplify(
        points,
        toleranceMeters: 10.0,
      );

      expect(simplified, [points.first, points.last]);
    });

    test('preserves significant bends while dropping minor jitter', () {
      const points = <LatLng>[
        LatLng(41.0000, -8.0000),
        LatLng(41.0010, -8.00001),
        LatLng(41.0020, -8.0050), // ~420 m lateral detour
        LatLng(41.0030, -8.00001),
        LatLng(41.0040, -8.0000),
      ];

      final simplified = WatchRouteService.simplify(
        points,
        toleranceMeters: 15.0,
      );

      expect(simplified, contains(points[2]));
      expect(simplified.first, points.first);
      expect(simplified.last, points.last);
    });

    test('respects maxPoints cap on dense zigzag routes', () {
      final dense = <LatLng>[
        for (var i = 0; i < 600; i++)
          LatLng(41.0 + i * 0.0005, -8.0 + (i.isEven ? 0.002 : -0.002)),
      ];

      final simplified = WatchRouteService.simplify(
        dense,
        toleranceMeters: 1.0,
        maxPoints: 50,
      );

      expect(simplified.length, lessThanOrEqualTo(50));
      expect(simplified.first, dense.first);
      expect(simplified.last, dense.last);
    });

    test('parses GPX, simplifies, pushes encoded JSON, and deletes', () async {
      final transport = _RecordingRouteTransport();
      final service = WatchRouteService(transport: transport);
      const gpx = '''
<gpx version="1.1">
  <trk><trkseg>
    <trkpt lat="41.100000" lon="-8.600000" />
    <trkpt lat="41.101000" lon="-8.600000" />
    <trkpt lat="41.102000" lon="-8.600000" />
    <trkpt lat="41.102000" lon="-8.590000" />
  </trkseg></trk>
</gpx>
''';

      final count = await service.pushGpxRoute(
        id: 'act-1',
        name: 'Morning Run',
        gpx: gpx,
      );

      expect(count, 3);
      final sent = transport.pushed['act-1'];
      expect(sent, isNotNull);
      expect(sent!.name, 'Morning Run');
      final decoded = jsonDecode(sent.pointsJson) as List<dynamic>;
      expect(decoded, [
        [41.1, -8.6],
        [41.102, -8.6],
        [41.102, -8.59],
      ]);

      await service.deleteRoute('act-1');
      expect(transport.deleted, ['act-1']);
    });

    test('throws FormatException when GPX has no valid points', () async {
      final service = WatchRouteService(transport: _RecordingRouteTransport());

      await expectLater(
        service.pushGpxRoute(id: 'empty', name: 'Empty', gpx: '<gpx />'),
        throwsFormatException,
      );
    });
  });
}

import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_activity_feed_service.dart';

void main() {
  group('ActivityFeedSlice.fromJson', () {
    test('parses items, attaches owners from users map, and resolves URLs', () {
      final json = <String, dynamic>{
        'num_records': 20,
        'next_cursor': 'opaque-cursor-1',
        'users': <String, dynamic>{
          'user-1': <String, dynamic>{
            'id': 'user-1',
            'name': 'Tadej Pogacar',
            'username': 'tadej',
            'city': 'Ljubljana',
            'photo_path': '/api/v1/users/user-1/photo?t=abc',
          },
        },
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'act-1',
            'user_id': 'user-1',
            'name': 'Col du Galibier',
            'description': 'High mountain tempo climb',
            'activity_type': 'ride',
            'start_time': '2026-07-14T08:30:00Z',
            'city': 'Valloire',
            'country': 'France',
            'visibility': 'public',
            'distance': 64500,
            'total_elapsed_time': 7500.0,
            'total_timer_time': 7200.0,
            'elevation_gain': 1850,
            'average_speed': 8.95,
            'average_hr': 158,
            'average_power': 310,
            'normalized_power': 332,
            'calories': 2100,
            'map_thumbnail_url': '/api/v1/activities/act-1/thumbnail?t=xyz',
            'tracker_manufacturer': 'Garmin',
            'tracker_model': 'Edge 1040',
          },
        ],
      };

      final slice = ActivityFeedSlice.fromJson(
        json,
        resolveAssetUrl: (raw) => ActivityFeedService.resolveAssetUrl(
          raw,
          origin: 'https://endurain.example.com/',
        ),
      );

      expect(slice.hasMore, isTrue);
      expect(slice.nextCursor, 'opaque-cursor-1');
      expect(slice.items, hasLength(1));

      final activity = slice.items.first;
      expect(activity.id, 'act-1');
      expect(activity.name, 'Col du Galibier');
      expect(activity.activityType, 'ride');
      expect(activity.distance, 64500);
      expect(activity.activeDurationSeconds, 7200.0);
      expect(activity.locationLabel, 'Valloire, France');
      expect(activity.deviceLabel, 'Garmin Edge 1040');
      expect(
        activity.mapThumbnailUrl,
        'https://endurain.example.com/api/v1/activities/act-1/thumbnail?t=xyz',
      );
      expect(activity.owner?.name, 'Tadej Pogacar');
      expect(activity.owner?.initials, 'TP');
      expect(
        activity.owner?.avatarUrl,
        'https://endurain.example.com/api/v1/users/user-1/photo?t=abc',
      );
    });

    test('handles hidden location and missing fields safely', () {
      final activity = ServerActivitySummary.fromJson(const <String, dynamic>{
        'id': 'act-2',
        'name': 'Morning Run',
        'activity_type': 'run',
        'distance': 10000,
        'city': 'Secret City',
        'country': 'Spain',
        'hide_location': true,
        'visibility': 2,
      });

      expect(activity.locationLabel, isNull);
      expect(activity.visibility, 'private');
      expect(activity.owner, isNull);
    });
  });

  group('ServerActivityDetail, Streams & Analytics', () {
    test('parses combined detail payload with private notes and laps', () {
      final detail = ServerActivityDetail.fromJson(const <String, dynamic>{
        'activity': <String, dynamic>{
          'id': 'act-10',
          'name': 'Track Intervals',
          'activity_type': 'track_run',
          'distance': 8000,
          'total_timer_time': 1920.0,
          'private_notes': 'Felt snappy on reps 5-8',
        },
        'owner': <String, dynamic>{
          'id': 'u-1',
          'name': 'Ana',
          'username': 'ana',
        },
        'laps': <String, dynamic>{
          'total': 2,
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'lap-1',
              'total_distance': 1000.0,
              'total_timer_time': 225.0,
              'enhanced_avg_pace': 0.225,
              'avg_heart_rate': 168,
              'avg_power': 340,
              'total_ascent': 5,
              'avg_cadence': 184,
            },
            <String, dynamic>{
              'id': 'lap-2',
              'total_distance': 1000.0,
              'total_timer_time': 220.0,
              'enhanced_avg_pace': 0.22,
              'avg_heart_rate': 174,
            },
          ],
        },
      });

      expect(detail.activity.privateNotes, 'Felt snappy on reps 5-8');
      expect(detail.owner?.name, 'Ana');
      expect(detail.laps, hasLength(2));
      expect(detail.laps.first.avgHeartRate, 168);
      expect(detail.laps.first.avgPower, 340);
      expect(detail.laps.first.avgCadence, 184);
    });

    test('parses all telemetry stream types with ISO and numeric time', () {
      final streams = ServerActivityStreams.fromJson(const <String, dynamic>{
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'stream_type': 'map',
            'stream_waypoints': <Map<String, dynamic>>[
              <String, dynamic>{'time': 0, 'lat': 46.0569, 'lon': 14.5058},
              <String, dynamic>{'time': 10, 'lat': 46.0575, 'lon': 14.5065},
            ],
          },
          <String, dynamic>{
            'stream_type': 'elevation',
            'stream_waypoints': <Map<String, dynamic>>[
              <String, dynamic>{'time': '2026-07-14T08:00:00Z', 'ele': 300.0},
              <String, dynamic>{'time': '2026-07-14T08:01:30Z', 'ele': 345.5},
            ],
          },
          <String, dynamic>{
            'stream_type': 'heart_rate',
            'stream_waypoints': <Map<String, dynamic>>[
              <String, dynamic>{'time': 0, 'hr': 135},
              <String, dynamic>{'time': 60, 'hr': 162},
            ],
          },
          <String, dynamic>{
            'stream_type': 2, // legacy stored int for power
            'stream_waypoints': <Map<String, dynamic>>[
              <String, dynamic>{'time': 0, 'power': 250},
              <String, dynamic>{'time': 60, 'power': 315},
            ],
          },
        ],
      });

      expect(streams.mapPoints, hasLength(2));
      expect(streams.elevation, hasLength(2));
      expect(streams.elevation.last.elapsedSeconds, 90.0);
      expect(streams.heartRate.last.value, 162.0);
      expect(streams.power.last.value, 315.0);
      expect(streams.availableMetrics, <ActivityStreamMetric>[
        ActivityStreamMetric.elevation,
        ActivityStreamMetric.heartRate,
        ActivityStreamMetric.power,
      ]);
    });

    test('parses Elevate analytics and decodes Google polyline', () {
      // Standard Google polyline example:
      // (38.5, -120.2), (40.7, -120.95), (43.252, -126.453)
      const encoded = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';
      final analytics = ServerActivityAnalytics.fromJson(
        const <String, dynamic>{
          'trimp': 142.4,
          'hrss': 88.2,
          'pss': 95.0,
          'stress_score': 95.0,
          'stress_source': 'power',
          'intensity_factor': 0.87,
          'hr_zones_seconds': <num>[300, 1200, 1800, 600, 120],
          'power_zones_seconds': <num>[400, 1000, 1400, 800, 300, 100, 20],
          'simplified_polyline': encoded,
        },
      );

      expect(analytics.stressScore, 95.0);
      expect(analytics.stressSource, 'power');
      expect(analytics.intensityFactor, 0.87);
      expect(analytics.hasHrZones, isTrue);
      expect(analytics.hasPowerZones, isTrue);
      expect(analytics.hasPaceZones, isFalse);

      final decoded = decodeGooglePolyline(analytics.simplifiedPolyline!);
      expect(decoded, hasLength(3));
      expect(decoded[0].latitude, closeTo(38.5, 1e-4));
      expect(decoded[0].longitude, closeTo(-120.2, 1e-4));
      expect(decoded[2].latitude, closeTo(43.252, 1e-4));
      expect(decoded[2].longitude, closeTo(-126.453, 1e-4));
      expect(decodeGooglePolyline(''), isEmpty);
    });
  });

  group('ActivityFeedService', () {
    test('returns null cleanly when analytics endpoint answers 404', () async {
      final api = StubApiClient((endpoint) async {
        throw const AppException(
          AppErrorCode.unexpectedResponseFormat,
          statusCode: 404,
        );
      });
      final service = ActivityFeedService(
        apiClient: api,
        readServerOrigin: () async => 'https://server.test',
      );

      final analytics = await service.getActivityAnalytics('missing-id');
      expect(analytics, isNull);
      expect(api.requestedEndpoints, <String>[
        '/api/v1/analytics/activities/missing-id',
      ]);
    });

    test('resolveAssetUrl preserves absolute URLs and resolves relative', () {
      expect(
        ActivityFeedService.resolveAssetUrl(
          'https://cdn.example.com/thumb.png',
          origin: 'https://api.example.com',
        ),
        'https://cdn.example.com/thumb.png',
      );
      expect(
        ActivityFeedService.resolveAssetUrl(
          '/api/v1/activities/1/thumbnail?t=123',
          origin: 'https://api.example.com/',
        ),
        'https://api.example.com/api/v1/activities/1/thumbnail?t=123',
      );
      expect(
        ActivityFeedService.resolveAssetUrl('/relative.png', origin: null),
        isNull,
      );
    });
  });
}

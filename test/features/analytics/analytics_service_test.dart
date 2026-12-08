import 'package:endurain/app/app_infrastructure.dart';
import 'package:endurain/app/modules/analytics_module.dart';
import 'package:endurain/app/modules/auth_module.dart';
import 'package:endurain/core/config/app_config.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient();

  final List<String> getEndpoints = <String>[];
  final List<String> postEndpoints = <String>[];
  final List<String> putEndpoints = <String>[];
  final List<String> deleteEndpoints = <String>[];
  Map<String, dynamic>? lastPostBody;
  Map<String, dynamic>? lastPutBody;
  Map<String, String>? lastPutHeaders;

  Map<String, dynamic> Function(String endpoint)? onGet;
  Map<String, dynamic> Function(String endpoint)? onPost;
  Map<String, dynamic> Function(String endpoint)? onPut;
  void Function(String endpoint)? onDelete;

  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    getEndpoints.add(endpoint);
    return onGet!(endpoint);
  }

  @override
  Future<Map<String, dynamic>> postJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    postEndpoints.add(endpoint);
    lastPostBody = body;
    return onPost!(endpoint);
  }

  @override
  Future<Map<String, dynamic>> putJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    putEndpoints.add(endpoint);
    lastPutBody = body;
    lastPutHeaders = extraHeaders;
    return onPut!(endpoint);
  }

  @override
  Future<void> delete(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    deleteEndpoints.add(endpoint);
    onDelete?.call(endpoint);
  }
}

void main() {
  late _FakeApiClient apiClient;
  late AnalyticsService service;

  setUp(() {
    apiClient = _FakeApiClient();
    service = AnalyticsService(apiClient: apiClient);
  });

  group('AnalyticsService endpoints & parsing', () {
    test(
      'getFitnessTrend queries endpoint and parses trend & form zones',
      () async {
        apiClient.onGet = (_) => <String, dynamic>{
          'start_date': '2026-01-01',
          'end_date': '2026-06-30',
          'sport_category': 'run',
          'current_ctl': 52.4,
          'current_atl': 48.1,
          'current_tsb': 4.3,
          'current_form_zone': 'optimal',
          'points': [
            {
              'date': '2026-06-29',
              'stress_score': 75,
              'ctl': 51.0,
              'atl': 47.0,
              'tsb': 4.0,
              'form_zone': 'fresh',
            },
            {
              'date': '2026-06-30',
              'stress_score': 60.5,
              'ctl': 52.4,
              'atl': 48.1,
              'tsb': 4.3,
              'form_zone': 'unknown_zone',
            },
          ],
        };

        final data = await service.getFitnessTrend(
          days: 90,
          sportCategory: AnalyticsSportFilter.run,
        );

        expect(
          apiClient.getEndpoints.single,
          '/api/v1/analytics/fitness-trend?days=90&sport_category=run',
        );
        expect(data.startDate, '2026-01-01');
        expect(data.endDate, '2026-06-30');
        expect(data.sportCategory, 'run');
        expect(data.currentCtl, 52.4);
        expect(data.currentAtl, 48.1);
        expect(data.currentTsb, 4.3);
        expect(data.currentFormZone, AnalyticsFormZone.optimal);
        expect(data.points, hasLength(2));
        expect(data.points[0].formZone, AnalyticsFormZone.fresh);
        expect(data.points[1].formZone, AnalyticsFormZone.neutral);
      },
    );

    test(
      'getZoneDistribution parses zones and falls back unknown metric',
      () async {
        apiClient.onGet = (_) => <String, dynamic>{
          'metric': 'power',
          'sport_category': 'ride',
          'days': 90,
          'total_seconds': 7200,
          'zones': [
            {
              'zone': 1,
              'label': 'Recovery',
              'min_value': null,
              'max_value': 140,
              'seconds': 3600,
              'percentage': 50.0,
            },
            {
              'zone': 2,
              'label': 'Endurance',
              'min_value': 140,
              'max_value': 200,
              'seconds': 3600,
              'percentage': 50.0,
            },
          ],
        };

        final data = await service.getZoneDistribution(
          days: 90,
          metric: AnalyticsZoneMetric.power,
          sportCategory: AnalyticsSportFilter.ride,
        );

        expect(
          apiClient.getEndpoints.single,
          '/api/v1/analytics/zones?days=90&metric=power&sport_category=ride',
        );
        expect(data.metric, AnalyticsZoneMetric.power);
        expect(data.totalSeconds, 7200);
        expect(data.zones, hasLength(2));
        expect(data.zones.first.minValue, isNull);
        expect(data.zones.first.maxValue, 140);
        expect(
          AnalyticsZoneMetric.fromApiValue('invalid'),
          AnalyticsZoneMetric.hr,
        );
      },
    );

    test(
      'getYearProgressions parses yearly series and metric fallback',
      () async {
        apiClient.onGet = (_) => <String, dynamic>{
          'metric': 'elevation',
          'sport_category': 'all',
          'years': [
            {
              'year': 2025,
              'total_value': 12500.0,
              'points': [
                {'day_of_year': 1, 'cumulative_value': 500},
                {'day_of_year': 180, 'cumulative_value': 12500},
              ],
            },
          ],
        };

        final data = await service.getYearProgressions(
          metric: AnalyticsProgressionMetric.elevation,
        );

        expect(
          apiClient.getEndpoints.single,
          '/api/v1/analytics/year-progressions?metric=elevation&sport_category=all',
        );
        expect(data.metric, AnalyticsProgressionMetric.elevation);
        expect(data.years.single.year, 2025);
        expect(data.years.single.points, hasLength(2));
        expect(
          AnalyticsProgressionMetric.fromApiValue('bogus'),
          AnalyticsProgressionMetric.distance,
        );
      },
    );

    test('getBestEfforts parses PR records and histories', () async {
      apiClient.onGet = (_) => <String, dynamic>{
        'sport_category': 'run',
        'records': [
          {
            'sport_category': 'run',
            'effort_key': '5k',
            'best': {
              'id': 'be-1',
              'activity_id': 'act-1',
              'sport_category': 'run',
              'effort_key': '5k',
              'elapsed_seconds': 1140.5,
              'average_power': null,
              'distance_m': 5000,
              'achieved_at': '2026-04-10T08:00:00Z',
            },
            'history': [
              {
                'id': 'be-1',
                'activity_id': 'act-1',
                'sport_category': 'run',
                'effort_key': '5k',
                'elapsed_seconds': 1140.5,
                'average_power': 310.0,
                'distance_m': 5000,
                'achieved_at': '2026-04-10T08:00:00Z',
              },
            ],
          },
        ],
      };

      final data = await service.getBestEfforts(
        sportCategory: AnalyticsSportFilter.run,
      );

      expect(
        apiClient.getEndpoints.single,
        '/api/v1/analytics/best-efforts?sport_category=run',
      );
      expect(data.records.single.best.id, 'be-1');
      expect(data.records.single.best.averagePower, isNull);
      expect(data.records.single.history.single.averagePower, 310.0);
    });

    test('getHeatmap parses simplified tracks', () async {
      apiClient.onGet = (_) => <String, dynamic>{
        'sport_category': 'ride',
        'track_count': 1,
        'tracks': [
          {
            'activity_id': 'act-9',
            'activity_date': '2026-05-01',
            'sport_category': 'ride',
            'polyline': r'_p~iF~ps|U_ulLnnqC',
            'min_lat': 38.5,
            'max_lat': 40.7,
            'min_lon': -120.95,
            'max_lon': -120.2,
          },
        ],
      };

      final data = await service.getHeatmap(
        sportCategory: AnalyticsSportFilter.ride,
        startDate: '2026-01-01',
        endDate: '2026-06-30',
      );

      expect(
        apiClient.getEndpoints.single,
        '/api/v1/analytics/heatmap?sport_category=ride&start_date=2026-01-01&end_date=2026-06-30',
      );
      expect(data.trackCount, 1);
      expect(data.tracks.single.activityId, 'act-9');
    });

    test(
      'listSegments, createSegment, deleteSegment, listSegmentEfforts, and rematchSegment work',
      () async {
        apiClient.onGet = (endpoint) {
          if (endpoint.contains('/efforts')) {
            return <String, dynamic>{
              'items': [
                {
                  'id': 'eff-1',
                  'segment_id': 'seg/1',
                  'activity_id': 'act-2',
                  'elapsed_seconds': 320,
                  'moving_seconds': 315,
                  'average_hr': 168,
                  'average_power': 290,
                  'average_speed': 8.5,
                  'achieved_at': '2026-05-12T07:30:00Z',
                },
              ],
            };
          }
          return <String, dynamic>{
            'items': [
              {
                'id': 'seg/1',
                'name': 'Hill Climb',
                'description': 'Steep segment',
                'sport_category': 'ride',
                'distance_m': 2400,
                'elevation_gain_m': 185,
                'polyline': '??RT',
                'created_at': '2026-01-15T12:00:00Z',
                'version': 2,
              },
            ],
          };
        };
        apiClient.onPost = (endpoint) {
          if (endpoint.endsWith('/segments')) {
            return <String, dynamic>{
              'id': 'seg-new',
              'name': 'Valley Sprint',
              'description': 'Flat',
              'sport_category': 'ride',
              'distance_m': 1500,
              'elevation_gain_m': 10,
              'polyline': '??RT',
              'created_at': '2026-05-20T10:00:00Z',
              'version': 1,
            };
          }
          return <String, dynamic>{'segment_id': 'seg/1', 'efforts_matched': 4};
        };

        final segments = await service.listSegments(
          pageNumber: 2,
          numRecords: 10,
        );
        final created = await service.createSegment(
          activityId: 'act-1',
          name: 'Valley Sprint',
          description: 'Flat',
          startIndex: 5,
          endIndex: 42,
        );
        await service.deleteSegment('seg/1');
        final efforts = await service.listSegmentEfforts('seg/1');
        final rematch = await service.rematchSegment('seg/1');

        expect(
          apiClient.getEndpoints[0],
          '/api/v1/analytics/segments?page_number=2&num_records=10',
        );
        expect(apiClient.postEndpoints[0], '/api/v1/analytics/segments');
        expect(apiClient.lastPostBody, isNull); // overwritten by rematch POST
        expect(created.id, 'seg-new');
        expect(
          apiClient.deleteEndpoints.single,
          '/api/v1/analytics/segments/seg%2F1',
        );
        expect(
          apiClient.getEndpoints[1],
          '/api/v1/analytics/segments/seg%2F1/efforts?page_number=1&num_records=25',
        );
        expect(
          apiClient.postEndpoints[1],
          '/api/v1/analytics/segments/seg%2F1/rematch',
        );
        expect(segments.single.name, 'Hill Climb');
        expect(segments.single.version, 2);
        expect(efforts.single.averagePower, 290);
        expect(rematch.effortsMatched, 4);
      },
    );

    test('getEddington, getCalendar, getRewind, and recompute work', () async {
      apiClient.onGet = (endpoint) {
        if (endpoint.contains('eddington')) {
          return <String, dynamic>{
            'sport_category': 'ride',
            'eddington_number': 45,
            'days_needed_for_next': 3,
            'total_active_days': 120,
            'histogram': [
              {'distance_km': 45, 'days_completed': 45, 'days_needed': 0},
              {'distance_km': 46, 'days_completed': 43, 'days_needed': 3},
            ],
          };
        }
        if (endpoint.contains('calendar')) {
          return <String, dynamic>{
            'year': 2026,
            'sport_category': 'all',
            'active_days': 88,
            'longest_streak_days': 14,
            'current_streak_days': 5,
            'days': [
              {
                'date': '2026-03-14',
                'activity_count': 2,
                'distance_m': 25400,
                'moving_time_s': 5400,
                'elevation_gain_m': 420,
                'stress_score': 92,
                'sports': ['run', 'ride'],
              },
            ],
          };
        }
        return <String, dynamic>{
          'year': 2026,
          'total_activities': 102,
          'total_distance_m': 2450000,
          'total_moving_time_s': 360000,
          'total_elevation_gain_m': 28000,
          'total_stress_score': 6400,
          'active_days': 88,
          'longest_streak_days': 14,
          'most_active_month': 5,
          'by_sport': [
            {
              'sport_category': 'ride',
              'activity_count': 60,
              'distance_m': 2000000,
              'moving_time_s': 260000,
              'elevation_gain_m': 24000,
              'stress_score': 4500,
            },
          ],
          'longest_distance_activity': {
            'activity_id': 'a-long',
            'activity_date': '2026-05-10',
            'sport_category': 'ride',
            'value': 145000,
          },
          'biggest_climb_activity': {
            'activity_id': 'a-climb',
            'activity_date': '2026-05-18',
            'sport_category': 'ride',
            'value': 2100,
          },
          'hardest_effort_activity': {
            'activity_id': 'a-hard',
            'activity_date': '2026-05-22',
            'sport_category': 'run',
            'value': 185,
          },
          'peak_ctl': 72.5,
          'eddington_run_km': 18,
          'eddington_ride_km': 45,
          'personal_records_count': 7,
        };
      };
      apiClient.onPost = (_) => <String, dynamic>{
        'activities_processed': 102,
        'segments_matched': 15,
      };

      final eddington = await service.getEddington();
      final calendar = await service.getCalendar(year: 2026);
      final rewind = await service.getRewind(year: 2026);
      final recompute = await service.recompute();

      expect(eddington.eddingtonNumber, 45);
      expect(eddington.histogram, hasLength(2));
      expect(calendar.days.single.sports, ['run', 'ride']);
      expect(rewind.mostActiveMonth, 5);
      expect(rewind.longestDistanceActivity?.activityId, 'a-long');
      expect(rewind.biggestClimbActivity?.value, 2100);
      expect(rewind.hardestEffortActivity?.value, 185);
      expect(rewind.bySport.single.sportCategory, 'ride');
      expect(recompute.activitiesProcessed, 102);
      expect(recompute.segmentsMatched, 15);
    });

    test('normalizes trailing slash in apiBasePath', () async {
      final trailingService = AnalyticsService(
        apiClient: apiClient,
        config: const AppConfig(apiBasePath: '/api/v1/'),
      );
      apiClient.onPost = (_) => <String, dynamic>{
        'activities_processed': 0,
        'segments_matched': 0,
      };

      await trailingService.recompute();
      expect(apiClient.postEndpoints.single, '/api/v1/analytics/recompute');
    });

    test('throws AppException on malformed payloads across models', () async {
      // Missing list in analytics_models.dart
      apiClient.onGet = (_) => <String, dynamic>{'points': 'bad'};
      await expectLater(
        service.getFitnessTrend(),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.unexpectedResponseFormat,
          ),
        ),
      );

      // Invalid double & int & map in analytics_models.dart
      apiClient.onGet = (_) => <String, dynamic>{
        'start_date': '2026-01-01',
        'end_date': '2026-01-02',
        'sport_category': 'all',
        'current_ctl': 'not-a-num',
        'current_atl': 1,
        'current_tsb': 1,
        'current_form_zone': 'neutral',
        'points': <Object?>[],
      };
      await expectLater(
        service.getFitnessTrend(),
        throwsA(isA<AppException>()),
      );

      apiClient.onGet = (_) => <String, dynamic>{
        'start_date': '2026-01-01',
        'end_date': '2026-01-02',
        'sport_category': 'all',
        'current_ctl': 1,
        'current_atl': 1,
        'current_tsb': 1,
        'current_form_zone': 'neutral',
        'points': <Object?>['not-a-map'],
      };
      await expectLater(
        service.getFitnessTrend(),
        throwsA(isA<AppException>()),
      );

      apiClient.onPost = (_) => <String, dynamic>{
        'activities_processed': 'bad-int',
        'segments_matched': 0,
      };
      await expectLater(service.recompute(), throwsA(isA<AppException>()));

      // Missing/invalid items list in listSegments
      apiClient.onGet = (_) => <String, dynamic>{'items': 'not-a-list'};
      await expectLater(service.listSegments(), throwsA(isA<AppException>()));

      apiClient.onGet = (_) => <String, dynamic>{
        'items': <Object?>['bad'],
      };
      await expectLater(service.listSegments(), throwsA(isA<AppException>()));

      // Malformed extended models (int, double, list, map)
      apiClient.onGet = (_) => <String, dynamic>{'tracks': 'bad'};
      await expectLater(service.getHeatmap(), throwsA(isA<AppException>()));

      apiClient.onGet = (_) => <String, dynamic>{
        'sport_category': 'all',
        'track_count': 'bad',
        'tracks': <Object?>[],
      };
      await expectLater(service.getHeatmap(), throwsA(isA<AppException>()));

      apiClient.onGet = (_) => <String, dynamic>{
        'sport_category': 'all',
        'track_count': 1,
        'tracks': <Object?>['not-a-map'],
      };
      await expectLater(service.getHeatmap(), throwsA(isA<AppException>()));

      apiClient.onGet = (_) => <String, dynamic>{
        'sport_category': 'all',
        'track_count': 1,
        'tracks': [
          {
            'activity_id': 'a',
            'activity_date': '2026-01-01',
            'sport_category': 'run',
            'polyline': '??',
            'min_lat': 'bad',
            'max_lat': 1,
            'min_lon': 0,
            'max_lon': 1,
          },
        ],
      };
      await expectLater(service.getHeatmap(), throwsA(isA<AppException>()));

      // Malformed rewind models (int, double, list, map, optional highlight null)
      apiClient.onGet = (_) => <String, dynamic>{'by_sport': 'bad'};
      await expectLater(
        service.getRewind(year: 2026),
        throwsA(isA<AppException>()),
      );

      apiClient.onGet = (_) => <String, dynamic>{
        'year': 'bad',
        'by_sport': <Object?>[],
      };
      await expectLater(
        service.getRewind(year: 2026),
        throwsA(isA<AppException>()),
      );

      apiClient.onGet = (_) => <String, dynamic>{
        'year': 2026,
        'total_activities': 1,
        'total_distance_m': 'bad',
        'by_sport': <Object?>[],
      };
      await expectLater(
        service.getRewind(year: 2026),
        throwsA(isA<AppException>()),
      );

      apiClient.onGet = (_) => <String, dynamic>{
        'year': 2026,
        'total_activities': 1,
        'total_distance_m': 1000,
        'total_moving_time_s': 300,
        'total_elevation_gain_m': 10,
        'total_stress_score': 20,
        'active_days': 1,
        'longest_streak_days': 1,
        'most_active_month': null,
        'by_sport': <Object?>['not-a-map'],
        'longest_distance_activity': null,
        'biggest_climb_activity': null,
        'hardest_effort_activity': null,
        'peak_ctl': 10,
        'eddington_run_km': 1,
        'eddington_ride_km': 0,
        'personal_records_count': 0,
      };
      await expectLater(
        service.getRewind(year: 2026),
        throwsA(isA<AppException>()),
      );
    });

    test(
      'fetches, creates, updates (with If-Match), and deletes athlete settings',
      () async {
        apiClient.onGet = (_) => <String, dynamic>{
          'items': [
            {
              'id': 'as-1',
              'effective_from': '2026-03-01',
              'max_hr': 192,
              'resting_hr': 50,
              'lthr': 174,
              'ftp_watts': 275,
              'running_threshold_pace_sec_km': 255,
              'weight_kg': 71.5,
              'version': 3,
            },
          ],
        };

        final listed = await service.fetchAthleteSettings();
        expect(
          apiClient.getEndpoints.last,
          '/api/v1/analytics/athlete-settings?page_number=1&num_records=50',
        );
        expect(listed, hasLength(1));
        expect(listed.single.id, 'as-1');
        expect(listed.single.effectiveFrom, '2026-03-01');
        expect(listed.single.maxHr, 192);
        expect(listed.single.restingHr, 50);
        expect(listed.single.lthr, 174);
        expect(listed.single.ftpWatts, 275);
        expect(listed.single.runningThresholdPaceSecKm, 255);
        expect(listed.single.weightKg, 71.5);
        expect(listed.single.version, 3);

        apiClient.onPost = (_) => <String, dynamic>{
          'id': 'as-2',
          'effective_from': '2026-06-01',
          'max_hr': 190,
          'resting_hr': 48,
          'lthr': null,
          'ftp_watts': 280,
          'running_threshold_pace_sec_km': null,
          'weight_kg': 70.0,
          'version': 1,
        };
        final created = await service.createAthleteSettings(
          effectiveFrom: '2026-06-01',
          maxHr: 190,
          restingHr: 48,
          ftpWatts: 280,
          weightKg: 70.0,
        );
        expect(
          apiClient.postEndpoints.last,
          '/api/v1/analytics/athlete-settings',
        );
        expect(apiClient.lastPostBody, {
          'effective_from': '2026-06-01',
          'max_hr': 190,
          'resting_hr': 48,
          'lthr': null,
          'ftp_watts': 280,
          'running_threshold_pace_sec_km': null,
          'weight_kg': 70.0,
          'hr_zones_json': null,
          'power_zones_json': null,
          'pace_zones_json': null,
        });
        expect(created.id, 'as-2');

        apiClient.onPut = (_) => <String, dynamic>{
          'id': 'as-2',
          'effective_from': '2026-06-01',
          'max_hr': 191,
          'resting_hr': 47,
          'lthr': 173,
          'ftp_watts': 285,
          'running_threshold_pace_sec_km': 250,
          'weight_kg': 69.5,
          'version': 2,
        };
        final updated = await service.updateAthleteSettings(
          'as-2',
          effectiveFrom: '2026-06-01',
          maxHr: 191,
          restingHr: 47,
          lthr: 173,
          ftpWatts: 285,
          runningThresholdPaceSecKm: 250,
          weightKg: 69.5,
          version: 1,
        );
        expect(
          apiClient.putEndpoints.last,
          '/api/v1/analytics/athlete-settings/as-2',
        );
        expect(apiClient.lastPutHeaders, {'If-Match': '"1"'});
        expect(apiClient.lastPutBody, {
          'effective_from': '2026-06-01',
          'max_hr': 191,
          'resting_hr': 47,
          'lthr': 173,
          'ftp_watts': 285,
          'running_threshold_pace_sec_km': 250,
          'weight_kg': 69.5,
          'hr_zones_json': null,
          'power_zones_json': null,
          'pace_zones_json': null,
        });
        expect(updated.version, 2);

        await service.deleteAthleteSettings('as-2');
        expect(
          apiClient.deleteEndpoints.last,
          '/api/v1/analytics/athlete-settings/as-2',
        );

        // Invalid required int throws AppException
        apiClient.onGet = (_) => <String, dynamic>{
          'items': [
            {
              'id': 'as-bad',
              'effective_from': '2026-06-01',
              'max_hr': 'bad',
              'resting_hr': 50,
            },
          ],
        };
        await expectLater(
          service.fetchAthleteSettings(),
          throwsA(isA<AppException>()),
        );
      },
    );

    test('parses and serializes custom hr_zones_json, power_zones_json, and pace_zones_json', () async {
      final hrZones = defaultHrZones(190, 50, lthr: 170);
      final powerZones = defaultPowerZones(280);
      final paceZones = defaultPaceZones(255);

      apiClient.onPost = (_) => <String, dynamic>{
        'id': 'as-z',
        'effective_from': '2026-07-01',
        'max_hr': 190,
        'resting_hr': 50,
        'lthr': 170,
        'ftp_watts': 280,
        'running_threshold_pace_sec_km': 255,
        'weight_kg': 70.0,
        'hr_zones_json': [for (final z in hrZones) z.toJson()],
        'power_zones_json': [for (final z in powerZones) z.toJson()],
        'pace_zones_json': [for (final z in paceZones) z.toJson()],
        'version': 1,
      };

      final created = await service.createAthleteSettings(
        effectiveFrom: '2026-07-01',
        maxHr: 190,
        restingHr: 50,
        lthr: 170,
        ftpWatts: 280,
        runningThresholdPaceSecKm: 255,
        weightKg: 70.0,
        hrZones: hrZones,
        powerZones: powerZones,
        paceZones: paceZones,
      );

      expect(created.hasCustomHrZones, isTrue);
      expect(created.hasCustomPowerZones, isTrue);
      expect(created.hasCustomPaceZones, isTrue);
      expect(created.hrZones, hasLength(5));
      expect(created.powerZones, hasLength(7));
      expect(created.paceZones, hasLength(5));
      expect(apiClient.lastPostBody!['hr_zones_json'], hasLength(5));
      expect(apiClient.lastPostBody!['power_zones_json'], hasLength(7));
      expect(apiClient.lastPostBody!['pace_zones_json'], hasLength(5));
    });
  });

  group('AnalyticsModule', () {
    test(
      'wires AnalyticsService and builds route-owned AnalyticsController',
      () {
        final infra = AppInfrastructure(config: AppConfig.defaults);
        final auth = AuthModule(infra);
        final module = AnalyticsModule(infra: infra, auth: auth);

        expect(module.service, isA<AnalyticsService>());
        final controller = module.createController(initialYear: 2025);
        expect(controller.selectedYear, 2025);
        controller.dispose();
      },
    );
  });
}

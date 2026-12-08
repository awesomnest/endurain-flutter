import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/summary/controllers/summary_controller.dart';
import 'package:endurain/features/summary/models/summary_models.dart';
import 'package:endurain/features/summary/screens/summary_screen.dart';
import 'package:endurain/features/summary/services/summary_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSummaryApiClient extends ApiClient {
  final List<String> requestedEndpoints = <String>[];
  Map<String, dynamic> Function(String endpoint)? onGet;

  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    requestedEndpoints.add(endpoint);
    return onGet!(endpoint);
  }
}

void main() {
  group('Summary models', () {
    test('parses weekly breakdown and type breakdown', () {
      final summary = ActivitySummaryData.fromJson(
        SummaryPeriod.week,
        const <String, dynamic>{
          'total_distance': 42000.0,
          'total_duration': 10800.0,
          'total_elevation_gain': 650.0,
          'activity_count': 4,
          'total_calories': 2400.0,
          'breakdown': <Map<String, dynamic>>[
            <String, dynamic>{
              'day_of_week': 0,
              'total_distance': 10000.0,
              'total_duration': 3000.0,
              'total_elevation_gain': 150.0,
              'activity_count': 1,
              'total_calories': 600.0,
            },
          ],
          'type_breakdown': <Map<String, dynamic>>[
            <String, dynamic>{
              'activity_type': 'run',
              'total_distance': 42000.0,
              'total_duration': 10800.0,
              'total_elevation_gain': 650.0,
              'activity_count': 4,
              'total_calories': 2400.0,
            },
          ],
        },
      );

      expect(summary.totals.activityCount, 4);
      expect(summary.breakdown.single.label, 'Mon');
      expect(summary.typeBreakdown.single.activityType, 'run');
    });
  });

  group('SummaryController & SummaryScreen', () {
    test('disables Next at current period and loads month calendar activities', () async {
      final api = _FakeSummaryApiClient()
        ..onGet = (endpoint) {
          if (endpoint.contains('/activities/summaries')) {
            return {
              'total_distance': 25000.0,
              'total_duration': 7200.0,
              'total_elevation_gain': 300.0,
              'activity_count': 2,
              'total_calories': 1200.0,
              'breakdown': [
                {'week_number': 1, 'total_distance': 25000.0, 'activity_count': 2},
              ],
            };
          }
          return {
            'items': [
              {
                'id': 'act-42',
                'name': 'Morning Tempo',
                'activity_type': 'run',
                'start_time': '2026-06-10T07:30:00Z',
                'distance': 12000.0,
                'total_timer_time': 3200.0,
              },
            ],
          };
        };

      final controller = SummaryController(
        service: SummaryService(apiClient: api),
        nowProvider: () => DateTime(2026, 6, 15),
      );

      await controller.load();
      expect(controller.canGoNext, isFalse);

      await controller.goPrevious();
      expect(controller.canGoNext, isTrue);

      await controller.setPeriod(SummaryPeriod.month);
      expect(controller.monthActivities, hasLength(1));
      expect(controller.monthActivities.single.id, 'act-42');
    });

    testWidgets('SummaryScreen switches to Month calendar and opens activity', (
      tester,
    ) async {
      String? openedActivityId;
      final api = _FakeSummaryApiClient()
        ..onGet = (endpoint) {
          if (endpoint.contains('/activities/summaries')) {
            return {
              'total_distance': 15000.0,
              'total_duration': 4200.0,
              'total_elevation_gain': 210.0,
              'activity_count': 1,
              'total_calories': 800.0,
              'breakdown': [
                {'week_number': 2, 'total_distance': 15000.0, 'activity_count': 1},
              ],
            };
          }
          return {
            'items': [
              {
                'id': 'act-99',
                'name': 'Hill Repeats',
                'activity_type': 'run',
                'start_time': '2026-06-15T08:00:00',
                'distance': 15000.0,
                'total_timer_time': 4200.0,
              },
            ],
          };
        };

      final controller = SummaryController(
        service: SummaryService(apiClient: api),
        nowProvider: () => DateTime(2026, 6, 15),
      );
      await controller.setPeriod(SummaryPeriod.month);
      controller.setShowCalendar(true);

      await tester.pumpWidget(
        MaterialApp(
          home: SummaryScreen(
            controller: controller,
            onOpenActivity: (id) => openedActivityId = id,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Hill Repeats'), findsOneWidget);
      await tester.tap(find.text('Hill Repeats'));
      await tester.pumpAndSettle();
      expect(openedActivityId, 'act-99');
    });
  });
}

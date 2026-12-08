import 'dart:async';

import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/core/services/platform/app_links_service.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/features/integrations/controllers/integrations_controller.dart';
import 'package:endurain/features/integrations/screens/integrations_screen.dart';
import 'package:endurain/features/integrations/services/integrations_service.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeIntegrationsApiClient extends ApiClient {
  final List<String> calls = <String>[];
  Map<String, String>? lastHeaders;
  Object? lastBody;
  bool stravaLinked = false;
  bool garminLinked = false;
  bool wahooConfigured = false;
  bool wahooLinked = false;
  bool throw204EmptyOnStravaClient = true;
  Map<String, dynamic> Function(String endpoint)? onJobPoll;

  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('GET $endpoint');
    if (endpoint.endsWith('/profile')) {
      return <String, dynamic>{
        'is_strava_linked': stravaLinked,
        'is_garminconnect_linked': garminLinked,
        'integrations_version': 3,
        'has_local_password': true,
        'mfa_enabled': false,
      };
    }
    if (endpoint.endsWith('/wahoo/status')) {
      return <String, dynamic>{
        'client_configured': wahooConfigured,
        'linked': wahooLinked,
        'wahoo_user_id': wahooLinked ? 'wahoo-42' : null,
        'version': 2,
      };
    }
    if (endpoint.contains('/jobs/')) {
      if (onJobPoll != null) return onJobPoll!(endpoint);
      return <String, dynamic>{
        'id': endpoint.split('/').last,
        'kind': 'activity_refresh',
        'status': 'succeeded',
      };
    }
    return <String, dynamic>{};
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
    calls.add('PUT $endpoint');
    lastHeaders = extraHeaders;
    lastBody = body;
    if (endpoint.endsWith('/wahoo/client')) {
      wahooConfigured = true;
      return <String, dynamic>{
        'client_configured': true,
        'linked': false,
        'version': 3,
      };
    }
    if (endpoint.endsWith('/strava/client') && throw204EmptyOnStravaClient) {
      throw const AppException(
        AppErrorCode.unexpectedResponseFormat,
        cause: FormatException('Unexpected end of input', '', 0),
      );
    }
    return <String, dynamic>{};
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
    calls.add('POST $endpoint');
    lastHeaders = extraHeaders;
    lastBody = body;
    if (endpoint.endsWith('/wahoo/state')) {
      return <String, dynamic>{
        'state': 'mob.wahoo-state-1234567890',
        'authorize_url': 'https://api.wahooligan.com/oauth/authorize?state=mob.wahoo',
      };
    }
    if (endpoint.endsWith('/wahoo/link')) {
      wahooLinked = true;
      return <String, dynamic>{
        'client_configured': true,
        'linked': true,
        'wahoo_user_id': 'wahoo-42',
        'version': 4,
      };
    }
    if (endpoint.endsWith('/strava/state')) {
      return <String, dynamic>{'state': 'mob.strava-state-1234567890'};
    }
    if (endpoint.endsWith('/strava/link')) {
      return <String, dynamic>{
        'id': 'job-strava-link',
        'kind': 'strava_link',
        'status': 'queued',
      };
    }
    if (endpoint.endsWith('/garmin/link')) {
      return <String, dynamic>{
        'id': 'job-garmin-link',
        'kind': 'garmin_link',
        'status': 'running',
        'mfa_required': true,
      };
    }
    return <String, dynamic>{
      'id': 'job-generic-1',
      'kind': 'activity_refresh',
      'status': 'queued',
    };
  }

  @override
  Future<void> postVoid(
    String endpoint, {
    Object? body,
    Map<String, String>? extraHeaders,
    AppErrorCode failureCode = AppErrorCode.unexpectedResponseFormat,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('POST_VOID $endpoint');
    lastBody = body;
  }
}

class _FakeAppLinksService implements AppLinksService {
  final StreamController<Uri> controller = StreamController<Uri>.broadcast();

  @override
  Stream<Uri> get uriLinkStream => controller.stream;

  Future<void> close() => controller.close();
}

class _FakeUrlLauncherService extends UrlLauncherService {
  Uri? lastLaunched;

  @override
  Future<bool> launchExternalApplication(Uri uri) async {
    lastLaunched = uri;
    return true;
  }
}

void main() {
  group('IntegrationsService', () {
    test('saves Wahoo client with If-Match and Strava client on 204', () async {
      final api = _FakeIntegrationsApiClient();
      final service = IntegrationsService(
        apiClient: api,
        readServerOrigin: () async => 'https://endurain.example.test',
      );

      final wahoo = await service.saveWahooClient(
        clientId: 'cid',
        clientSecret: 'csecret',
        version: 2,
      );
      expect(wahoo.clientConfigured, isTrue);
      expect(api.lastHeaders?['If-Match'], '"2"');

      await service.saveStravaClient(
        clientId: 12345,
        clientSecret: 'strava-secret',
        version: 3,
        stepUp: const StepUpPayload(currentPassword: 'pw'),
      );
      expect(api.calls, contains('PUT /api/v1/strava/client'));
      expect(api.lastHeaders?['If-Match'], '"3"');
      expect(
        (api.lastBody as Map<String, dynamic>)['step_up'],
        <String, dynamic>{'current_password': 'pw'},
      );
    });

    test('validates Garmin health max 31 inclusive days', () async {
      final api = _FakeIntegrationsApiClient();
      final service = IntegrationsService(apiClient: api);

      // 31 inclusive days: Jan 1 .. Jan 31 -> allowed.
      await service.syncGarminHealth(
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 1, 31),
      );
      expect(
        api.calls.last,
        'POST /api/v1/garmin/health?start_date=2026-01-01&end_date=2026-01-31',
      );

      // 32 inclusive days: Jan 1 .. Feb 1 -> rejected before HTTP call.
      await expectLater(
        service.syncGarminHealth(
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 2, 1),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('IntegrationsController OAuth & Garmin MFA flows', () {
    test('handles Wahoo OAuth launch and app_links callback handoff', () async {
      final api = _FakeIntegrationsApiClient()..wahooConfigured = true;
      final appLinks = _FakeAppLinksService();
      final launcher = _FakeUrlLauncherService();
      final controller = IntegrationsController(
        service: IntegrationsService(
          apiClient: api,
          readServerOrigin: () async => 'https://endurain.example.test',
        ),
        appLinks: appLinks,
        urlLauncher: launcher,
        pollInterval: const Duration(hours: 1),
      );
      addTearDown(() async {
        controller.dispose();
        await appLinks.close();
      });

      await controller.load();
      final started = await controller.startWahooConnect();
      expect(started, isTrue);
      expect(
        launcher.lastLaunched.toString(),
        'https://api.wahooligan.com/oauth/authorize?state=mob.wahoo',
      );
      expect(
        (api.lastBody as Map<String, dynamic>)['mobile_handoff'],
        isTrue,
      );

      appLinks.controller.add(
        Uri.parse(
          'com.endurain.endurain:/integrations/wahoo/callback?code=wcode&state=mob.wahoo-state-1234567890',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.wahooStatus.linked, isTrue);
      expect(api.calls, contains('POST /api/v1/wahoo/link'));
      expect(
        (api.lastBody as Map<String, dynamic>)['redirect_uri'],
        'https://endurain.example.test/wahoo/callback',
      );
    });

    test('handles Strava OAuth launch and callback job polling', () async {
      final api = _FakeIntegrationsApiClient()
        ..onJobPoll = (_) {
          return <String, dynamic>{
            'id': 'job-strava-link',
            'kind': 'strava_link',
            'status': 'succeeded',
          };
        };
      final appLinks = _FakeAppLinksService();
      final launcher = _FakeUrlLauncherService();
      final controller = IntegrationsController(
        service: IntegrationsService(
          apiClient: api,
          readServerOrigin: () async => 'https://endurain.example.test',
        ),
        appLinks: appLinks,
        urlLauncher: launcher,
        pollInterval: const Duration(hours: 1),
      );
      addTearDown(() async {
        controller.dispose();
        await appLinks.close();
      });

      final started = await controller.startStravaConnect(clientId: 777);
      expect(started, isTrue);
      expect(launcher.lastLaunched?.host, 'www.strava.com');
      expect(
        launcher.lastLaunched?.queryParameters['redirect_uri'],
        'https://endurain.example.test/strava/callback',
      );
      expect(
        launcher.lastLaunched?.queryParameters['scope'],
        IntegrationsController.stravaOAuthScopes,
      );

      appLinks.controller.add(
        Uri.parse(
          'com.endurain.endurain:/integrations/strava/callback'
          '?code=scode&state=mob.strava-state-1234567890'
          '&scope=read,profile:read_all,activity:read_all',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.activeJob?.kind, 'strava_link');

      api.stravaLinked = true;
      await controller.pollActiveJobNow();
      expect(controller.overview.isStravaLinked, isTrue);
      expect(controller.activeJob?.isSucceeded, isTrue);
    });

    test('exposes Garmin MFA challenge and completes sign-in', () async {
      final api = _FakeIntegrationsApiClient()
        ..onJobPoll = (_) => <String, dynamic>{
          'id': 'job-garmin-link',
          'kind': 'garmin_link',
          'status': 'succeeded',
          'mfa_required': false,
        };
      final appLinks = _FakeAppLinksService();
      final controller = IntegrationsController(
        service: IntegrationsService(apiClient: api),
        appLinks: appLinks,
        pollInterval: const Duration(hours: 1),
      );
      addTearDown(() async {
        controller.dispose();
        await appLinks.close();
      });

      final ok = await controller.linkGarmin(
        username: 'athlete@example.test',
        password: 'secret',
        isCn: true,
      );
      expect(ok, isTrue);
      expect(controller.isGarminMfaRequired, isTrue);
      expect((api.lastBody as Map<String, dynamic>)['is_cn'], isTrue);

      final mfaOk = await controller.submitGarminMfa('654321');
      expect(mfaOk, isTrue);
      expect(controller.isGarminMfaRequired, isFalse);
      expect(api.calls, contains('POST_VOID /api/v1/garmin/mfa'));

      api.garminLinked = true;
      await controller.pollActiveJobNow();
      expect(controller.overview.isGarminLinked, isTrue);
    });
  });

  testWidgets('IntegrationsScreen renders all services and Immich tap', (
    tester,
  ) async {
    final api = _FakeIntegrationsApiClient()
      ..wahooConfigured = true
      ..wahooLinked = true
      ..stravaLinked = true
      ..garminLinked = true;
    final appLinks = _FakeAppLinksService();
    final controller = IntegrationsController(
      service: IntegrationsService(apiClient: api),
      appLinks: appLinks,
      pollInterval: const Duration(hours: 1),
    );
    addTearDown(() async {
      controller.dispose();
      await appLinks.close();
    });

    var immichTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: IntegrationsScreen(
          controller: controller,
          onOpenImmich: () => immichTapped = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Connected Services'), findsOneWidget);
    expect(find.text('Refresh Now'), findsOneWidget);
    expect(find.text('Wahoo Cloud'), findsOneWidget);
    expect(find.text('Strava'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Garmin Connect'), 200);
    expect(find.text('Garmin Connect'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Immich Photos'), 200);
    await tester.tap(find.text('Immich Photos'));
    await tester.pumpAndSettle();
    expect(immichTapped, isTrue);
  });
}

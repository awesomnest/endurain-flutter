import 'dart:convert';

import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/profile/controllers/profile_controller.dart';
import 'package:endurain/features/profile/models/profile_models.dart';
import 'package:endurain/features/profile/screens/profile_settings_screen.dart';
import 'package:endurain/features/profile/services/profile_service.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

class _FakeProfileApiClient extends ApiClient {
  final List<String> calls = <String>[];
  Map<String, String>? lastHeaders;
  Map<String, dynamic>? lastBody;
  String? lastUploadMethod;

  Map<String, dynamic> profileJson = {
    'id': 'u-1',
    'name': 'Tadej Athlete',
    'username': 'tadej',
    'email': 'tadej@example.test',
    'city': 'Ljubljana',
    'version': 2,
    'privacy_settings_version': 5,
    'has_local_password': true,
    'mfa_enabled': false,
    'pending_email': 'new@example.test',
    'preferred_language': 'en',
    'gender': 'male',
    'units': 'metric',
    'first_day_of_week': 'monday',
    'currency': 'euro',
  };

  Map<String, dynamic> privacyJson = {
    'id': 'p-1',
    'user_id': 'u-1',
    'version': 5,
    'default_activity_visibility': 'followers',
    'hide_activity_map': true,
    'discoverable': true,
  };

  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('GET $endpoint');
    if (endpoint.endsWith('/privacy')) return privacyJson;
    return profileJson;
  }

  @override
  Future<Map<String, dynamic>> patchJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('PATCH $endpoint');
    lastHeaders = extraHeaders;
    lastBody = body;
    if (endpoint.endsWith('/privacy')) {
      privacyJson = {...privacyJson, ...?body, 'version': 6};
      return privacyJson;
    }
    profileJson = {...profileJson, ...?body, 'version': 3};
    return profileJson;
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
    lastBody = body;
    return profileJson;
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
    calls.add('POST $endpoint');
  }

  @override
  Future<void> delete(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('DELETE $endpoint');
  }

  @override
  Future<http.StreamedResponse> uploadFile(
    String endpoint,
    String filePath,
    String fieldName, {
    String method = 'POST',
    Duration? timeout,
    String? idempotencyKey,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('$method $endpoint');
    lastUploadMethod = method;
    final bytes = utf8.encode(
      jsonEncode({'photo_path': '/api/v1/users/u-1/photo?t=abc'}),
    );
    return http.StreamedResponse(Stream.value(bytes), 200);
  }
}

void main() {
  test('ProfileService updates profile/privacy with If-Match and PUT avatar', () async {
    final api = _FakeProfileApiClient();
    final service = ProfileService(
      apiClient: api,
      readServerOrigin: () async => 'https://run.example.test',
    );
    final controller = ProfileController(service: service);

    await controller.load();
    expect(controller.profile?.name, 'Tadej Athlete');
    expect(controller.privacySettings?.hideActivityMap, isTrue);

    final ok = await controller.saveProfile(
      const ProfileUpdateDraft(
        name: 'Tadej P.',
        city: 'Komenda',
        preferredLanguage: 'en',
        gender: 'male',
        units: 'metric',
        firstDayOfWeek: 'monday',
        currency: 'euro',
      ),
    );
    expect(ok, isTrue);
    expect(api.lastHeaders?['If-Match'], '"2"');
    expect(controller.profile?.version, 3);

    final avatarOk = await controller.uploadAvatar('/tmp/pic.jpg');
    expect(avatarOk, isTrue);
    expect(api.lastUploadMethod, 'PUT');
    expect(
      controller.profile?.photoPath,
      'https://run.example.test/api/v1/users/u-1/photo?t=abc',
    );

    final privOk = await controller.savePrivacySettings(
      controller.privacySettings!.copyWith(hideActivityHr: true),
    );
    expect(privOk, isTrue);
    expect(api.lastHeaders?['If-Match'], '"5"');
    expect(controller.privacySettings?.version, 6);
  });

  testWidgets('ProfileSettingsScreen shows pending email banner and SSO dialog', (
    tester,
  ) async {
    final api = _FakeProfileApiClient();
    final controller = ProfileController(
      service: ProfileService(apiClient: api),
    );

    await tester.pumpWidget(
      MaterialApp(home: ProfileSettingsScreen(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pending email verification'), findsOneWidget);
    expect(find.text('Profile Details'), findsOneWidget);

    var openedWeb = false;
    final ctx = tester.element(find.byType(ProfileSettingsScreen));
    final future = showStepUpVerificationDialog(
      ctx,
      hasLocalPassword: false,
      mfaEnabled: false,
      title: 'Verify Identity',
      onOpenWebSecurity: () => openedWeb = true,
    );
    await tester.pumpAndSettle();
    expect(find.text('Open Web Security'), findsOneWidget);
    await tester.tap(find.text('Open Web Security'));
    await tester.pumpAndSettle();
    expect(await future, isNull);
    expect(openedWeb, isTrue);
  });
}

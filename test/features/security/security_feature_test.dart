import 'dart:convert';

import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/security/controllers/security_controller.dart';
import 'package:endurain/features/security/models/security_models.dart';
import 'package:endurain/features/security/screens/security_settings_screen.dart';
import 'package:endurain/features/security/services/security_service.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSecurityApiClient extends ApiClient {
  final List<String> calls = <String>[];
  Object? lastPostBody;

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
      return {
        'has_local_password': true,
        'email': 'runner@example.test',
        'username': 'runner',
      };
    }
    if (endpoint.contains('/mfa/status')) {
      return {'mfa_enabled': true, 'factors': <Object>[]};
    }
    if (endpoint.contains('/backup-codes/status')) {
      return {'has_codes': true, 'total': 10, 'unused': 8, 'used': 2};
    }
    if (endpoint.contains('/sessions')) {
      return {
        'items': [
          {
            'id': 's-1',
            'ip_address': '192.168.1.5',
            'device_type': 'Mobile',
            'operating_system': 'Android',
            'operating_system_version': '15',
            'browser': 'Endurain',
            'browser_version': '0.12',
            'created_at': '2026-06-01T10:00:00Z',
            'last_activity_at': '2026-06-15T10:00:00Z',
            'expires_at': '2026-07-01T10:00:00Z',
            'is_current': true,
          },
          {
            'id': 's-2',
            'ip_address': '10.0.0.4',
            'device_type': 'PC',
            'operating_system': 'Linux',
            'operating_system_version': '',
            'browser': 'Firefox',
            'browser_version': '130',
            'created_at': '2026-06-02T10:00:00Z',
            'last_activity_at': '2026-06-14T10:00:00Z',
            'expires_at': '2026-07-01T10:00:00Z',
            'is_current': false,
          },
        ],
      };
    }
    if (endpoint.contains('/devices')) {
      return {
        'items': [
          {
            'id': 'd-1',
            'browser': 'Endurain',
            'operating_system': 'Android',
            'device_type': 'Mobile',
            'created_at': '2026-06-01T10:00:00Z',
            'last_seen_at': '2026-06-15T10:00:00Z',
            'is_current': true,
          },
        ],
      };
    }
    if (endpoint.contains('/api-keys')) {
      return {
        'items': [
          {
            'id': 'k-1',
            'name': 'CLI Sync',
            'key_prefix': 'end_1234',
            'scopes': ['activities:read'],
            'expires_at': '2027-06-01T00:00:00Z',
            'created_at': '2026-06-01T00:00:00Z',
            'is_active': true,
          },
        ],
      };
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
    lastPostBody = body;
    if (endpoint.contains('/mfa/setup')) {
      return {
        'secret': 'JBSWY3DPEHPK3PXP',
        'qr_code': 'data:image/png;base64,${base64Encode([137, 80, 78, 71])}',
        'app_name': 'Endurain',
      };
    }
    if (endpoint.contains('/api-keys')) {
      return {
        'id': 'k-2',
        'name': 'New Key',
        'key_prefix': 'end_9999',
        'scopes': ['activities:read', 'gears:read'],
        'expires_at': '2027-06-01T00:00:00Z',
        'created_at': '2026-06-15T00:00:00Z',
        'is_active': true,
        'key': 'end_9999_secret_token_value',
      };
    }
    return {
      'codes': ['AAAA-BBBB', 'CCCC-DDDD'],
      'created_at': '2026-06-15T10:00:00Z',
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
    calls.add('POST $endpoint');
    lastPostBody = body;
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
}

void main() {
  test('Security models expose all 15 API key scopes and decode QR PNG', () {
    expect(kAllowedApiKeyScopes, hasLength(15));
    expect(kAllowedApiKeyScopes, contains('health-targets:write'));

    final rawPng = [137, 80, 78, 71];
    final setup = MfaSetupData(
      secret: 'JBSWY3DPEHPK3PXP',
      qrCode: 'data:image/png;base64,${base64Encode(rawPng)}',
      appName: 'Endurain',
    );
    expect(setup.decodeQrBytes(), rawPng);
    final uri = setup.buildOtpAuthUri('runner@example.test');
    expect(uri.scheme, 'otpauth');
    expect(uri.queryParameters['secret'], 'JBSWY3DPEHPK3PXP');
  });

  test('SecurityController loads and executes sessions, devices, API keys', () async {
    final api = _FakeSecurityApiClient();
    final controller = SecurityController(
      service: SecurityService(apiClient: api),
    );
    await controller.load();

    expect(controller.mfaStatus.mfaEnabled, isTrue);
    expect(controller.backupCodesStatus?.unused, 8);
    expect(controller.sessions, hasLength(2));
    expect(controller.devices.single.isCurrent, isTrue);
    expect(controller.apiKeys, hasLength(1));

    await controller.revokeOtherSessions();
    expect(controller.sessions, hasLength(1));
    expect(api.calls, contains('POST /api/v1/profile/sessions/revoke?keep_current=true'));

    final created = await controller.createApiKey(
      name: 'New Key',
      scopes: const ['activities:read', 'gears:read'],
      stepUp: const StepUpPayload(currentPassword: 'pw', mfaCode: '123456'),
    );
    expect(created?.rawKey, 'end_9999_secret_token_value');
    expect(controller.apiKeys, hasLength(2));
  });

  testWidgets('SecuritySettingsScreen displays 2FA, sessions, devices, keys', (
    tester,
  ) async {
    final api = _FakeSecurityApiClient();
    final controller = SecurityController(
      service: SecurityService(apiClient: api),
    );

    await tester.pumpWidget(
      MaterialApp(home: SecuritySettingsScreen(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Two-Factor Authentication (TOTP)'), findsOneWidget);
    expect(find.text('Active Sessions (2)'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
    expect(find.text('Known Devices (1)'), findsOneWidget);
    expect(find.text('This device'), findsOneWidget);
  });
}

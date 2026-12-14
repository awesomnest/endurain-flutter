import 'package:endurain/core/auth/auth_service.dart';
import 'package:endurain/core/models/identity_provider.dart';
import 'package:endurain/core/models/server_settings.dart';
import 'package:endurain/features/auth/controllers/login_controller.dart';
import 'package:endurain/features/auth/services/auth_coordinator.dart';
import 'package:endurain/features/auth/utils/saved_server_url_parser.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthCoordinator implements AuthCoordinator {
  _FakeAuthCoordinator({
    this.settingsByUrl = const {},
    this.providersByUrl = const {},
    this.throwOnSettings = false,
  });

  final Map<String, ServerSettings> settingsByUrl;
  final Map<String, List<IdentityProvider>> providersByUrl;
  final bool throwOnSettings;
  final List<String> fetchedSettingsUrls = <String>[];

  @override
  Future<ServerSettings> getServerSettings(String serverUrl) async {
    fetchedSettingsUrls.add(serverUrl);
    if (throwOnSettings) {
      throw Exception('network down');
    }
    return settingsByUrl[serverUrl]!;
  }

  @override
  Future<List<IdentityProvider>> getEnabledProviders(String serverUrl) async {
    return providersByUrl[serverUrl] ?? const <IdentityProvider>[];
  }

  @override
  bool get hasPendingSsoFlow => false;

  @override
  void cancelSignIn() {}

  @override
  Future<AuthResult> changePassword(String newPassword) =>
      throw UnimplementedError();

  @override
  void clearSsoPkce() {}

  @override
  Future<AuthResult> exchangeSsoSessionForTokens(String sessionId) =>
      throw UnimplementedError();

  @override
  Future<String> initiateSsoLogin(
    IdentityProvider provider, {
    required String serverUrl,
  }) => throw UnimplementedError();

  @override
  Future<AuthResult> login({
    required String username,
    required String password,
    required String serverUrl,
  }) => throw UnimplementedError();

  @override
  Future<AuthResult> verifyMfa(String mfaCode) => throw UnimplementedError();
}

ServerSettings _settings({
  bool ssoEnabled = false,
  bool ssoAutoRedirect = false,
  bool localLoginEnabled = true,
}) {
  return ServerSettings(
    units: 'metric',
    publicShareableLinks: false,
    publicShareableLinksUserInfo: false,
    loginPhotoSet: false,
    currency: 'EUR',
    numRecordsPerPage: 25,
    signupEnabled: false,
    ssoEnabled: ssoEnabled,
    localLoginEnabled: localLoginEnabled,
    ssoAutoRedirect: ssoAutoRedirect,
    passwordLengthRegularUsers: 8,
    passwordLengthAdminUsers: 12,
  );
}

void main() {
  group('parseSavedServerUrl', () {
    test('splits https and http URLs and strips trailing slashes', () {
      expect(
        parseSavedServerUrl('https://tadej.example.com:8443/'),
        (scheme: 'https', host: 'tadej.example.com:8443'),
      );
      expect(
        parseSavedServerUrl('http://192.168.1.50:8080/sub/'),
        (scheme: 'http', host: '192.168.1.50:8080/sub'),
      );
      expect(parseSavedServerUrl(''), isNull);
      expect(parseSavedServerUrl('ftp://invalid'), isNull);
      expect(parseSavedServerUrl(null), isNull);
    });
  });

  group('LoginController.restoreSavedLogin', () {
    test('auto-connects saved https server to step 2 and prefills username', () async {
      final coordinator = _FakeAuthCoordinator(
        settingsByUrl: {'https://tadej.local': _settings()},
      );

      final controller = LoginController(
        authCoordinator: coordinator,
        loadSavedServerUrl: () async => 'https://tadej.local/',
        loadSavedUsername: () async => 'tadej',
      );
      addTearDown(controller.dispose);

      final restored = await controller.restoreSavedLogin();
      expect(restored, isNotNull);
      expect(restored!.scheme, 'https');
      expect(restored.host, 'tadej.local');
      expect(restored.username, 'tadej');
      expect(controller.isStep2, isTrue);
    });

    test('prefills saved http URL without skipping step 1 confirmation', () async {
      final coordinator = _FakeAuthCoordinator();
      final controller = LoginController(
        authCoordinator: coordinator,
        loadSavedServerUrl: () async => 'http://192.168.1.50:8080',
        loadSavedUsername: () async => 'tadej',
      );
      addTearDown(controller.dispose);

      final restored = await controller.restoreSavedLogin();
      expect(restored, isNotNull);
      expect(restored!.scheme, 'http');
      expect(restored.host, '192.168.1.50:8080');
      expect(restored.username, 'tadej');
      expect(controller.isStep2, isFalse);
      expect(coordinator.fetchedSettingsUrls, isEmpty);
    });

    test('stays silently on step 1 with prefilled https URL when offline', () async {
      final coordinator = _FakeAuthCoordinator(throwOnSettings: true);
      final controller = LoginController(
        authCoordinator: coordinator,
        loadSavedServerUrl: () async => 'https://offline.local',
        loadSavedUsername: () async => 'tadej',
      );
      addTearDown(controller.dispose);

      final restored = await controller.restoreSavedLogin();
      expect(restored, isNotNull);
      expect(restored!.host, 'offline.local');
      expect(restored.autoRedirectProvider, isNull);
      expect(controller.isStep2, isFalse);
      expect(controller.isLoading, isFalse);
    });

    test('returns single auto-redirect SSO provider when enabled', () async {
      const idp = IdentityProvider(id: '1', slug: 'authelia', name: 'Authelia');
      final coordinator = _FakeAuthCoordinator(
        settingsByUrl: {
          'https://sso.local': _settings(
            ssoEnabled: true,
            ssoAutoRedirect: true,
            localLoginEnabled: false,
          ),
        },
        providersByUrl: {
          'https://sso.local': const [idp],
        },
      );

      final controller = LoginController(
        authCoordinator: coordinator,
        loadSavedServerUrl: () async => 'https://sso.local',
      );
      addTearDown(controller.dispose);

      final restored = await controller.restoreSavedLogin();
      expect(restored?.autoRedirectProvider?.slug, 'authelia');
      expect(controller.isStep2, isTrue);
    });
  });
}

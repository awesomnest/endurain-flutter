import 'package:endurain/core/auth/auth_service.dart';
import 'package:endurain/core/auth/auth_session_store.dart';
import 'package:endurain/core/config/app_config.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/models/auth_session.dart';
import 'package:endurain/core/utils/server_url_resolver.dart';

/// Resolves and refreshes profile-scoped [AuthSession]s for `ApiClient`.
class ApiSessionAuthorizer {
  const ApiSessionAuthorizer({
    required AuthSessionStore sessionStore,
    required AuthService authService,
    required AppConfig config,
  }) : _sessionStore = sessionStore,
       _authService = authService,
       _config = config;

  final AuthSessionStore _sessionStore;
  final AuthService _authService;
  final AppConfig _config;

  /// Returns an active session matching [expectedOrigin]/[expectedProfileId],
  /// proactively refreshing when the access token is within 2 minutes of expiry.
  Future<AuthSession> getValidSession({
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    var session = await _sessionStore.readSession();
    if (!_matchesExpectedProfile(
      session,
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    )) {
      throw const AppException(AppErrorCode.notAuthenticated);
    }

    if (DateTime.now()
        .toUtc()
        .add(const Duration(minutes: 2))
        .isAfter(session!.accessTokenExpiresAt)) {
      final refreshed = await _authService.refreshToken();
      session = await _sessionStore.readSession();
      if (!_matchesExpectedProfile(
        session,
        expectedOrigin: expectedOrigin,
        expectedProfileId: expectedProfileId,
      )) {
        throw const AppException(AppErrorCode.sessionExpired);
      }
      if (!refreshed) {
        // Token expiring soon and the proactive refresh failed transiently;
        // the session is retained, so surface a retryable error.
        throw const AppException(AppErrorCode.transientAuthUnavailable);
      }
    }

    if (session!.accessToken.isEmpty) {
      throw const AppException(AppErrorCode.notAuthenticated);
    }
    return session;
  }

  /// Refreshes the session after a `401`, returning the refreshed session when
  /// it still matches the expected profile and origin.
  ///
  /// Throws [AppErrorCode.transientAuthUnavailable] when the refresh could not
  /// complete but the profile's session is still present (retryable), or
  /// [AppErrorCode.sessionExpired] when the session is gone or no longer
  /// matches (terminal).
  Future<AuthSession> refreshSessionAfter401({
    required String serverUrl,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    final refreshed = await _authService.refreshToken();
    if (!refreshed) {
      final retainedSession = await _sessionStore.readSession();
      if (_matchesExpectedProfile(
        retainedSession,
        expectedOrigin: expectedOrigin,
        expectedProfileId: expectedProfileId,
      )) {
        // The refresh could not complete (transient network/server issue) but
        // the session for this profile is still present. Signal a retryable
        // condition rather than a terminal session-expired error.
        throw const AppException(AppErrorCode.transientAuthUnavailable);
      }
      throw const AppException(AppErrorCode.sessionExpired);
    }

    final refreshedSession = await _sessionStore.readSession();
    if (!_matchesExpectedProfile(
          refreshedSession,
          expectedOrigin: expectedOrigin,
          expectedProfileId: expectedProfileId,
        ) ||
        refreshedSession!.origin != serverUrl ||
        refreshedSession.accessToken.isEmpty) {
      throw const AppException(AppErrorCode.sessionExpired);
    }
    return refreshedSession;
  }

  bool _matchesExpectedProfile(
    AuthSession? session, {
    String? expectedOrigin,
    String? expectedProfileId,
  }) {
    if (session == null) {
      return false;
    }
    if (expectedProfileId != null && session.profileId != expectedProfileId) {
      return false;
    }
    if (expectedOrigin == null) {
      return true;
    }
    final normalizedExpected = ServerUrlResolver.normalize(
      expectedOrigin,
      config: _config,
    );
    return session.origin == normalizedExpected;
  }
}

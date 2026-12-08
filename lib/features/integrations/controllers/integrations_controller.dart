import 'dart:async';

import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/services/platform/app_links_service.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/features/integrations/models/integration_models.dart';
import 'package:endurain/features/integrations/services/integrations_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';

/// Orchestrates Connected Services (Wahoo Cloud, Strava, Garmin Connect),
/// external browser OAuth handoffs via `app_links`, and async job polling.
class IntegrationsController extends SafeNotifier {
  IntegrationsController({
    required IntegrationsService service,
    required AppLinksService appLinks,
    UrlLauncherService urlLauncher = const UrlLauncherService(),
    Duration pollInterval = const Duration(seconds: 2),
  }) : _service = service,
       _appLinks = appLinks,
       _urlLauncher = urlLauncher,
       _pollInterval = pollInterval {
    _linkSubscription = _appLinks.uriLinkStream.listen(
      _onDeepLinkUri,
      onError: (_) {},
    );
  }

  static const String callbackScheme = 'com.endurain.endurain';
  static const String wahooCallbackPath = '/integrations/wahoo/callback';
  static const String stravaCallbackPath = '/integrations/strava/callback';
  static const String stravaOAuthScopes =
      'read,profile:read_all,activity:read_all';

  final IntegrationsService _service;
  final AppLinksService _appLinks;
  final UrlLauncherService _urlLauncher;
  final Duration _pollInterval;

  StreamSubscription<Uri>? _linkSubscription;
  Timer? _pollTimer;
  bool _isPollInFlight = false;

  IntegrationOverview _overview = const IntegrationOverview();
  WahooStatus _wahooStatus = const WahooStatus();
  IntegrationJobStatus? _activeJob;
  bool _isLoading = false;
  bool _isBusy = false;
  String? _statusMessage;
  String? _errorMessage;
  String? _pendingWahooRedirectUri;
  int? _lastStravaClientId;
  bool _garminMfaSubmitted = false;

  IntegrationOverview get overview => _overview;
  WahooStatus get wahooStatus => _wahooStatus;
  IntegrationJobStatus? get activeJob => _activeJob;
  bool get isLoading => _isLoading;
  bool get isBusy => _isBusy;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  int? get lastStravaClientId => _lastStravaClientId;

  /// Whether a running Garmin Connect link job is waiting for an MFA code.
  bool get isGarminMfaRequired =>
      _activeJob != null &&
      _activeJob!.kind == 'garmin_link' &&
      _activeJob!.isActive &&
      _activeJob!.mfaRequired &&
      !_garminMfaSubmitted;

  /// Builds the full Strava OAuth authorize URI for mobile handoff.
  static Uri buildStravaAuthorizeUri({
    required String serverOrigin,
    required int clientId,
    required String state,
  }) {
    final normalizedOrigin = serverOrigin.trim().replaceFirst(RegExp(r'/+$'), '');
    return Uri.https('www.strava.com', '/oauth/authorize', <String, String>{
      'client_id': '$clientId',
      'response_type': 'code',
      'redirect_uri': '$normalizedOrigin/strava/callback',
      'approval_prompt': 'force',
      'scope': stravaOAuthScopes,
      'state': state,
    });
  }

  /// Loads `/api/v1/profile` and `/api/v1/wahoo/status` concurrently.
  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notify();
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        _service.getOverview(),
        _loadWahooSafely(),
      ]);
      if (isDisposed) return;
      _overview = results[0] as IntegrationOverview;
      _wahooStatus = results[1] as WahooStatus;
    } catch (error) {
      if (isDisposed) return;
      _errorMessage = _formatError(error, 'Could not load connected services');
    } finally {
      _isLoading = false;
      notify();
    }
  }

  /// Triggers a manual 24-hour refresh across all linked providers.
  Future<bool> refreshActivities() => _runJobAction(
    _service.refreshActivities,
    startedMessage: 'Started activity refresh across connected services.',
    failureMessage: 'Could not refresh activities',
  );

  // ── Wahoo Cloud ──────────────────────────────────────────────────────────

  Future<bool> saveWahooClient({
    required String clientId,
    required String clientSecret,
  }) => _runBusyAction(() async {
    final updated = await _service.saveWahooClient(
      clientId: clientId,
      clientSecret: clientSecret,
      version: _wahooStatus.version,
    );
    if (isDisposed) return false;
    _wahooStatus = updated;
    _statusMessage = 'Wahoo client credentials saved.';
    return true;
  }, failureMessage: 'Could not save Wahoo client credentials');

  Future<bool> startWahooConnect() => _runBusyAction(() async {
    final origin = await _service.resolveServerOrigin();
    if (origin == null) {
      _errorMessage = 'Server URL is unavailable. Sign in again to connect Wahoo.';
      return false;
    }
    final redirectUri = '$origin/wahoo/callback';
    final stateResult = await _service.createWahooState(
      redirectUri: redirectUri,
    );
    if (isDisposed) return false;
    _pendingWahooRedirectUri = redirectUri;
    final launched = await _urlLauncher.launchExternalApplication(
      Uri.parse(stateResult.authorizeUrl),
    );
    if (!launched) {
      _errorMessage = 'Could not open browser for Wahoo authorization.';
      return false;
    }
    _statusMessage = 'Continue Wahoo authorization in your browser.';
    return true;
  }, failureMessage: 'Could not start Wahoo connection');

  Future<bool> syncWahooActivities({
    required DateTime startDate,
    required DateTime endDate,
  }) => _runJobAction(
    () => _service.syncWahooActivities(startDate: startDate, endDate: endDate),
    startedMessage: 'Queued Wahoo activity sync.',
    failureMessage: 'Could not sync Wahoo activities',
  );

  Future<bool> unlinkWahoo() => _runBusyAction(() async {
    await _service.unlinkWahoo();
    if (isDisposed) return false;
    _wahooStatus = await _loadWahooSafely();
    _statusMessage = 'Wahoo Cloud disconnected.';
    return true;
  }, failureMessage: 'Could not disconnect Wahoo');

  // ── Strava ───────────────────────────────────────────────────────────────

  Future<bool> saveStravaClient({
    required int clientId,
    required String clientSecret,
    required StepUpPayload stepUp,
  }) => _runBusyAction(() async {
    await _service.saveStravaClient(
      clientId: clientId,
      clientSecret: clientSecret,
      version: _overview.integrationsVersion,
      stepUp: stepUp,
    );
    if (isDisposed) return false;
    _lastStravaClientId = clientId;
    _overview = await _service.getOverview();
    _statusMessage = 'Strava client credentials saved.';
    return true;
  }, failureMessage: 'Could not save Strava client credentials');

  Future<bool> startStravaConnect({required int clientId}) =>
      _runBusyAction(() async {
        final origin = await _service.resolveServerOrigin();
        if (origin == null) {
          _errorMessage =
              'Server URL is unavailable. Sign in again to connect Strava.';
          return false;
        }
        final state = await _service.createStravaState();
        if (isDisposed) return false;
        _lastStravaClientId = clientId;
        final authorizeUri = buildStravaAuthorizeUri(
          serverOrigin: origin,
          clientId: clientId,
          state: state,
        );
        final launched = await _urlLauncher.launchExternalApplication(
          authorizeUri,
        );
        if (!launched) {
          _errorMessage = 'Could not open browser for Strava authorization.';
          return false;
        }
        _statusMessage = 'Continue Strava authorization in your browser.';
        return true;
      }, failureMessage: 'Could not start Strava connection');

  Future<bool> syncStravaActivities({
    required DateTime startDate,
    required DateTime endDate,
  }) => _runJobAction(
    () => _service.syncStravaActivities(startDate: startDate, endDate: endDate),
    startedMessage: 'Queued Strava activity sync.',
    failureMessage: 'Could not sync Strava activities',
  );

  Future<bool> syncStravaGear() => _runJobAction(
    _service.syncStravaGear,
    startedMessage: 'Queued Strava gear sync.',
    failureMessage: 'Could not sync Strava gear',
  );

  Future<bool> unlinkStrava(StepUpPayload stepUp) => _runJobAction(
    () => _service.unlinkStrava(stepUp),
    startedMessage: 'Disconnecting Strava…',
    failureMessage: 'Could not disconnect Strava',
  );

  // ── Garmin Connect ───────────────────────────────────────────────────────

  Future<bool> linkGarmin({
    required String username,
    required String password,
    bool isCn = false,
  }) {
    _garminMfaSubmitted = false;
    return _runJobAction(
      () => _service.linkGarmin(
        username: username,
        password: password,
        isCn: isCn,
      ),
      startedMessage: 'Signing in to Garmin Connect…',
      failureMessage: 'Could not start Garmin Connect sign-in',
    );
  }

  Future<bool> submitGarminMfa(String mfaCode) => _runBusyAction(() async {
    await _service.submitGarminMfa(mfaCode);
    if (isDisposed) return false;
    _garminMfaSubmitted = true;
    _statusMessage = 'MFA code submitted. Finishing Garmin Connect sign-in…';
    return true;
  }, failureMessage: 'Could not submit Garmin MFA code');

  Future<bool> syncGarminActivities({
    required DateTime startDate,
    required DateTime endDate,
  }) => _runJobAction(
    () => _service.syncGarminActivities(startDate: startDate, endDate: endDate),
    startedMessage: 'Queued Garmin activity sync.',
    failureMessage: 'Could not sync Garmin activities',
  );

  Future<bool> syncGarminGear() => _runJobAction(
    _service.syncGarminGear,
    startedMessage: 'Queued Garmin gear sync.',
    failureMessage: 'Could not sync Garmin gear',
  );

  Future<bool> syncGarminHealth({
    required DateTime startDate,
    required DateTime endDate,
  }) => _runJobAction(
    () => _service.syncGarminHealth(startDate: startDate, endDate: endDate),
    startedMessage: 'Queued Garmin health sync.',
    failureMessage: 'Could not sync Garmin health data',
  );

  Future<bool> unlinkGarmin(StepUpPayload stepUp) => _runBusyAction(() async {
    await _service.unlinkGarmin(stepUp);
    if (isDisposed) return false;
    _overview = await _service.getOverview();
    _statusMessage = 'Garmin Connect disconnected.';
    return true;
  }, failureMessage: 'Could not disconnect Garmin Connect');

  // ── Deep-Link Callback Handoff ───────────────────────────────────────────

  void _onDeepLinkUri(Uri uri) {
    if (isDisposed || uri.scheme.toLowerCase() != callbackScheme) return;
    final normalizedPath = _normalizedCallbackPath(uri);
    if (normalizedPath == wahooCallbackPath) {
      unawaited(_handleWahooCallback(uri));
    } else if (normalizedPath == stravaCallbackPath) {
      unawaited(_handleStravaCallback(uri));
    }
  }

  String _normalizedCallbackPath(Uri uri) {
    return uri.host.isEmpty ? uri.path : '/${uri.host}${uri.path}';
  }

  Future<void> _handleWahooCallback(Uri uri) async {
    final oauthError = uri.queryParameters['error'];
    final code = uri.queryParameters['code']?.trim() ?? '';
    final state = uri.queryParameters['state']?.trim() ?? '';
    if ((oauthError != null && oauthError.isNotEmpty) ||
        code.isEmpty ||
        state.isEmpty) {
      _errorMessage = oauthError != null && oauthError.isNotEmpty
          ? 'Wahoo authorization was cancelled ($oauthError).'
          : 'Wahoo callback was missing authorization parameters.';
      notify();
      return;
    }
    await _runBusyAction(() async {
      final redirectUri =
          _pendingWahooRedirectUri ??
          '${await _service.resolveServerOrigin() ?? ''}/wahoo/callback';
      final linked = await _service.completeWahooLink(
        code: code,
        state: state,
        redirectUri: redirectUri,
      );
      if (isDisposed) return false;
      _pendingWahooRedirectUri = null;
      _wahooStatus = linked;
      _statusMessage = 'Wahoo Cloud connected.';
      return true;
    }, failureMessage: 'Could not complete Wahoo connection');
  }

  Future<void> _handleStravaCallback(Uri uri) async {
    final oauthError = uri.queryParameters['error'];
    final code = uri.queryParameters['code']?.trim() ?? '';
    final state = uri.queryParameters['state']?.trim() ?? '';
    final scope = uri.queryParameters['scope']?.trim() ?? '';
    if ((oauthError != null && oauthError.isNotEmpty) ||
        code.isEmpty ||
        state.isEmpty ||
        scope.isEmpty) {
      _errorMessage = oauthError != null && oauthError.isNotEmpty
          ? 'Strava authorization was cancelled ($oauthError).'
          : 'Strava callback was missing required authorization parameters.';
      notify();
      return;
    }
    await _runJobAction(
      () => _service.completeStravaLink(code: code, state: state, scope: scope),
      startedMessage: 'Completing Strava connection…',
      failureMessage: 'Could not complete Strava connection',
    );
  }

  // ── Job Polling & Shared Runners ─────────────────────────────────────────

  /// Polls the currently active job once immediately.
  Future<void> pollActiveJobNow() async {
    final job = _activeJob;
    if (job == null || job.isTerminal || _isPollInFlight || isDisposed) return;
    _isPollInFlight = true;
    try {
      final updated = await _service.getJobStatus(job.id);
      if (isDisposed) return;
      _activeJob = updated;
      if (updated.isTerminal) {
        _stopPolling();
        _garminMfaSubmitted = false;
        if (updated.isSucceeded) {
          _statusMessage = updated.completionSummary;
        } else {
          _errorMessage = updated.errorCode != null
              ? '${updated.kindLabel} failed (${updated.errorCode}).'
              : '${updated.kindLabel} failed.';
        }
        await _refreshStateSilently();
      }
      notify();
    } catch (_) {
      // Transient polling errors keep the timer running.
    } finally {
      _isPollInFlight = false;
    }
  }

  Future<bool> _runBusyAction(
    Future<bool> Function() action, {
    required String failureMessage,
  }) async {
    _isBusy = true;
    _errorMessage = null;
    notify();
    try {
      return await action();
    } catch (error) {
      if (isDisposed) return false;
      _errorMessage = _formatError(error, failureMessage);
      return false;
    } finally {
      _isBusy = false;
      notify();
    }
  }

  Future<bool> _runJobAction(
    Future<IntegrationJobStatus> Function() startJob, {
    required String startedMessage,
    required String failureMessage,
  }) => _runBusyAction(() async {
    final job = await startJob();
    if (isDisposed) return false;
    _activeJob = job;
    _statusMessage = startedMessage;
    if (job.isActive) {
      _startPolling();
    } else {
      _stopPolling();
      await _refreshStateSilently();
    }
    return true;
  }, failureMessage: failureMessage);

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) => unawaited(pollActiveJobNow()));
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<WahooStatus> _loadWahooSafely() async {
    try {
      return await _service.getWahooStatus();
    } on AppException catch (error) {
      if (error.statusCode == 404) return const WahooStatus();
      rethrow;
    }
  }

  Future<void> _refreshStateSilently() async {
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        _service.getOverview(),
        _loadWahooSafely(),
      ]);
      if (isDisposed) return;
      _overview = results[0] as IntegrationOverview;
      _wahooStatus = results[1] as WahooStatus;
    } catch (_) {
      // Non-fatal; user can pull to refresh.
    }
  }

  String _formatError(Object error, String fallback) {
    if (error is ArgumentError && error.message != null) {
      return error.message.toString();
    }
    if (error is AppException) {
      final detail = error.details?.trim();
      if (detail != null && detail.isNotEmpty) return detail;
    }
    return fallback;
  }

  @override
  void dispose() {
    _stopPolling();
    unawaited(_linkSubscription?.cancel());
    super.dispose();
  }
}

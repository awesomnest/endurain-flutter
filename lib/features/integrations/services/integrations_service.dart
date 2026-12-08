import 'package:endurain/core/config/api_endpoints.dart';
import 'package:endurain/core/constants/api_constants.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/core/utils/json_parsing.dart';
import 'package:endurain/features/integrations/models/integration_models.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';

/// Authenticated HTTP client for Connected Services (Wahoo Cloud, Strava,
/// Garmin Connect, manual activity refresh, and integration job polling).
class IntegrationsService {
  IntegrationsService({
    required ApiClient apiClient,
    ApiEndpoints endpoints = ApiEndpoints.defaults,
    Future<String?> Function()? readServerOrigin,
  }) : _apiClient = apiClient,
       _endpoints = endpoints,
       _readServerOrigin = readServerOrigin;

  /// Maximum inclusive calendar-day span accepted by `POST /api/v1/garmin/health`.
  static const int maxGarminHealthDays = 31;

  final ApiClient _apiClient;
  final ApiEndpoints _endpoints;
  final Future<String?> Function()? _readServerOrigin;

  /// Reads the normalized server origin (without trailing slash) for building
  /// OAuth callback redirect URIs.
  Future<String?> resolveServerOrigin() async {
    final reader = _readServerOrigin;
    if (reader == null) return null;
    try {
      final raw = await reader();
      final trimmed = raw?.trim().replaceFirst(RegExp(r'/+$'), '');
      return (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    } catch (_) {
      return null;
    }
  }

  /// Reads account integration flags & versions (`GET /api/v1/profile`).
  Future<IntegrationOverview> getOverview() async {
    final json = await _apiClient.getJsonObject(
      _endpoints.profileEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationOverview.fromProfileJson(json);
  }

  /// Triggers a manual last-24h refresh across all linked providers
  /// (`POST /api/v1/activities/refresh`).
  Future<IntegrationJobStatus> refreshActivities() async {
    final json = await _apiClient.postJsonObject(
      '${_endpoints.activitiesEndpoint}/refresh',
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  // ── Wahoo Cloud ──────────────────────────────────────────────────────────

  /// Reads the current user's Wahoo Cloud status (`GET /api/v1/wahoo/status`).
  Future<WahooStatus> getWahooStatus() async {
    final json = await _apiClient.getJsonObject(
      _endpoints.wahooStatusEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return WahooStatus.fromJson(json);
  }

  /// Saves Wahoo API client credentials (`PUT /api/v1/wahoo/client`) guarded by
  /// `If-Match: "<version>"`.
  Future<WahooStatus> saveWahooClient({
    required String clientId,
    required String clientSecret,
    required int version,
  }) async {
    final json = await _apiClient.putJsonObject(
      _endpoints.wahooClientEndpoint,
      body: <String, dynamic>{
        'client_id': clientId.trim(),
        'client_secret': clientSecret.trim(),
      },
      extraHeaders: <String, String>{ApiConstants.ifMatchHeader: '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return WahooStatus.fromJson(json);
  }

  /// Issues a one-time mobile-handoff OAuth state and authorize URL
  /// (`POST /api/v1/wahoo/state`).
  Future<WahooStateResult> createWahooState({
    required String redirectUri,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.wahooStateEndpoint,
      body: <String, dynamic>{
        'redirect_uri': redirectUri,
        'mobile_handoff': true,
      },
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return WahooStateResult.fromJson(json);
  }

  /// Exchanges a Wahoo OAuth authorization code for tokens
  /// (`POST /api/v1/wahoo/link`).
  Future<WahooStatus> completeWahooLink({
    required String code,
    required String state,
    required String redirectUri,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.wahooLinkEndpoint,
      body: <String, dynamic>{
        'code': code,
        'state': state,
        'redirect_uri': redirectUri,
      },
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return WahooStatus.fromJson(json);
  }

  /// Queues a Wahoo activity sync for `[startDate, endDate]`
  /// (`POST /api/v1/wahoo/activities`).
  Future<IntegrationJobStatus> syncWahooActivities({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    _validateDateRange(startDate, endDate);
    final endpoint = _dateRangeEndpoint(
      _endpoints.wahooActivitiesEndpoint,
      startDate,
      endDate,
    );
    final json = await _apiClient.postJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  /// Unlinks the user's Wahoo Cloud account (`POST /api/v1/wahoo/unlink`).
  Future<void> unlinkWahoo() async {
    await _apiClient.postVoid(_endpoints.wahooUnlinkEndpoint);
  }

  // ── Strava ───────────────────────────────────────────────────────────────

  /// Stores the user's Strava API client credentials (`PUT /api/v1/strava/client`)
  /// with `If-Match: "<version>"` and step-up verification.
  ///
  /// The backend responds with `204 No Content` on success; an empty-body
  /// decode [FormatException] with no HTTP error status is treated as success.
  Future<void> saveStravaClient({
    required int clientId,
    required String clientSecret,
    required int version,
    required StepUpPayload stepUp,
  }) async {
    try {
      await _apiClient.putJsonObject(
        _endpoints.stravaClientEndpoint,
        body: <String, dynamic>{
          'client_id': clientId,
          'client_secret': clientSecret.trim(),
          'step_up': stepUp.toJson(),
        },
        extraHeaders: <String, String>{
          ApiConstants.ifMatchHeader: '"$version"',
        },
        failureCode: AppErrorCode.unexpectedResponseFormat,
      );
    } on AppException catch (error) {
      final isEmpty204Success =
          error.code == AppErrorCode.unexpectedResponseFormat &&
          error.statusCode == null &&
          error.cause is FormatException;
      if (!isEmpty204Success) {
        rethrow;
      }
    }
  }

  /// Issues a one-time mobile-handoff Strava OAuth state
  /// (`POST /api/v1/strava/state`).
  Future<String> createStravaState() async {
    final json = await _apiClient.postJsonObject(
      _endpoints.stravaStateEndpoint,
      body: const <String, dynamic>{'mobile_handoff': true},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return jsonRequiredString(json['state'], 'state');
  }

  /// Queues the Strava authorization code exchange (`POST /api/v1/strava/link`).
  Future<IntegrationJobStatus> completeStravaLink({
    required String code,
    required String state,
    required String scope,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.stravaLinkEndpoint,
      body: <String, dynamic>{'code': code, 'state': state, 'scope': scope},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  /// Queues a Strava activity sync for `[startDate, endDate]`
  /// (`POST /api/v1/strava/activities`).
  Future<IntegrationJobStatus> syncStravaActivities({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    _validateDateRange(startDate, endDate);
    final endpoint = _dateRangeEndpoint(
      _endpoints.stravaActivitiesEndpoint,
      startDate,
      endDate,
    );
    final json = await _apiClient.postJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  /// Queues a Strava gear sync (`POST /api/v1/strava/gear`).
  Future<IntegrationJobStatus> syncStravaGear() async {
    final json = await _apiClient.postJsonObject(
      _endpoints.stravaGearEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  /// Queues disconnecting Strava after step-up verification
  /// (`POST /api/v1/strava/unlink`).
  Future<IntegrationJobStatus> unlinkStrava(StepUpPayload stepUp) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.stravaUnlinkEndpoint,
      body: <String, dynamic>{'step_up': stepUp.toJson()},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  // ── Garmin Connect ───────────────────────────────────────────────────────

  /// Starts linking a Garmin Connect account (`POST /api/v1/garmin/link`).
  Future<IntegrationJobStatus> linkGarmin({
    required String username,
    required String password,
    bool isCn = false,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.garminLinkEndpoint,
      body: <String, dynamic>{
        'username': username.trim(),
        'password': password,
        'is_cn': isCn,
      },
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  /// Submits the MFA code for an active Garmin link job
  /// (`POST /api/v1/garmin/mfa`).
  Future<void> submitGarminMfa(String mfaCode) async {
    await _apiClient.postVoid(
      _endpoints.garminMfaEndpoint,
      body: <String, dynamic>{'mfa_code': mfaCode.trim()},
    );
  }

  /// Queues a Garmin Connect activity sync (`POST /api/v1/garmin/activities`).
  Future<IntegrationJobStatus> syncGarminActivities({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    _validateDateRange(startDate, endDate);
    final endpoint = _dateRangeEndpoint(
      _endpoints.garminActivitiesEndpoint,
      startDate,
      endDate,
    );
    final json = await _apiClient.postJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  /// Queues a Garmin Connect gear sync (`POST /api/v1/garmin/gear`).
  Future<IntegrationJobStatus> syncGarminGear() async {
    final json = await _apiClient.postJsonObject(
      _endpoints.garminGearEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  /// Queues a Garmin Connect health sync (`POST /api/v1/garmin/health`),
  /// enforcing the backend's 31-day inclusive limit before sending.
  Future<IntegrationJobStatus> syncGarminHealth({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    _validateDateRange(startDate, endDate, maxDays: maxGarminHealthDays);
    final endpoint = _dateRangeEndpoint(
      _endpoints.garminHealthEndpoint,
      startDate,
      endDate,
    );
    final json = await _apiClient.postJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  /// Unlinks Garmin Connect after step-up verification
  /// (`POST /api/v1/garmin/unlink`).
  Future<void> unlinkGarmin(StepUpPayload stepUp) async {
    await _apiClient.postVoid(
      _endpoints.garminUnlinkEndpoint,
      body: <String, dynamic>{'step_up': stepUp.toJson()},
    );
  }

  // ── Jobs ─────────────────────────────────────────────────────────────────

  /// Reads the status of a background integration job (`GET /api/v1/jobs/{id}`).
  Future<IntegrationJobStatus> getJobStatus(String jobId) async {
    final json = await _apiClient.getJsonObject(
      _endpoints.jobEndpoint(jobId),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return IntegrationJobStatus.fromJson(json);
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  static String formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Inclusive calendar-day count between [startDate] and [endDate].
  static int inclusiveDayCount(DateTime startDate, DateTime endDate) {
    final start = DateTime.utc(startDate.year, startDate.month, startDate.day);
    final end = DateTime.utc(endDate.year, endDate.month, endDate.day);
    return end.difference(start).inDays + 1;
  }

  String _dateRangeEndpoint(
    String path,
    DateTime startDate,
    DateTime endDate,
  ) {
    return Uri(
      path: path,
      queryParameters: <String, String>{
        'start_date': formatDate(startDate),
        'end_date': formatDate(endDate),
      },
    ).toString();
  }

  void _validateDateRange(
    DateTime startDate,
    DateTime endDate, {
    int? maxDays,
  }) {
    final days = inclusiveDayCount(startDate, endDate);
    if (days < 1) {
      throw ArgumentError('End date must not be before start date.');
    }
    if (maxDays != null && days > maxDays) {
      throw ArgumentError('Date range cannot exceed $maxDays days.');
    }
  }
}

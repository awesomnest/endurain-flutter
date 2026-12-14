import 'package:endurain/core/config/app_config.dart';

/// Builds API endpoint paths from [AppConfig.apiBasePath].
///
/// All path getters replace the hard-coded `/api/v1` prefix with
/// [AppConfig.apiBasePath], so a future API version bump or multi-environment
/// deployment only requires changing [AppConfig.apiBasePath] in one place.
///
/// Header names, timeouts, and multipart field names remain in
/// `ApiConstants`.
class ApiEndpoints {
  const ApiEndpoints([this._config = AppConfig.defaults]);

  /// Shared instance for the default [AppConfig]. Tests and call sites that do
  /// not need a custom base path can reuse this instead of allocating one.
  static const ApiEndpoints defaults = ApiEndpoints();

  final AppConfig _config;

  String get _base => _config.apiBasePath;

  // Sign-in, session renewal and sign-out. Every answer of login, MFA
  // verification, password change and the token exchange carries a
  // `next_step` (see `SignInFlow`).
  String get tokenEndpoint => '$_base/auth/login';
  String get mfaVerifyEndpoint => '$_base/auth/mfa/verify';
  String get passwordChangeEndpoint => '$_base/auth/password-change';
  String get refreshEndpoint => '$_base/auth/refresh';
  String get logoutEndpoint => '$_base/auth/logout';

  /// PKCE exchange of a sign-in session, for password and SSO sign-ins alike.
  String sessionTokensEndpoint(String sessionId) =>
      '$_base/auth/sessions/${Uri.encodeComponent(sessionId)}/tokens';

  // SSO/OAuth endpoints
  String get idpListEndpoint => '$_base/public/idp';
  String get idpLoginEndpoint => '$_base/public/idp/login';

  /// The icon an administrator uploaded for the provider [slug].
  String idpIconEndpoint(String slug) =>
      '$_base/public/idp/${Uri.encodeComponent(slug)}/icon';

  // Authenticated profile endpoints.
  String get profileEndpoint => '$_base/profile';
  String get profilePhotoEndpoint => '$_base/profile/photo';
  String get profilePrivacyEndpoint => '$_base/profile/privacy';
  String get profileEmailChangeEndpoint => '$_base/profile/email/change';
  String get profileEmailChangeResendEndpoint =>
      '$_base/profile/email/change/resend';
  String get profileUsernameChangeEndpoint => '$_base/profile/username/change';
  String get profilePasswordChangeEndpoint => '$_base/profile/password/change';

  /// Queues the deletion of the signed-in account after a step-up
  /// verification (`202`).
  String get deleteAccountEndpoint => '$_base/profile/delete-account';

  // Profile goals endpoints.
  String get goalsEndpoint => '$_base/profile/goals';
  String get goalsResultsEndpoint => '$_base/profile/goals/results';
  String goalEndpoint(String goalId) =>
      '$_base/profile/goals/${Uri.encodeComponent(goalId)}';

  // Profile MFA & backup codes endpoints.
  String get mfaStatusEndpoint => '$_base/profile/mfa/status';
  String get mfaSetupEndpoint => '$_base/profile/mfa/setup';
  String get mfaEnableEndpoint => '$_base/profile/mfa/enable';
  String get mfaDisableEndpoint => '$_base/profile/mfa/disable';
  String get mfaBackupCodesEndpoint => '$_base/profile/mfa/backup-codes';
  String get mfaBackupCodesStatusEndpoint =>
      '$_base/profile/mfa/backup-codes/status';

  // Profile sessions endpoints.
  String get profileSessionsEndpoint => '$_base/profile/sessions';
  String get profileSessionsRevokeEndpoint => '$_base/profile/sessions/revoke';
  String profileSessionEndpoint(String sessionId) =>
      '$_base/profile/sessions/${Uri.encodeComponent(sessionId)}';

  // Profile known devices endpoints.
  String get profileDevicesEndpoint => '$_base/profile/devices';
  String get profileDevicesDeleteOthersEndpoint =>
      '$_base/profile/devices/delete-others';
  String profileDeviceDeleteEndpoint(String deviceId) =>
      '$_base/profile/devices/${Uri.encodeComponent(deviceId)}/delete';

  // Profile API keys endpoints.
  String get profileApiKeysEndpoint => '$_base/profile/api-keys';
  String profileApiKeyEndpoint(String apiKeyId) =>
      '$_base/profile/api-keys/${Uri.encodeComponent(apiKeyId)}';
  String profileApiKeyRevokeEndpoint(String apiKeyId) =>
      '$_base/profile/api-keys/${Uri.encodeComponent(apiKeyId)}/revoke';

  // Notifications endpoints.
  String get notificationsEndpoint => '$_base/notifications';
  String get notificationsUnreadCountEndpoint =>
      '$_base/notifications/unread-count';
  String get notificationsMarkReadEndpoint => '$_base/notifications/read';
  String notificationEndpoint(String notificationId) =>
      '$_base/notifications/${Uri.encodeComponent(notificationId)}';
  String notificationMarkReadEndpoint(String notificationId) =>
      '$_base/notifications/${Uri.encodeComponent(notificationId)}/read';

  // Self-service sign-up, and sending its verification email again.
  String get signUpRequestEndpoint => '$_base/public/sign-up/request';
  String get signUpResendEndpoint => '$_base/public/sign-up/resend';

  // Server settings public endpoint
  String get serverSettingsEndpoint => '$_base/public/server-settings';

  // Activity & bulk-import endpoints.
  String get activitiesEndpoint => '$_base/activities';
  String get activitySummariesEndpoint => '$_base/activities/summaries';
  String get activityUploadEndpoint => '$_base/activities/upload';
  String get activityBulkImportEndpoint => '$_base/activities/bulk-import';
  String get activityBulkImportFolderEndpoint =>
      '$_base/activities/bulk-import/folder';

  // Background jobs endpoints.
  String get jobsEndpoint => '$_base/jobs';

  /// A background job, such as the one an upload starts (`202`).
  String jobEndpoint(String jobId) =>
      '$_base/jobs/${Uri.encodeComponent(jobId)}';

  // Wahoo integration endpoints.
  String get wahooStatusEndpoint => '$_base/wahoo/status';
  String get wahooClientEndpoint => '$_base/wahoo/client';
  String get wahooStateEndpoint => '$_base/wahoo/state';
  String get wahooLinkEndpoint => '$_base/wahoo/link';
  String get wahooActivitiesEndpoint => '$_base/wahoo/activities';
  String get wahooUnlinkEndpoint => '$_base/wahoo/unlink';

  // Strava integration endpoints.
  String get stravaLinkEndpoint => '$_base/strava/link';
  String get stravaActivitiesEndpoint => '$_base/strava/activities';
  String get stravaGearEndpoint => '$_base/strava/gear';
  String get stravaImportGearEndpoint => '$_base/strava/import/gear';
  String get stravaClientEndpoint => '$_base/strava/client';
  String get stravaStateEndpoint => '$_base/strava/state';
  String get stravaUnlinkEndpoint => '$_base/strava/unlink';

  // Garmin integration endpoints.
  String get garminLinkEndpoint => '$_base/garmin/link';
  String get garminMfaEndpoint => '$_base/garmin/mfa';
  String get garminActivitiesEndpoint => '$_base/garmin/activities';
  String get garminGearEndpoint => '$_base/garmin/gear';
  String get garminHealthEndpoint => '$_base/garmin/health';
  String get garminUnlinkEndpoint => '$_base/garmin/unlink';

  // Health & Wellness endpoints (Steps, Sleep, RHR, Weight, Water, Targets, Wear OS batch sync).
  String get healthSyncBatchEndpoint => '$_base/health/sync/batch';
  String get healthStepsEndpoint => '$_base/health/steps';
  String get healthStepsChartEndpoint => '$_base/health/steps/chart';
  String get healthSleepEndpoint => '$_base/health/sleep';
  String healthSleepDetailEndpoint(String sleepId) =>
      '$_base/health/sleep/${Uri.encodeComponent(sleepId)}';
  String get healthSleepChartEndpoint => '$_base/health/sleep/chart';
  String get healthRestingHrChartEndpoint =>
      '$_base/health/sleep/chart/resting-heart-rate';
  String get healthWeightEndpoint => '$_base/health/weight';
  String healthWeightDetailEndpoint(String weightId) =>
      '$_base/health/weight/${Uri.encodeComponent(weightId)}';
  String get healthWeightChartEndpoint => '$_base/health/weight/chart';
  String get healthWaterEndpoint => '$_base/health/water';
  String healthWaterDetailEndpoint(String waterId) =>
      '$_base/health/water/${Uri.encodeComponent(waterId)}';
  String get healthWaterChartEndpoint => '$_base/health/water/chart';
  String get healthTargetsEndpoint => '$_base/health/targets';

  /// Whether [path] is a job path on this API (the `Content-Location` a `202`
  /// names), so a server-supplied header can never steer the client's bearer
  /// token to another route.
  bool isJobPath(String path) {
    final prefix = '$_base/jobs/';
    if (!path.startsWith(prefix) || path.contains('?') || path.contains('#')) {
      return false;
    }
    final id = path.substring(prefix.length);
    return id.isNotEmpty && !id.contains('/') && !id.contains('..');
  }
}

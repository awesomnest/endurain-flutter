import 'package:endurain/core/config/api_endpoints.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/security/models/security_models.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';

/// Authenticated HTTP service for password change, TOTP 2FA, backup codes,
/// active sessions, known devices, and API keys.
class SecurityService {
  SecurityService({
    required ApiClient apiClient,
    ApiEndpoints endpoints = ApiEndpoints.defaults,
  }) : _apiClient = apiClient,
       _endpoints = endpoints;

  final ApiClient _apiClient;
  final ApiEndpoints _endpoints;

  Future<AccountSecurityMeta> getAccountSecurityMeta() async {
    final json = await _apiClient.getJsonObject(
      _endpoints.profileEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return AccountSecurityMeta.fromProfileJson(json);
  }

  Future<void> changePassword({
    required String newPassword,
    required StepUpPayload stepUp,
    bool revokeOtherSessions = true,
  }) async {
    await _apiClient.postVoid(
      _endpoints.profilePasswordChangeEndpoint,
      body: {
        'password': newPassword,
        'revoke_other_sessions': revokeOtherSessions,
        'step_up': stepUp.toJson(),
      },
      failureCode: AppErrorCode.passwordChangeFailed,
    );
  }

  Future<MfaStatus> getMfaStatus() async {
    final json = await _apiClient.getJsonObject(
      _endpoints.mfaStatusEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return MfaStatus.fromJson(json);
  }

  Future<MfaSetupData> startMfaSetup() async {
    final json = await _apiClient.postJsonObject(
      _endpoints.mfaSetupEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return MfaSetupData.fromJson(json);
  }

  Future<GeneratedBackupCodes> enableMfa({
    required String totpCode,
    required StepUpPayload stepUp,
    bool revokeOtherSessions = true,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.mfaEnableEndpoint,
      body: {
        'totp_code': totpCode.trim(),
        'revoke_other_sessions': revokeOtherSessions,
        'step_up': stepUp.toJson(),
      },
      failureCode: AppErrorCode.mfaVerificationFailed,
    );
    return GeneratedBackupCodes.fromJson(json);
  }

  Future<void> disableMfa({
    required StepUpPayload stepUp,
    bool revokeOtherSessions = true,
  }) async {
    await _apiClient.postVoid(
      _endpoints.mfaDisableEndpoint,
      body: {
        'revoke_other_sessions': revokeOtherSessions,
        'step_up': stepUp.toJson(),
      },
      failureCode: AppErrorCode.mfaVerificationFailed,
    );
  }

  Future<BackupCodesStatus> getBackupCodesStatus() async {
    final json = await _apiClient.getJsonObject(
      _endpoints.mfaBackupCodesStatusEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return BackupCodesStatus.fromJson(json);
  }

  Future<GeneratedBackupCodes> regenerateBackupCodes({
    required StepUpPayload stepUp,
    bool revokeOtherSessions = true,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.mfaBackupCodesEndpoint,
      body: {
        'revoke_other_sessions': revokeOtherSessions,
        'step_up': stepUp.toJson(),
      },
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return GeneratedBackupCodes.fromJson(json);
  }

  Future<List<UserSessionItem>> listSessions({
    int pageNumber = 1,
    int numRecords = 100,
  }) async {
    final endpoint = Uri(
      path: _endpoints.profileSessionsEndpoint,
      queryParameters: {
        'page_number': '$pageNumber',
        'num_records': '$numRecords',
      },
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, UserSessionItem.fromJson);
  }

  Future<void> revokeSession(String sessionId) async {
    await _apiClient.delete(
      _endpoints.profileSessionEndpoint(sessionId),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  Future<void> revokeOtherSessions() async {
    final endpoint = Uri(
      path: _endpoints.profileSessionsRevokeEndpoint,
      queryParameters: const {'keep_current': 'true'},
    ).toString();
    await _apiClient.postVoid(endpoint);
  }

  Future<List<KnownDeviceItem>> listKnownDevices({
    int pageNumber = 1,
    int numRecords = 100,
  }) async {
    final endpoint = Uri(
      path: _endpoints.profileDevicesEndpoint,
      queryParameters: {
        'page_number': '$pageNumber',
        'num_records': '$numRecords',
      },
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, KnownDeviceItem.fromJson);
  }

  Future<void> deleteDevice(String deviceId, StepUpPayload stepUp) async {
    await _apiClient.postVoid(
      _endpoints.profileDeviceDeleteEndpoint(deviceId),
      body: {'step_up': stepUp.toJson()},
    );
  }

  Future<void> deleteOtherDevices(StepUpPayload stepUp) async {
    await _apiClient.postVoid(
      _endpoints.profileDevicesDeleteOthersEndpoint,
      body: {'step_up': stepUp.toJson()},
    );
  }

  Future<List<UserApiKeyItem>> listApiKeys({
    int pageNumber = 1,
    int numRecords = 100,
  }) async {
    final endpoint = Uri(
      path: _endpoints.profileApiKeysEndpoint,
      queryParameters: {
        'page_number': '$pageNumber',
        'num_records': '$numRecords',
      },
    ).toString();
    final json = await _apiClient.getJsonObject(
      endpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return _parseItems(json, UserApiKeyItem.fromJson);
  }

  Future<CreatedApiKey> createApiKey({
    required String name,
    required List<String> scopes,
    DateTime? expiresAt,
    required StepUpPayload stepUp,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.profileApiKeysEndpoint,
      body: {
        'name': name.trim(),
        'scopes': scopes,
        if (expiresAt != null) 'expires_at': expiresAt.toUtc().toIso8601String(),
        'step_up': stepUp.toJson(),
      },
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return CreatedApiKey.fromJson(json);
  }

  Future<void> revokeApiKey(String apiKeyId) async {
    await _apiClient.postVoid(_endpoints.profileApiKeyRevokeEndpoint(apiKeyId));
  }

  Future<void> deleteApiKey(String apiKeyId) async {
    await _apiClient.delete(
      _endpoints.profileApiKeyEndpoint(apiKeyId),
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  List<T> _parseItems<T>(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final raw = json['items'];
    if (raw is! List) return <T>[];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>)
          fromJson(item)
        else if (item is Map)
          fromJson(item.map((k, v) => MapEntry(k.toString(), v))),
    ];
  }
}

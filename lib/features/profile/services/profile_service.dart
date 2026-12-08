import 'package:endurain/core/config/api_endpoints.dart';
import 'package:endurain/core/constants/api_constants.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/core/network/api_response.dart';
import 'package:endurain/core/utils/json_parsing.dart';
import 'package:endurain/features/profile/models/profile_models.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';
import 'package:http/http.dart' as http;

/// Authenticated HTTP service for `/api/v1/profile*` (profile, avatar, email,
/// username, and privacy settings).
class ProfileService {
  ProfileService({
    required ApiClient apiClient,
    Future<String?> Function()? readServerOrigin,
    ApiEndpoints endpoints = ApiEndpoints.defaults,
  }) : _apiClient = apiClient,
       _readServerOrigin = readServerOrigin,
       _endpoints = endpoints;

  final ApiClient _apiClient;
  final Future<String?> Function()? _readServerOrigin;
  final ApiEndpoints _endpoints;

  Future<UserProfile> getProfile() async {
    final json = await _apiClient.getJsonObject(
      _endpoints.profileEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final origin = await _safeReadOrigin();
    return UserProfile.fromJson(
      json,
      resolvePhotoUrl: (raw) => resolveProfilePhotoUrl(raw, origin: origin),
    );
  }

  Future<UserProfile> updateProfile(
    ProfileUpdateDraft draft,
    int version,
  ) async {
    final json = await _apiClient.patchJsonObject(
      _endpoints.profileEndpoint,
      body: draft.toJson(),
      extraHeaders: {ApiConstants.ifMatchHeader: '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final origin = await _safeReadOrigin();
    return UserProfile.fromJson(
      json,
      resolvePhotoUrl: (raw) => resolveProfilePhotoUrl(raw, origin: origin),
    );
  }

  Future<String?> uploadAvatar(String filePath) async {
    final streamed = await _apiClient.uploadFile(
      _endpoints.profilePhotoEndpoint,
      filePath,
      'file',
      method: 'PUT',
    );
    final response = await http.Response.fromStream(streamed);
    final json = ApiResponse.decodeOk(
      response,
      AppErrorCode.unexpectedResponseFormat,
      ApiResponse.decodeJsonObject,
    );
    final origin = await _safeReadOrigin();
    return resolveProfilePhotoUrl(jsonString(json['photo_path']), origin: origin);
  }

  Future<void> deleteAvatar() async {
    await _apiClient.delete(
      _endpoints.profilePhotoEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  Future<UserProfile> requestEmailChange(
    String email,
    StepUpPayload stepUp, {
    bool revokeOtherSessions = true,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.profileEmailChangeEndpoint,
      body: {
        'email': email.trim(),
        'revoke_other_sessions': revokeOtherSessions,
        'step_up': stepUp.toJson(),
      },
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final origin = await _safeReadOrigin();
    return UserProfile.fromJson(
      json,
      resolvePhotoUrl: (raw) => resolveProfilePhotoUrl(raw, origin: origin),
    );
  }

  Future<void> resendEmailChange() async {
    await _apiClient.postVoid(_endpoints.profileEmailChangeResendEndpoint);
  }

  Future<void> cancelEmailChange() async {
    await _apiClient.delete(
      _endpoints.profileEmailChangeEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
  }

  Future<UserProfile> changeUsername(
    String username,
    StepUpPayload stepUp, {
    bool revokeOtherSessions = true,
  }) async {
    final json = await _apiClient.postJsonObject(
      _endpoints.profileUsernameChangeEndpoint,
      body: {
        'username': username.trim(),
        'revoke_other_sessions': revokeOtherSessions,
        'step_up': stepUp.toJson(),
      },
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    final origin = await _safeReadOrigin();
    return UserProfile.fromJson(
      json,
      resolvePhotoUrl: (raw) => resolveProfilePhotoUrl(raw, origin: origin),
    );
  }

  Future<UserPrivacySettings> getPrivacySettings() async {
    final json = await _apiClient.getJsonObject(
      _endpoints.profilePrivacyEndpoint,
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return UserPrivacySettings.fromJson(json);
  }

  Future<UserPrivacySettings> updatePrivacySettings(
    UserPrivacySettings settings,
    int version,
  ) async {
    final json = await _apiClient.patchJsonObject(
      _endpoints.profilePrivacyEndpoint,
      body: settings.toJson(),
      extraHeaders: {ApiConstants.ifMatchHeader: '"$version"'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );
    return UserPrivacySettings.fromJson(json);
  }

  /// Resolves a server-relative photo path against [origin] when needed.
  static String? resolveProfilePhotoUrl(String? raw, {String? origin}) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (origin == null || origin.isEmpty) return trimmed;
    final cleanOrigin = origin.endsWith('/')
        ? origin.substring(0, origin.length - 1)
        : origin;
    final cleanPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$cleanOrigin$cleanPath';
  }

  Future<String?> _safeReadOrigin() async {
    try {
      return await _readServerOrigin?.call();
    } catch (_) {
      return null;
    }
  }
}

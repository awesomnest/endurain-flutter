import 'dart:convert';

import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

/// All 15 backend-allowed scopes for user API keys (`modules/auth/api_keys/constants.py`).
const List<String> kAllowedApiKeyScopes = <String>[
  'account',
  'activities:read',
  'activities:write',
  'activities:upload',
  'followers:read',
  'followers:write',
  'gears:read',
  'gears:write',
  'health:read',
  'health:write',
  'health-targets:read',
  'health-targets:write',
  'notifications:read',
  'notifications:write',
  'users:read',
];

/// Basic account security flags read from `GET /api/v1/profile`.
@immutable
class AccountSecurityMeta {
  const AccountSecurityMeta({
    required this.hasLocalPassword,
    required this.accountLabel,
  });

  final bool hasLocalPassword;
  final String accountLabel;

  factory AccountSecurityMeta.fromProfileJson(Map<String, dynamic> json) {
    final email = jsonString(json['email']) ?? '';
    final username = jsonString(json['username']) ?? '';
    return AccountSecurityMeta(
      hasLocalPassword: jsonBool(json['has_local_password']) ?? true,
      accountLabel: email.isNotEmpty
          ? email
          : (username.isNotEmpty ? username : 'user'),
    );
  }
}

/// Overall MFA enrolment state from `GET /api/v1/profile/mfa/status`.
@immutable
class MfaStatus {
  const MfaStatus({
    required this.mfaEnabled,
    this.factorCount = 0,
  });

  final bool mfaEnabled;
  final int factorCount;

  factory MfaStatus.fromJson(Map<String, dynamic> json) {
    final raw = json['factors'];
    return MfaStatus(
      mfaEnabled: jsonBool(json['mfa_enabled']) ?? false,
      factorCount: raw is List ? raw.length : 0,
    );
  }
}

/// Setup secret & base64 PNG QR image from `POST /api/v1/profile/mfa/setup`.
@immutable
class MfaSetupData {
  const MfaSetupData({
    required this.secret,
    required this.qrCode,
    this.appName = 'Endurain',
  });

  final String secret;
  final String qrCode;
  final String appName;

  /// Decodes the base64 PNG QR image, stripping any `data:image/png;base64,`
  /// data URI prefix.
  Uint8List? decodeQrBytes() {
    var raw = qrCode.trim();
    if (raw.isEmpty) return null;
    final commaIdx = raw.indexOf(',');
    if (raw.startsWith('data:') && commaIdx != -1) {
      raw = raw.substring(commaIdx + 1);
    }
    try {
      return base64Decode(raw.replaceAll(RegExp(r'\s+'), ''));
    } catch (_) {
      return null;
    }
  }

  /// Builds a standard `otpauth://totp/...` deep link for authenticator apps.
  Uri buildOtpAuthUri(String accountLabel) {
    final issuer = appName.trim().isEmpty ? 'Endurain' : appName.trim();
    final label = '${Uri.encodeComponent(issuer)}:'
        '${Uri.encodeComponent(accountLabel)}';
    return Uri(
      scheme: 'otpauth',
      host: 'totp',
      path: '/$label',
      queryParameters: {'secret': secret, 'issuer': issuer},
    );
  }

  factory MfaSetupData.fromJson(Map<String, dynamic> json) {
    return MfaSetupData(
      secret: jsonRequiredString(json['secret'], 'secret'),
      qrCode: jsonString(json['qr_code']) ?? '',
      appName: jsonString(json['app_name']) ?? 'Endurain',
    );
  }
}

/// Aggregate backup-code counters from `GET /api/v1/profile/mfa/backup-codes/status`.
@immutable
class BackupCodesStatus {
  const BackupCodesStatus({
    required this.total,
    required this.unused,
  });

  final int total;
  final int unused;

  factory BackupCodesStatus.fromJson(Map<String, dynamic> json) {
    return BackupCodesStatus(
      total: jsonInt(json['total']) ?? 0,
      unused: jsonInt(json['unused']) ?? 0,
    );
  }
}

/// One-time plaintext backup codes returned on MFA enable or regeneration.
@immutable
class GeneratedBackupCodes {
  const GeneratedBackupCodes({required this.codes});

  final List<String> codes;

  factory GeneratedBackupCodes.fromJson(Map<String, dynamic> json) {
    final raw = json['codes'];
    return GeneratedBackupCodes(
      codes: [
        if (raw is List)
          for (final item in raw)
            if (item is String && item.isNotEmpty) item,
      ],
    );
  }
}

/// Active session row from `GET /api/v1/profile/sessions`.
@immutable
class UserSessionItem {
  const UserSessionItem({
    required this.id,
    required this.ipAddress,
    required this.deviceType,
    required this.operatingSystem,
    required this.operatingSystemVersion,
    required this.browser,
    required this.browserVersion,
    required this.lastActivityAt,
    required this.isCurrent,
  });

  final String id;
  final String ipAddress;
  final String deviceType;
  final String operatingSystem;
  final String operatingSystemVersion;
  final String browser;
  final String browserVersion;
  final DateTime lastActivityAt;
  final bool isCurrent;

  String get displayLabel {
    final clientBase = browser.isNotEmpty ? browser : deviceType;
    final client = browser.isNotEmpty && browserVersion.isNotEmpty
        ? '$clientBase $browserVersion'
        : clientBase;
    final osBase = operatingSystem.isNotEmpty ? operatingSystem : 'Unknown OS';
    final os = operatingSystem.isNotEmpty && operatingSystemVersion.isNotEmpty
        ? '$osBase $operatingSystemVersion'
        : osBase;
    return '$client · $os';
  }

  factory UserSessionItem.fromJson(Map<String, dynamic> json) {
    return UserSessionItem(
      id: jsonRequiredString(json['id'], 'id'),
      ipAddress: jsonString(json['ip_address']) ?? '',
      deviceType: jsonString(json['device_type']) ?? '',
      operatingSystem: jsonString(json['operating_system']) ?? '',
      operatingSystemVersion:
          jsonString(json['operating_system_version']) ?? '',
      browser: jsonString(json['browser']) ?? '',
      browserVersion: jsonString(json['browser_version']) ?? '',
      lastActivityAt:
          jsonDateTime(json['last_activity_at']) ?? DateTime.now().toUtc(),
      isCurrent: jsonBool(json['is_current']) ?? false,
    );
  }
}

/// Known sign-in device row from `GET /api/v1/profile/devices`.
@immutable
class KnownDeviceItem {
  const KnownDeviceItem({
    required this.id,
    this.browser,
    this.operatingSystem,
    this.deviceType,
    required this.lastSeenAt,
    required this.isCurrent,
  });

  final String id;
  final String? browser;
  final String? operatingSystem;
  final String? deviceType;
  final DateTime lastSeenAt;
  final bool isCurrent;

  String get displayLabel {
    final parts = <String>[
      if (browser != null && browser!.isNotEmpty) browser!,
      if (operatingSystem != null && operatingSystem!.isNotEmpty)
        operatingSystem!,
      if (deviceType != null && deviceType!.isNotEmpty) deviceType!,
    ];
    return parts.isEmpty ? 'Recognized Device' : parts.join(' · ');
  }

  factory KnownDeviceItem.fromJson(Map<String, dynamic> json) {
    return KnownDeviceItem(
      id: jsonRequiredString(json['id'], 'id'),
      browser: jsonString(json['browser']),
      operatingSystem: jsonString(json['operating_system']),
      deviceType: jsonString(json['device_type']),
      lastSeenAt: jsonDateTime(json['last_seen_at']) ?? DateTime.now().toUtc(),
      isCurrent: jsonBool(json['is_current']) ?? false,
    );
  }
}

/// API key metadata row from `GET /api/v1/profile/api-keys`.
@immutable
class UserApiKeyItem {
  const UserApiKeyItem({
    required this.id,
    required this.name,
    required this.keyPrefix,
    required this.scopes,
    required this.expiresAt,
    this.lastUsedAt,
    required this.isActive,
  });

  final String id;
  final String name;
  final String keyPrefix;
  final List<String> scopes;
  final DateTime expiresAt;
  final DateTime? lastUsedAt;
  final bool isActive;

  factory UserApiKeyItem.fromJson(Map<String, dynamic> json) {
    final rawScopes = json['scopes'];
    return UserApiKeyItem(
      id: jsonRequiredString(json['id'], 'id'),
      name: jsonString(json['name']) ?? '',
      keyPrefix: jsonString(json['key_prefix']) ?? '',
      scopes: [
        if (rawScopes is List)
          for (final item in rawScopes)
            if (item is String && item.isNotEmpty) item,
      ],
      expiresAt: jsonDateTime(json['expires_at']) ?? DateTime.now().toUtc(),
      lastUsedAt: jsonDateTime(json['last_used_at']),
      isActive: jsonBool(json['is_active']) ?? false,
    );
  }
}

/// Newly created API key including its one-time raw secret [rawKey].
@immutable
class CreatedApiKey {
  const CreatedApiKey({required this.item, required this.rawKey});

  final UserApiKeyItem item;
  final String rawKey;

  factory CreatedApiKey.fromJson(Map<String, dynamic> json) {
    return CreatedApiKey(
      item: UserApiKeyItem.fromJson(json),
      rawKey: jsonRequiredString(json['key'], 'key'),
    );
  }
}

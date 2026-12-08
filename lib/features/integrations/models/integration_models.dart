import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

/// Account-level integration and security flags read from `GET /api/v1/profile`.
@immutable
class IntegrationOverview {
  const IntegrationOverview({
    this.isStravaLinked = false,
    this.stravaRevokedAt,
    this.stravaDataDeletionAt,
    this.isGarminLinked = false,
    this.integrationsVersion = 0,
    this.hasLocalPassword = true,
    this.mfaEnabled = false,
  });

  final bool isStravaLinked;
  final DateTime? stravaRevokedAt;
  final DateTime? stravaDataDeletionAt;
  final bool isGarminLinked;
  final int integrationsVersion;
  final bool hasLocalPassword;
  final bool mfaEnabled;

  /// Whether Strava revoked access and data is scheduled for deletion unless
  /// the user re-links.
  bool get isStravaRevoked => stravaRevokedAt != null;

  factory IntegrationOverview.fromProfileJson(Map<String, dynamic> json) {
    return IntegrationOverview(
      isStravaLinked: jsonBool(json['is_strava_linked']) ?? false,
      stravaRevokedAt: jsonDateTime(json['strava_revoked_at']),
      stravaDataDeletionAt: jsonDateTime(json['strava_data_deletion_at']),
      isGarminLinked:
          jsonBool(json['is_garminconnect_linked']) ??
          jsonBool(json['is_garmin_linked']) ??
          false,
      integrationsVersion: jsonInt(json['integrations_version']) ?? 0,
      hasLocalPassword: jsonBool(json['has_local_password']) ?? true,
      mfaEnabled: jsonBool(json['mfa_enabled']) ?? false,
    );
  }
}

/// Status of the user's Wahoo Cloud integration from `GET /api/v1/wahoo/status`.
@immutable
class WahooStatus {
  const WahooStatus({
    this.clientConfigured = false,
    this.linked = false,
    this.wahooUserId,
    this.lastSyncedAt,
    this.version = 0,
  });

  final bool clientConfigured;
  final bool linked;
  final String? wahooUserId;
  final DateTime? lastSyncedAt;
  final int version;

  factory WahooStatus.fromJson(Map<String, dynamic> json) {
    return WahooStatus(
      clientConfigured: jsonBool(json['client_configured']) ?? false,
      linked: jsonBool(json['linked']) ?? false,
      wahooUserId: jsonString(json['wahoo_user_id']),
      lastSyncedAt: jsonDateTime(json['last_synced_at']),
      version: jsonInt(json['version']) ?? 0,
    );
  }
}

/// One-time OAuth authorize URL returned by `POST /api/v1/wahoo/state`.
@immutable
class WahooStateResult {
  const WahooStateResult({required this.authorizeUrl});

  final String authorizeUrl;

  factory WahooStateResult.fromJson(Map<String, dynamic> json) {
    return WahooStateResult(
      authorizeUrl: jsonRequiredString(json['authorize_url'], 'authorize_url'),
    );
  }
}

/// Unified background job status returned by integration link/sync/unlink and
/// `GET /api/v1/jobs/{jobId}` endpoints.
@immutable
class IntegrationJobStatus {
  const IntegrationJobStatus({
    required this.id,
    required this.kind,
    required this.status,
    this.mfaRequired = false,
    this.errorCode,
    this.filesTotal,
    this.filesDone,
    this.filesFailed,
  });

  final String id;
  final String kind;
  final String status;
  final bool mfaRequired;
  final String? errorCode;
  final int? filesTotal;
  final int? filesDone;
  final int? filesFailed;

  bool get isTerminal => status == 'succeeded' || status == 'failed';
  bool get isActive => !isTerminal;
  bool get isSucceeded => status == 'succeeded';
  bool get isFailed => status == 'failed';

  /// Human-readable label for the job kind.
  String get kindLabel {
    return switch (kind) {
      'activity_refresh' => 'Activity refresh',
      'garmin_link' => 'Garmin Connect sign-in',
      'garmin_sync_gear' => 'Garmin gear sync',
      'garmin_sync_health' => 'Garmin health sync',
      'strava_link' => 'Strava link',
      'strava_gear' => 'Strava gear sync',
      'strava_unlink' => 'Strava disconnect',
      _ => kind.replaceAll('_', ' '),
    };
  }

  /// Human-readable completion summary including processed file counts when
  /// reported by the server.
  String get completionSummary {
    final total = filesTotal;
    if (total != null && total > 0) {
      final synced = filesDone ?? 0;
      final failed = filesFailed ?? 0;
      return failed > 0
          ? '$kindLabel completed ($synced/$total synced, $failed failed).'
          : '$kindLabel completed ($synced/$total synced).';
    }
    return '$kindLabel completed.';
  }

  factory IntegrationJobStatus.fromJson(Map<String, dynamic> json) {
    return IntegrationJobStatus(
      id: jsonRequiredString(json['id'], 'id'),
      kind: jsonString(json['kind']) ?? 'unknown',
      status: jsonString(json['status']) ?? 'queued',
      mfaRequired: jsonBool(json['mfa_required']) ?? false,
      errorCode: jsonString(json['error_code']),
      filesTotal: jsonInt(json['files_total']),
      filesDone: jsonInt(json['files_done']),
      filesFailed: jsonInt(json['files_failed']),
    );
  }
}

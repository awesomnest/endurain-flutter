import 'package:endurain/core/utils/json_parsing.dart';
import 'package:material_ui/material_ui.dart';

/// All notification types emitted by `/api/v1/notifications`.
enum AppNotificationType {
  newActivity('new_activity'),
  duplicateActivity('duplicate_activity'),
  newFollowerRequest('new_follower_request'),
  newFollowerRequestAccepted('new_follower_request_accepted'),
  garminTokenExpired('garmin_token_expired'),
  stravaTokenExpired('strava_token_expired'),
  stravaDataDeleted('strava_data_deleted'),
  idpLinked('idp_linked'),
  accountSecurityChanged('account_security_changed'),
  newDeviceSignIn('new_device_sign_in'),
  adminNewSignUpApprovalRequest('admin_new_sign_up_approval_request'),
  adminUserPromoted('admin_user_promoted'),
  unknown('unknown');

  const AppNotificationType(this.apiValue);

  final String apiValue;

  static AppNotificationType fromApi(Object? raw) {
    final value = raw?.toString();
    return AppNotificationType.values.firstWhere(
      (item) => item.apiValue == value,
      orElse: () => AppNotificationType.unknown,
    );
  }
}

/// High-level navigation destination for tapping a notification.
enum NotificationNavigationTarget { activity, integrations, security, none }

/// One stored notification returned by `GET /api/v1/notifications`.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.type,
    required this.read,
    required this.createdAt,
    this.options = const <String, dynamic>{},
  });

  final String id;
  final String userId;
  final AppNotificationType type;
  final bool read;
  final DateTime createdAt;
  final Map<String, dynamic> options;

  String? get activityId => jsonString(options['activity_id']);

  NotificationNavigationTarget get navigationTarget => switch (type) {
    AppNotificationType.newActivity ||
    AppNotificationType.duplicateActivity =>
      NotificationNavigationTarget.activity,
    AppNotificationType.garminTokenExpired ||
    AppNotificationType.stravaTokenExpired ||
    AppNotificationType.stravaDataDeleted =>
      NotificationNavigationTarget.integrations,
    AppNotificationType.idpLinked ||
    AppNotificationType.accountSecurityChanged ||
    AppNotificationType.newDeviceSignIn =>
      NotificationNavigationTarget.security,
    _ => NotificationNavigationTarget.none,
  };

  IconData get icon => switch (type) {
    AppNotificationType.newActivity => Icons.directions_run_rounded,
    AppNotificationType.duplicateActivity => Icons.content_copy_rounded,
    AppNotificationType.newFollowerRequest => Icons.person_add_alt_1_outlined,
    AppNotificationType.newFollowerRequestAccepted =>
      Icons.how_to_reg_outlined,
    AppNotificationType.garminTokenExpired ||
    AppNotificationType.stravaTokenExpired => Icons.link_off_rounded,
    AppNotificationType.stravaDataDeleted => Icons.delete_sweep_outlined,
    AppNotificationType.idpLinked => Icons.key_outlined,
    AppNotificationType.accountSecurityChanged => Icons.shield_outlined,
    AppNotificationType.newDeviceSignIn => Icons.devices_outlined,
    AppNotificationType.adminNewSignUpApprovalRequest =>
      Icons.admin_panel_settings_outlined,
    AppNotificationType.adminUserPromoted => Icons.verified_user_outlined,
    AppNotificationType.unknown => Icons.notifications_none_rounded,
  };

  String get title => switch (type) {
    AppNotificationType.newActivity => 'New activity imported',
    AppNotificationType.duplicateActivity => 'Duplicate activity detected',
    AppNotificationType.newFollowerRequest => 'New follow request',
    AppNotificationType.newFollowerRequestAccepted => 'Follow request accepted',
    AppNotificationType.garminTokenExpired => 'Garmin Connect disconnected',
    AppNotificationType.stravaTokenExpired => 'Strava disconnected',
    AppNotificationType.stravaDataDeleted => 'Strava data deleted',
    AppNotificationType.idpLinked => 'Sign-in provider linked',
    AppNotificationType.accountSecurityChanged => 'Account security updated',
    AppNotificationType.newDeviceSignIn => 'New device sign-in',
    AppNotificationType.adminNewSignUpApprovalRequest =>
      'Sign-up awaiting approval',
    AppNotificationType.adminUserPromoted => 'Admin role granted',
    AppNotificationType.unknown => 'Notification',
  };

  String get subtitle {
    final userName = jsonString(options['user_name']);
    final userHandle = jsonString(options['user_username']);
    final actor = userName ?? (userHandle != null ? '@$userHandle' : 'A user');
    return switch (type) {
      AppNotificationType.newActivity =>
        'Tap to view your newly synced activity.',
      AppNotificationType.duplicateActivity =>
        'An uploaded workout matched an existing activity start time.',
      AppNotificationType.newFollowerRequest => '$actor wants to follow you.',
      AppNotificationType.newFollowerRequestAccepted =>
        '$actor accepted your follow request.',
      AppNotificationType.garminTokenExpired =>
        'Your Garmin Connect session expired. Reconnect in Integrations.',
      AppNotificationType.stravaTokenExpired => () {
        final deleteOn = jsonString(options['delete_on']);
        if (deleteOn != null && deleteOn.isNotEmpty) {
          return 'Strava access was revoked. Synced data scheduled for '
              'deletion on $deleteOn unless reconnected.';
        }
        return 'Your Strava token expired. Reconnect in Integrations.';
      }(),
      AppNotificationType.stravaDataDeleted =>
        'Previously synced Strava activities and gear were removed.',
      AppNotificationType.idpLinked => () {
        final provider = jsonString(options['idp_name']) ?? 'an identity provider';
        return 'Linked $provider to your account.';
      }(),
      AppNotificationType.accountSecurityChanged => _securityChangeSubtitle(),
      AppNotificationType.newDeviceSignIn => () {
        final browser = jsonString(options['browser']) ?? 'Unknown client';
        final os = jsonString(options['operating_system']) ?? 'Unknown OS';
        final ip = jsonString(options['ip_address']) ?? '';
        return ip.isNotEmpty ? '$browser on $os ($ip)' : '$browser on $os';
      }(),
      AppNotificationType.adminNewSignUpApprovalRequest =>
        '$actor requested account approval.',
      AppNotificationType.adminUserPromoted =>
        '$actor was promoted to administrator.',
      AppNotificationType.unknown => 'Open to see more details.',
    };
  }

  String _securityChangeSubtitle() {
    final change = jsonString(options['change']) ?? 'security_setting';
    final remaining = jsonInt(options['backup_codes_remaining']);
    if (remaining != null) {
      return 'Backup code used ($remaining remaining).';
    }
    final friendly = change.replaceAll('_', ' ');
    return 'Security change: $friendly.';
  }

  AppNotification copyWith({bool? read}) {
    return AppNotification(
      id: id,
      userId: userId,
      type: type,
      read: read ?? this.read,
      createdAt: createdAt,
      options: options,
    );
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final optionsMap = rawOptions is Map<String, dynamic>
        ? rawOptions
        : rawOptions is Map
        ? rawOptions.map((k, v) => MapEntry(k.toString(), v))
        : const <String, dynamic>{};

    return AppNotification(
      id: jsonRequiredString(json['id'], 'id'),
      userId: jsonString(json['user_id']) ?? '',
      type: AppNotificationType.fromApi(json['type']),
      read: jsonBool(json['read']) ?? false,
      createdAt: jsonDateTime(json['created_at']) ?? DateTime.now().toUtc(),
      options: optionsMap,
    );
  }
}

/// Cursor-paginated slice of notifications from `GET /api/v1/notifications`.
@immutable
class NotificationPage {
  const NotificationPage({
    required this.items,
    this.nextCursor,
  });

  final List<AppNotification> items;
  final String? nextCursor;

  factory NotificationPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <AppNotification>[
      if (rawItems is List)
        for (final item in rawItems)
          if (item is Map<String, dynamic>)
            AppNotification.fromJson(item)
          else if (item is Map)
            AppNotification.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
    ];
    return NotificationPage(
      items: items,
      nextCursor: jsonString(json['next_cursor']),
    );
  }
}

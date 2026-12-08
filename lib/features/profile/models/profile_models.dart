import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

/// Supported profile genders.
const List<(String, String)> kProfileGenders = <(String, String)>[
  ('unspecified', 'Unspecified'),
  ('male', 'Male'),
  ('female', 'Female'),
];

/// Supported profile measurement units.
const List<(String, String)> kProfileUnits = <(String, String)>[
  ('metric', 'Metric (km, m)'),
  ('imperial', 'Imperial (mi, ft)'),
];

/// Supported profile currencies.
const List<(String, String)> kProfileCurrencies = <(String, String)>[
  ('euro', 'Euro (€)'),
  ('dollar', 'Dollar (\$)'),
  ('pound', 'Pound (£)'),
];

/// Supported first day of week options.
const List<(String, String)> kProfileWeekDays = <(String, String)>[
  ('monday', 'Monday'),
  ('sunday', 'Sunday'),
  ('saturday', 'Saturday'),
  ('tuesday', 'Tuesday'),
  ('wednesday', 'Wednesday'),
  ('thursday', 'Thursday'),
  ('friday', 'Friday'),
];

/// Common supported interface languages matching backend `Language` enum.
const List<(String, String)> kProfileLanguages = <(String, String)>[
  ('en', 'English'),
  ('de', 'Deutsch'),
  ('es', 'Español'),
  ('fr', 'Français'),
  ('it', 'Italiano'),
  ('nl', 'Nederlands'),
  ('pt-PT', 'Português'),
  ('pl', 'Polski'),
  ('sl', 'Slovenščina'),
  ('sv', 'Svenska'),
  ('cs', 'Čeština'),
  ('da', 'Dansk'),
  ('fi', 'Suomi'),
  ('nb', 'Norsk'),
  ('ca', 'Català'),
  ('gl', 'Galego'),
  ('tr', 'Türkçe'),
  ('uk', 'Українська'),
  ('zh-Hans', '简体中文'),
  ('zh-Hant', '繁體中文'),
];

/// Full authenticated profile from `GET /api/v1/profile` (`UserMe`).
@immutable
class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.username,
    required this.email,
    required this.version,
    required this.hasLocalPassword,
    this.city,
    this.birthdate,
    this.preferredLanguage = 'en',
    this.gender = 'unspecified',
    this.units = 'metric',
    this.weightUnits,
    this.height,
    this.maxHeartRate,
    this.firstDayOfWeek = 'monday',
    this.currency = 'euro',
    this.timezone,
    this.accessType = 'regular',
    this.active = true,
    this.emailVerified = false,
    this.mfaEnabled = false,
    this.photoPath,
    this.pendingEmail,
    this.pendingEmailExpiresAt,
    this.privacySettingsVersion,
    this.integrationsVersion,
    this.isStravaLinked = false,
    this.isGarminLinked = false,
    this.externalAuthCount = 0,
  });

  final String id;
  final String name;
  final String username;
  final String email;
  final int version;
  final bool hasLocalPassword;
  final String? city;
  final String? birthdate;
  final String preferredLanguage;
  final String gender;
  final String units;
  final String? weightUnits;
  final int? height;
  final int? maxHeartRate;
  final String firstDayOfWeek;
  final String currency;
  final String? timezone;
  final String accessType;
  final bool active;
  final bool emailVerified;
  final bool mfaEnabled;
  final String? photoPath;
  final String? pendingEmail;
  final DateTime? pendingEmailExpiresAt;
  final int? privacySettingsVersion;
  final int? integrationsVersion;
  final bool isStravaLinked;
  final bool isGarminLinked;
  final int externalAuthCount;

  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return username.isNotEmpty ? username[0].toUpperCase() : '?';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  UserProfile copyWith({
    String? photoPath,
    bool clearPhotoPath = false,
    String? pendingEmail,
    bool clearPendingEmail = false,
    int? privacySettingsVersion,
  }) {
    return UserProfile(
      id: id,
      name: name,
      username: username,
      email: email,
      version: version,
      hasLocalPassword: hasLocalPassword,
      city: city,
      birthdate: birthdate,
      preferredLanguage: preferredLanguage,
      gender: gender,
      units: units,
      weightUnits: weightUnits,
      height: height,
      maxHeartRate: maxHeartRate,
      firstDayOfWeek: firstDayOfWeek,
      currency: currency,
      timezone: timezone,
      accessType: accessType,
      active: active,
      emailVerified: emailVerified,
      mfaEnabled: mfaEnabled,
      photoPath: clearPhotoPath ? null : (photoPath ?? this.photoPath),
      pendingEmail: clearPendingEmail
          ? null
          : (pendingEmail ?? this.pendingEmail),
      pendingEmailExpiresAt: clearPendingEmail ? null : pendingEmailExpiresAt,
      privacySettingsVersion:
          privacySettingsVersion ?? this.privacySettingsVersion,
      integrationsVersion: integrationsVersion,
      isStravaLinked: isStravaLinked,
      isGarminLinked: isGarminLinked,
      externalAuthCount: externalAuthCount,
    );
  }

  factory UserProfile.fromJson(
    Map<String, dynamic> json, {
    String? Function(String?)? resolvePhotoUrl,
  }) {
    final rawPhoto = jsonString(json['photo_path']);
    return UserProfile(
      id: jsonRequiredString(json['id'], 'id'),
      name: jsonString(json['name']) ?? '',
      username: jsonString(json['username']) ?? '',
      email: jsonString(json['email']) ?? '',
      version: jsonInt(json['version']) ?? 1,
      hasLocalPassword: jsonBool(json['has_local_password']) ?? true,
      city: jsonString(json['city']),
      birthdate: jsonString(json['birthdate']),
      preferredLanguage: jsonString(json['preferred_language']) ?? 'en',
      gender: jsonString(json['gender']) ?? 'unspecified',
      units: jsonString(json['units']) ?? 'metric',
      weightUnits: jsonString(json['weight_units']),
      height: jsonInt(json['height']),
      maxHeartRate: jsonInt(json['max_heart_rate']),
      firstDayOfWeek: jsonString(json['first_day_of_week']) ?? 'monday',
      currency: jsonString(json['currency']) ?? 'euro',
      timezone: jsonString(json['timezone']),
      accessType: jsonString(json['access_type']) ?? 'regular',
      active: jsonBool(json['active']) ?? true,
      emailVerified: jsonBool(json['email_verified']) ?? false,
      mfaEnabled: jsonBool(json['mfa_enabled']) ?? false,
      photoPath: resolvePhotoUrl != null ? resolvePhotoUrl(rawPhoto) : rawPhoto,
      pendingEmail: jsonString(json['pending_email']),
      pendingEmailExpiresAt: jsonDateTime(json['pending_email_expires_at']),
      privacySettingsVersion: jsonInt(json['privacy_settings_version']),
      integrationsVersion: jsonInt(json['integrations_version']),
      isStravaLinked: jsonBool(json['is_strava_linked']) ?? false,
      isGarminLinked: jsonBool(json['is_garminconnect_linked']) ?? false,
      externalAuthCount: jsonInt(json['external_auth_count']) ?? 0,
    );
  }
}

/// Allow-listed fields for `PATCH /api/v1/profile`.
@immutable
class ProfileUpdateDraft {
  const ProfileUpdateDraft({
    required this.name,
    this.city,
    this.birthdate,
    required this.preferredLanguage,
    required this.gender,
    required this.units,
    this.weightUnits,
    this.height,
    this.maxHeartRate,
    required this.firstDayOfWeek,
    required this.currency,
    this.timezone,
  });

  final String name;
  final String? city;
  final String? birthdate;
  final String preferredLanguage;
  final String gender;
  final String units;
  final String? weightUnits;
  final int? height;
  final int? maxHeartRate;
  final String firstDayOfWeek;
  final String currency;
  final String? timezone;

  Map<String, dynamic> toJson() {
    final trimmedCity = city?.trim();
    final trimmedBirthdate = birthdate?.trim();
    final trimmedTimezone = timezone?.trim();
    return <String, dynamic>{
      'name': name.trim(),
      'city': (trimmedCity == null || trimmedCity.isEmpty) ? null : trimmedCity,
      'birthdate': (trimmedBirthdate == null || trimmedBirthdate.isEmpty)
          ? null
          : trimmedBirthdate,
      'preferred_language': preferredLanguage,
      'gender': gender,
      'units': units,
      'weight_units': weightUnits,
      'height': height,
      'max_heart_rate': maxHeartRate,
      'first_day_of_week': firstDayOfWeek,
      'currency': currency,
      'timezone': (trimmedTimezone == null || trimmedTimezone.isEmpty)
          ? null
          : trimmedTimezone,
    };
  }
}

/// Default activity privacy settings from `GET/PATCH /api/v1/profile/privacy`.
@immutable
class UserPrivacySettings {
  const UserPrivacySettings({
    this.id = '',
    this.userId = '',
    this.version = 1,
    this.defaultActivityVisibility = 'private',
    this.hideActivityStartTime = false,
    this.hideActivityLocation = false,
    this.hideActivityMap = false,
    this.hideActivityHr = false,
    this.hideActivityPower = false,
    this.hideActivityCadence = false,
    this.hideActivityElevation = false,
    this.hideActivitySpeed = false,
    this.hideActivityPace = false,
    this.hideActivityLaps = false,
    this.hideActivityWorkoutSetsSteps = false,
    this.hideActivityGear = false,
    this.discoverable = true,
  });

  final String id;
  final String userId;
  final int version;
  final String defaultActivityVisibility;
  final bool hideActivityStartTime;
  final bool hideActivityLocation;
  final bool hideActivityMap;
  final bool hideActivityHr;
  final bool hideActivityPower;
  final bool hideActivityCadence;
  final bool hideActivityElevation;
  final bool hideActivitySpeed;
  final bool hideActivityPace;
  final bool hideActivityLaps;
  final bool hideActivityWorkoutSetsSteps;
  final bool hideActivityGear;
  final bool discoverable;

  UserPrivacySettings copyWith({
    int? version,
    String? defaultActivityVisibility,
    bool? hideActivityStartTime,
    bool? hideActivityLocation,
    bool? hideActivityMap,
    bool? hideActivityHr,
    bool? hideActivityPower,
    bool? hideActivityCadence,
    bool? hideActivityElevation,
    bool? hideActivitySpeed,
    bool? hideActivityPace,
    bool? hideActivityLaps,
    bool? hideActivityWorkoutSetsSteps,
    bool? hideActivityGear,
    bool? discoverable,
  }) {
    return UserPrivacySettings(
      id: id,
      userId: userId,
      version: version ?? this.version,
      defaultActivityVisibility:
          defaultActivityVisibility ?? this.defaultActivityVisibility,
      hideActivityStartTime:
          hideActivityStartTime ?? this.hideActivityStartTime,
      hideActivityLocation: hideActivityLocation ?? this.hideActivityLocation,
      hideActivityMap: hideActivityMap ?? this.hideActivityMap,
      hideActivityHr: hideActivityHr ?? this.hideActivityHr,
      hideActivityPower: hideActivityPower ?? this.hideActivityPower,
      hideActivityCadence: hideActivityCadence ?? this.hideActivityCadence,
      hideActivityElevation:
          hideActivityElevation ?? this.hideActivityElevation,
      hideActivitySpeed: hideActivitySpeed ?? this.hideActivitySpeed,
      hideActivityPace: hideActivityPace ?? this.hideActivityPace,
      hideActivityLaps: hideActivityLaps ?? this.hideActivityLaps,
      hideActivityWorkoutSetsSteps:
          hideActivityWorkoutSetsSteps ?? this.hideActivityWorkoutSetsSteps,
      hideActivityGear: hideActivityGear ?? this.hideActivityGear,
      discoverable: discoverable ?? this.discoverable,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'default_activity_visibility': defaultActivityVisibility,
      'hide_activity_start_time': hideActivityStartTime,
      'hide_activity_location': hideActivityLocation,
      'hide_activity_map': hideActivityMap,
      'hide_activity_hr': hideActivityHr,
      'hide_activity_power': hideActivityPower,
      'hide_activity_cadence': hideActivityCadence,
      'hide_activity_elevation': hideActivityElevation,
      'hide_activity_speed': hideActivitySpeed,
      'hide_activity_pace': hideActivityPace,
      'hide_activity_laps': hideActivityLaps,
      'hide_activity_workout_sets_steps': hideActivityWorkoutSetsSteps,
      'hide_activity_gear': hideActivityGear,
      'discoverable': discoverable,
    };
  }

  factory UserPrivacySettings.fromJson(Map<String, dynamic> json) {
    return UserPrivacySettings(
      id: jsonString(json['id']) ?? '',
      userId: jsonString(json['user_id']) ?? '',
      version: jsonInt(json['version']) ?? 1,
      defaultActivityVisibility:
          jsonString(json['default_activity_visibility']) ?? 'private',
      hideActivityStartTime: jsonBool(json['hide_activity_start_time']) ?? false,
      hideActivityLocation: jsonBool(json['hide_activity_location']) ?? false,
      hideActivityMap: jsonBool(json['hide_activity_map']) ?? false,
      hideActivityHr: jsonBool(json['hide_activity_hr']) ?? false,
      hideActivityPower: jsonBool(json['hide_activity_power']) ?? false,
      hideActivityCadence: jsonBool(json['hide_activity_cadence']) ?? false,
      hideActivityElevation: jsonBool(json['hide_activity_elevation']) ?? false,
      hideActivitySpeed: jsonBool(json['hide_activity_speed']) ?? false,
      hideActivityPace: jsonBool(json['hide_activity_pace']) ?? false,
      hideActivityLaps: jsonBool(json['hide_activity_laps']) ?? false,
      hideActivityWorkoutSetsSteps:
          jsonBool(json['hide_activity_workout_sets_steps']) ?? false,
      hideActivityGear: jsonBool(json['hide_activity_gear']) ?? false,
      discoverable: jsonBool(json['discoverable']) ?? true,
    );
  }
}

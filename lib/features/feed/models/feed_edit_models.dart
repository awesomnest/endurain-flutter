import 'package:endurain/features/feed/models/feed_json_helpers.dart';
import 'package:flutter/foundation.dart';

/// Resolves a potentially relative backend asset URL (e.g.
/// `/api/v1/activities/<id>/thumbnail?t=...`) into an absolute URL.
typedef FeedAssetUrlResolver = String? Function(String? rawUrl);

/// One uploaded photo attached to an activity (`ActivityMediaEmbedded` /
/// `ActivityMediaRead`).
@immutable
class ActivityMediaItem {
  const ActivityMediaItem({
    required this.id,
    required this.activityId,
    required this.mediaType,
    required this.url,
  });

  final String id;
  final String activityId;
  final String mediaType;
  final String url;

  factory ActivityMediaItem.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
  }) {
    final rawUrl = readFeedString(json['url']) ?? '';
    final resolved = resolveAssetUrl != null ? resolveAssetUrl(rawUrl) : rawUrl;
    return ActivityMediaItem(
      id: readFeedString(json['id']) ?? '',
      activityId: readFeedString(json['activity_id']) ?? '',
      mediaType: readFeedStringOrCode(json['media_type']) ?? 'photo',
      url: resolved ?? rawUrl,
    );
  }
}

/// Active gear item returned by `GET /api/v1/gears?active=true`.
@immutable
class FeedGearOption {
  const FeedGearOption({
    required this.id,
    required this.nickname,
    this.brand,
    this.model,
    required this.gearType,
    this.isActive = true,
  });

  final String id;
  final String nickname;
  final String? brand;
  final String? model;
  final String gearType;
  final bool isActive;

  /// Human-readable label shown in the gear dropdown.
  String get displayLabel {
    final details = <String>[
      if (brand != null && brand!.isNotEmpty) brand!,
      if (model != null && model!.isNotEmpty) model!,
    ].join(' ');
    if (details.isEmpty ||
        details.toLowerCase() == nickname.trim().toLowerCase()) {
      return nickname;
    }
    return '$nickname ($details)';
  }

  factory FeedGearOption.fromJson(Map<String, dynamic> json) {
    return FeedGearOption(
      id: readFeedString(json['id']) ?? '',
      nickname: readFeedString(json['nickname']) ?? 'Gear',
      brand: readFeedString(json['brand']),
      model: readFeedString(json['model']),
      gearType: readFeedStringOrCode(json['gear_type']) ?? 'bike',
      isActive: json['active'] is bool ? json['active'] as bool : true,
    );
  }
}

/// Partial update payload matching backend `ActivityEdit` (`PATCH
/// /api/v1/activities/{id}`).
///
/// Only modified fields are serialized. Clearable nullable fields
/// (`description`, `private_notes`, `gear_id`) emit explicit `null` when their
/// corresponding `clear*` flag is true.
@immutable
class ActivityEditPatch {
  const ActivityEditPatch({
    this.name,
    this.description,
    this.clearDescription = false,
    this.privateNotes,
    this.clearPrivateNotes = false,
    this.activityType,
    this.visibility,
    this.gearId,
    this.clearGearId = false,
    this.hideMap,
    this.hideHr,
    this.hidePower,
    this.hideSpeed,
    this.hidePace,
    this.hideElevation,
    this.hideCadence,
    this.hideLocation,
    this.hideStartTime,
    this.hideLaps,
    this.hideGear,
    this.hideWorkoutSetsSteps,
  });

  final String? name;
  final String? description;
  final bool clearDescription;
  final String? privateNotes;
  final bool clearPrivateNotes;
  final String? activityType;
  final String? visibility;
  final String? gearId;
  final bool clearGearId;
  final bool? hideMap;
  final bool? hideHr;
  final bool? hidePower;
  final bool? hideSpeed;
  final bool? hidePace;
  final bool? hideElevation;
  final bool? hideCadence;
  final bool? hideLocation;
  final bool? hideStartTime;
  final bool? hideLaps;
  final bool? hideGear;
  final bool? hideWorkoutSetsSteps;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (name != null) {
      map['name'] = name;
    }
    if (clearDescription) {
      map['description'] = null;
    } else if (description != null) {
      map['description'] = description;
    }
    if (clearPrivateNotes) {
      map['private_notes'] = null;
    } else if (privateNotes != null) {
      map['private_notes'] = privateNotes;
    }
    if (activityType != null) {
      map['activity_type'] = activityType;
    }
    if (visibility != null) {
      map['visibility'] = visibility;
    }
    if (clearGearId) {
      map['gear_id'] = null;
    } else if (gearId != null) {
      map['gear_id'] = gearId;
    }
    if (hideMap != null) map['hide_map'] = hideMap;
    if (hideHr != null) map['hide_hr'] = hideHr;
    if (hidePower != null) map['hide_power'] = hidePower;
    if (hideSpeed != null) map['hide_speed'] = hideSpeed;
    if (hidePace != null) map['hide_pace'] = hidePace;
    if (hideElevation != null) map['hide_elevation'] = hideElevation;
    if (hideCadence != null) map['hide_cadence'] = hideCadence;
    if (hideLocation != null) map['hide_location'] = hideLocation;
    if (hideStartTime != null) map['hide_start_time'] = hideStartTime;
    if (hideLaps != null) map['hide_laps'] = hideLaps;
    if (hideGear != null) map['hide_gear'] = hideGear;
    if (hideWorkoutSetsSteps != null) {
      map['hide_workout_sets_steps'] = hideWorkoutSetsSteps;
    }
    return map;
  }

  bool get isEmpty => toJson().isEmpty;
}

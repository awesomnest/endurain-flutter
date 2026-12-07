import 'package:endurain/features/feed/models/feed_json_helpers.dart';
import 'package:flutter/foundation.dart';

/// Resolves a potentially relative backend asset URL (e.g.
/// `/api/v1/activities/<id>/thumbnail?t=...`) into an absolute URL.
typedef FeedAssetUrlResolver = String? Function(String? rawUrl);

/// Feed scope accepted by `GET /api/v1/activities/feed?scope=...`.
enum FeedScope {
  mine('mine'),
  following('following');

  const FeedScope(this.apiValue);

  final String apiValue;
}

/// Public athlete profile embedded in feed slices (`users` map) and activity
/// detail responses (`owner`).
@immutable
class FeedUserProfile {
  const FeedUserProfile({
    required this.name,
    required this.username,
    this.avatarUrl,
  });

  final String name;
  final String username;
  final String? avatarUrl;

  /// Display initials for avatar fallback when no profile photo is available.
  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return username.isNotEmpty ? username[0].toUpperCase() : '?';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  factory FeedUserProfile.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
  }) {
    final rawPhoto =
        readFeedString(json['photo_path']) ??
        readFeedString(json['avatar_url']);
    final resolvedPhoto = resolveAssetUrl != null
        ? resolveAssetUrl(rawPhoto)
        : rawPhoto;
    final username = readFeedString(json['username']) ?? '';
    final name = readFeedString(json['name']) ?? username;
    return FeedUserProfile(
      name: name.isNotEmpty ? name : 'Athlete',
      username: username,
      avatarUrl: resolvedPhoto,
    );
  }
}

/// Server activity summary from `GET /api/v1/activities/feed` or full
/// `ActivityRead` from `GET /api/v1/activities/{id}/detail`.
@immutable
class ServerActivitySummary {
  const ServerActivitySummary({
    required this.id,
    required this.name,
    required this.activityType,
    required this.distance,
    this.description,
    this.privateNotes,
    this.startTime,
    this.city,
    this.town,
    this.country,
    this.visibility,
    this.isHidden = false,
    this.totalElapsedTime,
    this.totalTimerTime,
    this.elevationGain,
    this.elevationLoss,
    this.pace,
    this.averageSpeed,
    this.maxSpeed,
    this.averageHr,
    this.maxHr,
    this.averagePower,
    this.maxPower,
    this.normalizedPower,
    this.averageCad,
    this.maxCad,
    this.calories,
    this.workoutFeeling,
    this.workoutRpe,
    this.trackerManufacturer,
    this.trackerModel,
    this.mapThumbnailUrl,
    this.hideMap = false,
    this.hideHr = false,
    this.hidePower = false,
    this.hideCadence = false,
    this.hideElevation = false,
    this.hideSpeed = false,
    this.hidePace = false,
    this.hideLocation = false,
    this.hideStartTime = false,
    this.hideLaps = false,
    this.owner,
  });

  final String id;
  final String name;
  final String? description;
  final String? privateNotes;
  final String activityType;
  final DateTime? startTime;
  final String? city;
  final String? town;
  final String? country;
  final String? visibility;
  final bool isHidden;

  /// Total distance in meters.
  final int distance;

  /// Elapsed wall-clock time in seconds.
  final double? totalElapsedTime;

  /// Active moving/timer time in seconds.
  final double? totalTimerTime;

  final int? elevationGain;
  final int? elevationLoss;

  /// Average pace in seconds per meter.
  final double? pace;

  /// Average speed in meters per second.
  final double? averageSpeed;

  /// Maximum speed in meters per second.
  final double? maxSpeed;

  final int? averageHr;
  final int? maxHr;
  final int? averagePower;
  final int? maxPower;
  final int? normalizedPower;
  final int? averageCad;
  final int? maxCad;
  final int? calories;
  final int? workoutFeeling;
  final int? workoutRpe;
  final String? trackerManufacturer;
  final String? trackerModel;
  final String? mapThumbnailUrl;
  final bool hideMap;
  final bool hideHr;
  final bool hidePower;
  final bool hideCadence;
  final bool hideElevation;
  final bool hideSpeed;
  final bool hidePace;
  final bool hideLocation;
  final bool hideStartTime;
  final bool hideLaps;
  final FeedUserProfile? owner;

  /// Active duration in seconds, preferring timer time over elapsed time.
  double? get activeDurationSeconds => totalTimerTime ?? totalElapsedTime;

  /// Formatted location string (`City, Country`), or `null` when hidden/empty.
  String? get locationLabel {
    if (hideLocation) {
      return null;
    }
    final place = nonEmptyTrimmed(city) ?? nonEmptyTrimmed(town);
    final nation = nonEmptyTrimmed(country);
    if (place != null && nation != null) {
      return '$place, $nation';
    }
    return place ?? nation;
  }

  /// Formatted recording device string, or `null` when unavailable.
  String? get deviceLabel {
    final maker = nonEmptyTrimmed(trackerManufacturer);
    final model = nonEmptyTrimmed(trackerModel);
    if (maker != null && model != null) {
      if (model.toLowerCase().startsWith(maker.toLowerCase())) {
        return model;
      }
      return '$maker $model';
    }
    return model ?? maker;
  }

  factory ServerActivitySummary.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
    FeedUserProfile? owner,
  }) {
    final rawThumb = readFeedString(json['map_thumbnail_url']);
    final resolvedThumb = resolveAssetUrl != null
        ? resolveAssetUrl(rawThumb)
        : rawThumb;

    return ServerActivitySummary(
      id: readFeedString(json['id']) ?? '',
      name: readFeedString(json['name']) ?? 'Workout',
      description: readFeedString(json['description']),
      privateNotes: readFeedString(json['private_notes']),
      activityType: readFeedStringOrCode(json['activity_type']) ?? 'workout',
      startTime: readFeedDateTime(json['start_time']),
      city: readFeedString(json['city']),
      town: readFeedString(json['town']),
      country: readFeedString(json['country']),
      visibility: readFeedVisibility(json['visibility']),
      isHidden: readFeedBool(json['is_hidden']),
      distance: readFeedInt(json['distance']) ?? 0,
      totalElapsedTime: readFeedDouble(json['total_elapsed_time']),
      totalTimerTime: readFeedDouble(json['total_timer_time']),
      elevationGain: readFeedInt(json['elevation_gain']),
      elevationLoss: readFeedInt(json['elevation_loss']),
      pace: readFeedDouble(json['pace']),
      averageSpeed: readFeedDouble(json['average_speed']),
      maxSpeed: readFeedDouble(json['max_speed']),
      averageHr: readFeedInt(json['average_hr']),
      maxHr: readFeedInt(json['max_hr']),
      averagePower: readFeedInt(json['average_power']),
      maxPower: readFeedInt(json['max_power']),
      normalizedPower: readFeedInt(json['normalized_power']),
      averageCad: readFeedInt(json['average_cad']),
      maxCad: readFeedInt(json['max_cad']),
      calories: readFeedInt(json['calories']),
      workoutFeeling: readFeedInt(json['workout_feeling']),
      workoutRpe: readFeedInt(json['workout_rpe']),
      trackerManufacturer: readFeedString(json['tracker_manufacturer']),
      trackerModel: readFeedString(json['tracker_model']),
      mapThumbnailUrl: resolvedThumb,
      hideMap: readFeedBool(json['hide_map']),
      hideHr: readFeedBool(json['hide_hr']),
      hidePower: readFeedBool(json['hide_power']),
      hideCadence: readFeedBool(json['hide_cadence']),
      hideElevation: readFeedBool(json['hide_elevation']),
      hideSpeed: readFeedBool(json['hide_speed']),
      hidePace: readFeedBool(json['hide_pace']),
      hideLocation: readFeedBool(json['hide_location']),
      hideStartTime: readFeedBool(json['hide_start_time']),
      hideLaps: readFeedBool(json['hide_laps']),
      owner: owner,
    );
  }
}

/// One keyset-paginated slice returned by `GET /api/v1/activities/feed`.
@immutable
class ActivityFeedSlice {
  const ActivityFeedSlice({required this.items, this.nextCursor});

  final List<ServerActivitySummary> items;
  final String? nextCursor;

  @visibleForTesting
  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  factory ActivityFeedSlice.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
  }) {
    final rawUsers = json['users'];
    final users = <String, FeedUserProfile>{};
    if (rawUsers is Map) {
      for (final entry in rawUsers.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        if (value is Map) {
          final map = value.map((k, v) => MapEntry(k.toString(), v));
          users[key] = FeedUserProfile.fromJson(
            map,
            resolveAssetUrl: resolveAssetUrl,
          );
        }
      }
    }

    final rawItems = json['items'];
    final items = <ServerActivitySummary>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map) {
          final map = entry.map((k, v) => MapEntry(k.toString(), v));
          final userId = readFeedString(map['user_id']);
          items.add(
            ServerActivitySummary.fromJson(
              map,
              resolveAssetUrl: resolveAssetUrl,
              owner: userId != null ? users[userId] : null,
            ),
          );
        }
      }
    }

    return ActivityFeedSlice(
      items: List<ServerActivitySummary>.unmodifiable(items),
      nextCursor: readFeedString(json['next_cursor']),
    );
  }
}

import 'package:endurain/features/feed/models/feed_edit_models.dart';
import 'package:endurain/features/feed/models/feed_json_helpers.dart';
import 'package:flutter/foundation.dart';

/// User's Immich integration settings returned by `GET /api/v1/immich/config`.
@immutable
class ImmichConfig {
  const ImmichConfig({
    this.configured = false,
    this.enabled = false,
    this.serverUrl,
    this.timeBufferMinutes = 60,
    this.hasApiKey = false,
  });

  static const ImmichConfig unconfigured = ImmichConfig();

  final bool configured;
  final bool enabled;
  final String? serverUrl;
  final int timeBufferMinutes;
  final bool hasApiKey;

  factory ImmichConfig.fromJson(Map<String, dynamic> json) {
    return ImmichConfig(
      configured: readFeedBool(json['configured']),
      enabled: readFeedBool(json['enabled']),
      serverUrl: readFeedString(json['server_url']),
      timeBufferMinutes: readFeedInt(json['time_buffer_minutes']) ?? 60,
      hasApiKey: readFeedBool(json['has_api_key']),
    );
  }
}

/// Connection test outcome from `POST /api/v1/immich/test`.
@immutable
class ImmichTestResult {
  const ImmichTestResult({
    required this.ok,
    this.immichUserName,
    this.immichEmail,
    this.message,
  });

  final bool ok;
  final String? immichUserName;
  final String? immichEmail;
  final String? message;

  factory ImmichTestResult.fromJson(Map<String, dynamic> json) {
    return ImmichTestResult(
      ok: readFeedBool(json['ok']),
      immichUserName: readFeedString(json['immich_user_name']),
      immichEmail: readFeedString(json['immich_email']),
      message: readFeedString(json['message']),
    );
  }
}

/// One live-matched Immich photo returned by
/// `GET /api/v1/immich/activities/{id}/photos`.
@immutable
class ImmichActivityPhoto {
  const ImmichActivityPhoto({
    required this.assetId,
    this.originalFilename,
    this.takenAt,
    this.latitude,
    this.longitude,
    required this.thumbnailUrl,
    required this.originalUrl,
  });

  final String assetId;
  final String? originalFilename;
  final DateTime? takenAt;
  final double? latitude;
  final double? longitude;
  final String thumbnailUrl;
  final String originalUrl;

  factory ImmichActivityPhoto.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
  }) {
    final rawThumb = readFeedString(json['thumbnail_url']) ?? '';
    final rawOrig = readFeedString(json['original_url']) ?? rawThumb;
    final resolvedThumb = resolveAssetUrl != null
        ? resolveAssetUrl(rawThumb)
        : rawThumb;
    final resolvedOrig = resolveAssetUrl != null
        ? resolveAssetUrl(rawOrig)
        : rawOrig;

    return ImmichActivityPhoto(
      assetId: readFeedString(json['asset_id']) ?? '',
      originalFilename: readFeedString(json['original_filename']),
      takenAt: readFeedDateTime(json['taken_at']),
      latitude: readFeedDouble(json['latitude']),
      longitude: readFeedDouble(json['longitude']),
      thumbnailUrl: resolvedThumb ?? rawThumb,
      originalUrl: resolvedOrig ?? rawOrig,
    );
  }
}

/// Response envelope from `GET /api/v1/immich/activities/{id}/photos`.
@immutable
class ImmichActivityPhotosResponse {
  const ImmichActivityPhotosResponse({
    this.configured = false,
    this.enabled = false,
    this.items = const <ImmichActivityPhoto>[],
    this.error,
  });

  static const ImmichActivityPhotosResponse empty =
      ImmichActivityPhotosResponse();

  final bool configured;
  final bool enabled;
  final List<ImmichActivityPhoto> items;
  final String? error;

  factory ImmichActivityPhotosResponse.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
  }) {
    final rawItems = json['items'];
    final items = <ImmichActivityPhoto>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map) {
          final map = entry.map((k, v) => MapEntry(k.toString(), v));
          items.add(
            ImmichActivityPhoto.fromJson(map, resolveAssetUrl: resolveAssetUrl),
          );
        }
      }
    }
    return ImmichActivityPhotosResponse(
      configured: readFeedBool(json['configured']),
      enabled: readFeedBool(json['enabled']),
      items: List<ImmichActivityPhoto>.unmodifiable(items),
      error: readFeedString(json['error']),
    );
  }
}

/// Per-activity Immich photo count and preview thumbnails returned by
/// `POST /api/v1/immich/activities/photo-summaries`.
@immutable
class ImmichActivityPhotoSummary {
  const ImmichActivityPhotoSummary({
    required this.count,
    this.thumbnails = const <String>[],
  });

  final int count;
  final List<String> thumbnails;

  factory ImmichActivityPhotoSummary.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
  }) {
    final rawThumbs = json['thumbnails'];
    final thumbnails = <String>[];
    if (rawThumbs is List) {
      for (final entry in rawThumbs) {
        final raw = readFeedString(entry);
        if (raw == null || raw.isEmpty) {
          continue;
        }
        final resolved = resolveAssetUrl != null ? resolveAssetUrl(raw) : raw;
        if (resolved != null && resolved.isNotEmpty) {
          thumbnails.add(resolved);
        }
      }
    }
    final parsedCount = readFeedInt(json['count']) ?? thumbnails.length;
    return ImmichActivityPhotoSummary(
      count: parsedCount < 0 ? 0 : parsedCount,
      thumbnails: List<String>.unmodifiable(thumbnails),
    );
  }
}

/// Batch response envelope from
/// `POST /api/v1/immich/activities/photo-summaries`.
@immutable
class ImmichPhotoSummariesResponse {
  const ImmichPhotoSummariesResponse({
    this.configured = false,
    this.enabled = false,
    this.summaries = const <String, ImmichActivityPhotoSummary>{},
    this.error,
  });

  static const ImmichPhotoSummariesResponse empty =
      ImmichPhotoSummariesResponse();

  final bool configured;
  final bool enabled;
  final Map<String, ImmichActivityPhotoSummary> summaries;
  final String? error;

  factory ImmichPhotoSummariesResponse.fromJson(
    Map<String, dynamic> json, {
    FeedAssetUrlResolver? resolveAssetUrl,
  }) {
    final rawSummaries = json['summaries'];
    final summaries = <String, ImmichActivityPhotoSummary>{};
    if (rawSummaries is Map) {
      for (final entry in rawSummaries.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value;
        if (key.isEmpty || value is! Map) {
          continue;
        }
        final map = value.map((k, v) => MapEntry(k.toString(), v));
        final summary = ImmichActivityPhotoSummary.fromJson(
          map,
          resolveAssetUrl: resolveAssetUrl,
        );
        if (summary.count > 0 || summary.thumbnails.isNotEmpty) {
          summaries[key] = summary;
        }
      }
    }
    return ImmichPhotoSummariesResponse(
      configured: readFeedBool(json['configured']),
      enabled: readFeedBool(json['enabled']),
      summaries: Map<String, ImmichActivityPhotoSummary>.unmodifiable(
        summaries,
      ),
      error: readFeedString(json['error']),
    );
  }
}

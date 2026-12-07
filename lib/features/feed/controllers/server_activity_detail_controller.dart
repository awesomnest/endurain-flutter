import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:endurain/features/feed/services/immich_service.dart';
import 'package:endurain/features/feed/services/media_picker_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:latlong2/latlong.dart';

/// State controller for `ServerActivityDetailScreen`.
///
/// Accepts an optional `initialSummary` so the screen renders immediately while
/// fetching combined detail, telemetry streams, Elevate analytics, and live
/// Immich photos in parallel.
class ServerActivityDetailController extends SafeNotifier {
  ServerActivityDetailController({
    required ActivityFeedService service,
    required this.activityId,
    ServerActivitySummary? initialSummary,
    ImmichService? immichService,
    MediaPickerAdapter? mediaPicker,
  }) : _service = service,
       _initialSummary = initialSummary,
       _immichService = immichService,
       _mediaPicker = mediaPicker;

  final ActivityFeedService _service;
  final String activityId;
  final ServerActivitySummary? _initialSummary;
  final ImmichService? _immichService;
  final MediaPickerAdapter? _mediaPicker;

  static const int maxSelectedMetrics = 3;

  ServerActivityDetail? _detail;
  ServerActivitySummary? _editedSummary;
  ServerActivityStreams _streams = ServerActivityStreams.empty;
  ServerActivityAnalytics? _analytics;
  ImmichActivityPhotosResponse _immichPhotos =
      ImmichActivityPhotosResponse.empty;
  List<LatLng> _routePoints = const <LatLng>[];
  List<ActivityStreamMetric> _selectedMetrics = const <ActivityStreamMetric>[];
  StreamXAxisMode _xAxisMode = StreamXAxisMode.time;
  String? _currentUserId;
  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _isUploadingPhotos = false;
  bool _isImportingImmichPhoto = false;
  bool _hasChanges = false;
  Object? _error;
  String? _photoActionError;
  int _generation = 0;

  ServerActivitySummary? get summary =>
      _editedSummary ?? _detail?.activity ?? _initialSummary;
  FeedUserProfile? get owner => _detail?.owner ?? _initialSummary?.owner;
  List<ServerActivityLap> get laps =>
      _detail?.laps ?? const <ServerActivityLap>[];
  ServerActivityStreams get streams => _streams;
  ServerActivityAnalytics? get analytics => _analytics;
  ImmichActivityPhotosResponse get immichPhotos => _immichPhotos;
  List<LatLng> get routePoints => _routePoints;
  List<ActivityStreamMetric> get selectedMetrics =>
      List<ActivityStreamMetric>.unmodifiable(_selectedMetrics);
  StreamXAxisMode get xAxisMode => _xAxisMode;
  bool get isOwner {
    final uid = summary?.userId;
    return uid != null && _currentUserId != null && uid == _currentUserId;
  }

  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isUploadingPhotos => _isUploadingPhotos;
  bool get hasChanges => _hasChanges;
  Object? get error => _error;
  String? get photoActionError => _photoActionError;

  /// Loads detail, streams, analytics, Immich photos, and current user ID in
  /// parallel. Missing analytics or Immich support degrade gracefully.
  Future<void> load({bool isRefresh = false}) async {
    final generation = ++_generation;
    if (isRefresh) {
      _isRefreshing = true;
    } else {
      _isLoading = true;
    }
    _error = null;
    notify();

    Object? detailError;
    ServerActivityDetail? loadedDetail;
    ServerActivityStreams? loadedStreams;
    ServerActivityAnalytics? loadedAnalytics;
    ImmichActivityPhotosResponse? loadedImmich;
    String? loadedUserId;

    await Future.wait<void>(<Future<void>>[
      _service
          .getActivityDetail(activityId)
          .then((value) {
            loadedDetail = value;
          })
          .catchError((Object err) {
            detailError = err;
          }),
      _service
          .getActivityStreams(activityId)
          .then((value) {
            loadedStreams = value;
          })
          .catchError((Object _) {}),
      _service
          .getActivityAnalytics(activityId)
          .then((value) {
            loadedAnalytics = value;
          })
          .catchError((Object _) {}),
      if (_immichService != null)
        _immichService
            .getActivityImmichPhotos(activityId)
            .then((value) {
              loadedImmich = value;
            })
            .catchError((Object _) {}),
      _service
          .readCurrentUserId()
          .then((value) {
            loadedUserId = value;
          })
          .catchError((Object _) {}),
    ]);

    if (isDisposed || _generation != generation) {
      return;
    }

    if (loadedUserId != null) {
      _currentUserId = loadedUserId;
    }
    if (loadedDetail != null) {
      _detail = loadedDetail;
      _editedSummary = null;
      _error = null;
    } else if (detailError != null) {
      _error = detailError;
    }

    if (loadedStreams != null) {
      _streams = loadedStreams!;
    }
    _analytics = loadedAnalytics ?? (isRefresh ? _analytics : null);
    if (loadedImmich != null) {
      _immichPhotos = loadedImmich!;
    }
    _routePoints = _resolveRoutePoints(_streams, _analytics);
    _selectedMetrics = _resolveSelectedMetrics(_streams, _selectedMetrics);

    _isLoading = false;
    _isRefreshing = false;
    notify();
  }

  /// Pull-to-refresh entry point.
  Future<void> refresh() => load(isRefresh: true);

  /// Toggles a telemetry stream metric in the multi-overlay selection (1..3).
  void toggleMetric(ActivityStreamMetric metric) {
    if (!_streams.availableMetrics.contains(metric)) {
      return;
    }
    final next = List<ActivityStreamMetric>.of(_selectedMetrics);
    if (next.contains(metric)) {
      if (next.length <= 1) {
        return;
      }
      next.remove(metric);
    } else {
      if (next.length >= maxSelectedMetrics) {
        final removeIndex = next.indexWhere(
          (m) => m != ActivityStreamMetric.elevation,
        );
        next.removeAt(removeIndex >= 0 ? removeIndex : 0);
      }
      next.add(metric);
    }
    _selectedMetrics = List<ActivityStreamMetric>.unmodifiable(next);
    notify();
  }

  /// Switches the horizontal telemetry chart axis between Time and Distance.
  void setXAxisMode(StreamXAxisMode mode) {
    if (_xAxisMode == mode) {
      return;
    }
    _xAxisMode = mode;
    notify();
  }

  /// Applies an updated activity returned by `EditActivityScreen`.
  void applyEditedSummary(ServerActivitySummary updated) {
    final current = summary;
    final merged = updated.media.isEmpty && current != null
        ? updated.copyWithMedia(current.media)
        : updated;
    _editedSummary = merged;
    _hasChanges = true;
    notify();
  }

  /// Opens the native Android Photo Picker and uploads each selected photo.
  Future<void> pickAndUploadPhotos() async {
    final picker = _mediaPicker;
    if (picker == null || _isUploadingPhotos) {
      return;
    }
    _photoActionError = null;
    final paths = await picker.pickImages();
    if (isDisposed || paths.isEmpty) {
      return;
    }
    _isUploadingPhotos = true;
    notify();

    try {
      for (final path in paths) {
        final uploaded = await _service.uploadActivityMedia(activityId, path);
        if (isDisposed) {
          return;
        }
        _appendMedia(uploaded);
        _hasChanges = true;
        notify();
      }
    } catch (err) {
      if (!isDisposed) {
        _photoActionError = 'Could not upload photo: $err';
      }
    } finally {
      if (!isDisposed) {
        _isUploadingPhotos = false;
        notify();
      }
    }
  }

  /// Deletes an uploaded Endurain activity photo.
  Future<bool> deleteMedia(String mediaId) async {
    _photoActionError = null;
    try {
      await _service.deleteActivityMedia(activityId, mediaId);
      if (isDisposed) {
        return false;
      }
      final current = summary;
      if (current != null) {
        final remaining = current.media
            .where((item) => item.id != mediaId)
            .toList(growable: false);
        _editedSummary = current.copyWithMedia(remaining);
      }
      _hasChanges = true;
      notify();
      return true;
    } catch (err) {
      if (!isDisposed) {
        _photoActionError = 'Could not delete photo: $err';
        notify();
      }
      return false;
    }
  }

  /// Imports an Immich photo into Endurain's activity media storage.
  Future<ActivityMediaItem?> importImmichPhoto(String assetId) async {
    final immich = _immichService;
    if (immich == null || _isImportingImmichPhoto) {
      return null;
    }
    _photoActionError = null;
    _isImportingImmichPhoto = true;
    notify();
    try {
      final imported = await immich.importImmichPhoto(activityId, assetId);
      if (isDisposed) {
        return null;
      }
      _appendMedia(imported);
      _hasChanges = true;
      return imported;
    } catch (err) {
      if (!isDisposed) {
        _photoActionError = 'Could not save photo to activity: $err';
      }
      return null;
    } finally {
      if (!isDisposed) {
        _isImportingImmichPhoto = false;
        notify();
      }
    }
  }

  void _appendMedia(ActivityMediaItem item) {
    final current = summary;
    if (current == null) {
      return;
    }
    if (item.activityId.isNotEmpty && item.activityId != activityId) {
      return;
    }
    final exists = current.media.any((existing) => existing.id == item.id);
    if (exists) {
      return;
    }
    _editedSummary = current.copyWithMedia(<ActivityMediaItem>[
      ...current.media,
      item,
    ]);
  }

  static List<LatLng> _resolveRoutePoints(
    ServerActivityStreams streams,
    ServerActivityAnalytics? analytics,
  ) {
    if (streams.mapPoints.isNotEmpty) {
      return streams.mapPoints;
    }
    final polyline = analytics?.simplifiedPolyline;
    if (polyline != null && polyline.isNotEmpty) {
      return decodeGooglePolyline(polyline);
    }
    return const <LatLng>[];
  }

  static List<ActivityStreamMetric> _resolveSelectedMetrics(
    ServerActivityStreams streams,
    List<ActivityStreamMetric> current,
  ) {
    final available = streams.availableMetrics;
    if (available.isEmpty) {
      return const <ActivityStreamMetric>[];
    }
    final validExisting = <ActivityStreamMetric>[
      for (final m in current)
        if (available.contains(m)) m,
    ];
    if (validExisting.isNotEmpty) {
      return List<ActivityStreamMetric>.unmodifiable(
        validExisting.take(maxSelectedMetrics),
      );
    }
    if (available.contains(ActivityStreamMetric.elevation) &&
        available.contains(ActivityStreamMetric.speed)) {
      return const <ActivityStreamMetric>[
        ActivityStreamMetric.elevation,
        ActivityStreamMetric.speed,
      ];
    }
    if (available.contains(ActivityStreamMetric.elevation) &&
        available.contains(ActivityStreamMetric.heartRate)) {
      return const <ActivityStreamMetric>[
        ActivityStreamMetric.elevation,
        ActivityStreamMetric.heartRate,
      ];
    }
    return List<ActivityStreamMetric>.unmodifiable(<ActivityStreamMetric>[
      available.first,
    ]);
  }
}

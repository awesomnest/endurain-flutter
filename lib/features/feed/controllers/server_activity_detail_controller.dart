import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:latlong2/latlong.dart';

/// State controller for `ServerActivityDetailScreen`.
///
/// Accepts an optional `initialSummary` so the screen renders immediately while
/// fetching combined detail, telemetry streams, and Elevate analytics in
/// parallel.
class ServerActivityDetailController extends SafeNotifier {
  ServerActivityDetailController({
    required ActivityFeedService service,
    required this.activityId,
    ServerActivitySummary? initialSummary,
  }) : _service = service,
       _initialSummary = initialSummary;

  final ActivityFeedService _service;
  final String activityId;
  final ServerActivitySummary? _initialSummary;

  ServerActivityDetail? _detail;
  ServerActivityStreams _streams = ServerActivityStreams.empty;
  ServerActivityAnalytics? _analytics;
  List<LatLng> _routePoints = const <LatLng>[];
  ActivityStreamMetric? _selectedMetric;
  bool _isLoading = false;
  bool _isRefreshing = false;
  Object? _error;
  int _generation = 0;

  ServerActivitySummary? get summary => _detail?.activity ?? _initialSummary;
  FeedUserProfile? get owner => _detail?.owner ?? _initialSummary?.owner;
  List<ServerActivityLap> get laps =>
      _detail?.laps ?? const <ServerActivityLap>[];
  ServerActivityStreams get streams => _streams;
  ServerActivityAnalytics? get analytics => _analytics;
  List<LatLng> get routePoints => _routePoints;
  ActivityStreamMetric? get selectedMetric => _selectedMetric;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  Object? get error => _error;

  /// Loads detail, streams, and analytics in parallel.
  ///
  /// Missing analytics (`404`/`403`) or unavailable streams degrade gracefully
  /// without failing the screen.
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
          .catchError((Object _) {
            // Non-fatal: the screen can still render summary, analytics, and laps.
          }),
      _service
          .getActivityAnalytics(activityId)
          .then((value) {
            loadedAnalytics = value;
          })
          .catchError((Object _) {
            // Non-fatal: analytics may not exist for older or follower activities.
          }),
    ]);

    if (isDisposed || _generation != generation) {
      return;
    }

    if (loadedDetail != null) {
      _detail = loadedDetail;
      _error = null;
    } else if (detailError != null) {
      _error = detailError;
    }

    if (loadedStreams != null) {
      _streams = loadedStreams!;
    }
    _analytics = loadedAnalytics ?? (isRefresh ? _analytics : null);
    _routePoints = _resolveRoutePoints(_streams, _analytics);
    _selectedMetric = _resolveSelectedMetric(_streams, _selectedMetric);

    _isLoading = false;
    _isRefreshing = false;
    notify();
  }

  /// Pull-to-refresh entry point.
  Future<void> refresh() => load(isRefresh: true);

  /// Updates the active chart metric when present in [streams].
  void selectMetric(ActivityStreamMetric metric) {
    if (_selectedMetric == metric) {
      return;
    }
    if (!_streams.availableMetrics.contains(metric)) {
      return;
    }
    _selectedMetric = metric;
    notify();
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

  static ActivityStreamMetric? _resolveSelectedMetric(
    ServerActivityStreams streams,
    ActivityStreamMetric? current,
  ) {
    final available = streams.availableMetrics;
    if (available.isEmpty) {
      return null;
    }
    if (current != null && available.contains(current)) {
      return current;
    }
    return available.first;
  }
}

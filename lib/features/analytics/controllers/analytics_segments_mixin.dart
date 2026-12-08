import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:flutter/foundation.dart';

/// Private-segment state and mutations mixed into `AnalyticsController`.
mixin AnalyticsSegmentsMixin on SafeNotifier {
  @protected
  AnalyticsService get analyticsService;

  @protected
  Future<bool> runControllerGuard({
    required VoidCallback onClear,
    required Future<void> Function() action,
  });

  @protected
  void setControllerError(Object? error);

  @protected
  void setControllerStatus(String? message);

  String? _rematchingSegmentId;
  String? _deletingSegmentId;
  String? _expandedSegmentId;
  String? _loadingEffortsSegmentId;
  List<PrivateSegmentItem> _segments = const <PrivateSegmentItem>[];
  final Map<String, List<SegmentEffortItem>> _segmentEfforts =
      <String, List<SegmentEffortItem>>{};

  String? get rematchingSegmentId => _rematchingSegmentId;
  String? get deletingSegmentId => _deletingSegmentId;
  String? get expandedSegmentId => _expandedSegmentId;
  String? get loadingEffortsSegmentId => _loadingEffortsSegmentId;
  List<PrivateSegmentItem> get segments => _segments;

  List<SegmentEffortItem>? effortsForSegment(String segmentId) =>
      _segmentEfforts[segmentId];

  @protected
  void replaceSegments(List<PrivateSegmentItem> segments) {
    _segments = segments;
  }

  @protected
  void clearSegmentEffortsCache() {
    _segmentEfforts.clear();
  }

  /// Expands or collapses a private segment and loads its efforts on first
  /// expansion.
  Future<void> toggleSegmentExpanded(String segmentId) async {
    if (_expandedSegmentId == segmentId) {
      _expandedSegmentId = null;
      notify();
      return;
    }
    _expandedSegmentId = segmentId;
    notify();
    if (!_segmentEfforts.containsKey(segmentId)) {
      await _loadSegmentEfforts(segmentId);
    }
  }

  /// Carves and persists a new private GPS segment and prepends it to state.
  @visibleForTesting
  Future<PrivateSegmentItem?> createSegment({
    required String activityId,
    required String name,
    String? description,
    required int startIndex,
    required int endIndex,
  }) async {
    setControllerError(null);
    setControllerStatus(null);
    notify();
    try {
      final created = await analyticsService.createSegment(
        activityId: activityId,
        name: name,
        description: description,
        startIndex: startIndex,
        endIndex: endIndex,
      );
      if (isDisposed) return created;
      _segments = <PrivateSegmentItem>[created, ..._segments];
      setControllerStatus('Segment "${created.name}" created.');
      notify();
      return created;
    } catch (error) {
      if (isDisposed) return null;
      setControllerError(error);
      notify();
      return null;
    }
  }

  /// Deletes a private GPS segment and removes it from local state.
  Future<bool> deleteSegment(String segmentId) async {
    if (_deletingSegmentId != null) return false;
    _deletingSegmentId = segmentId;
    return runControllerGuard(
      onClear: () => _deletingSegmentId = null,
      action: () async {
        await analyticsService.deleteSegment(segmentId);
        if (isDisposed) return;
        _segments = [
          for (final item in _segments)
            if (item.id != segmentId) item,
        ];
        _segmentEfforts.remove(segmentId);
        if (_expandedSegmentId == segmentId) _expandedSegmentId = null;
        setControllerStatus('Segment deleted.');
      },
    );
  }

  /// Triggers server-side rematching of a private segment and refreshes its
  /// efforts.
  Future<void> rematchSegment(String segmentId) async {
    if (_rematchingSegmentId != null) return;
    _rematchingSegmentId = segmentId;
    await runControllerGuard(
      onClear: () => _rematchingSegmentId = null,
      action: () async {
        final result = await analyticsService.rematchSegment(segmentId);
        if (isDisposed) return;
        setControllerStatus('Matched ${result.effortsMatched} efforts');
        _expandedSegmentId = segmentId;
        await _loadSegmentEfforts(segmentId);
      },
    );
  }

  Future<void> _loadSegmentEfforts(String segmentId) async {
    _loadingEffortsSegmentId = segmentId;
    notify();
    try {
      final efforts = await analyticsService.listSegmentEfforts(segmentId);
      if (isDisposed) return;
      _segmentEfforts[segmentId] = efforts;
    } catch (error) {
      if (isDisposed) return;
      setControllerError(error);
    } finally {
      if (!isDisposed) {
        if (_loadingEffortsSegmentId == segmentId) {
          _loadingEffortsSegmentId = null;
        }
        notify();
      }
    }
  }
}

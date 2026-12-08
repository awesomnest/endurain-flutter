import 'dart:async';

import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:endurain/features/feed/services/immich_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:flutter/foundation.dart';

/// State controller for the Activities & Followers Feed screen.
///
/// Maintains independent cached slices, cursors, loading flags, and errors for
/// [FeedScope.mine] and [FeedScope.following] so switching tabs shows cached
/// items immediately and fetches lazily on first visit.
class ActivityFeedController extends SafeNotifier {
  ActivityFeedController({
    required ActivityFeedService service,
    ImmichService? immichService,
    Listenable? connectionChanges,
    int pageSize = 20,
    FeedScope initialScope = FeedScope.mine,
  }) : _service = service,
       _immichService = immichService,
       _connectionChanges = connectionChanges,
       _pageSize = pageSize,
       _scope = initialScope {
    _connectionChanges?.addListener(_handleConnectionChanged);
  }

  final ActivityFeedService _service;
  final ImmichService? _immichService;
  final Listenable? _connectionChanges;
  final int _pageSize;

  FeedScope _scope;
  final Map<FeedScope, _ScopeFeedState> _states = <FeedScope, _ScopeFeedState>{
    FeedScope.mine: _ScopeFeedState(),
    FeedScope.following: _ScopeFeedState(),
  };
  final Map<String, ImmichActivityPhotoSummary> _immichPhotoSummaries =
      <String, ImmichActivityPhotoSummary>{};

  FeedScope get scope => _scope;

  _ScopeFeedState get _current => _states[_scope]!;

  List<ServerActivitySummary> get items =>
      List<ServerActivitySummary>.unmodifiable(_current.items);

  @visibleForTesting
  List<ServerActivitySummary> itemsFor(FeedScope target) =>
      List<ServerActivitySummary>.unmodifiable(_states[target]!.items);

  /// Cached Immich photo summary for an owned activity, if available.
  ImmichActivityPhotoSummary? immichSummaryFor(String activityId) =>
      _immichPhotoSummaries[activityId];

  bool get isLoading => _current.isLoading;
  bool get isRefreshing => _current.isRefreshing;
  bool get isLoadingMore => _current.isLoadingMore;
  bool get hasMore => _current.hasMore;
  Object? get error => _current.error;
  Object? get loadMoreError => _current.loadMoreError;

  /// Loads the active scope if it has not been fetched yet.
  Future<void> loadInitial() async {
    final state = _states[_scope]!;
    if (state.hasLoaded || state.isLoading) {
      return;
    }
    await _fetchFirstPage(_scope, isRefresh: false);
  }

  /// Switches the active feed tab. Cached items render immediately; an
  /// unvisited tab begins loading automatically.
  Future<void> setScope(FeedScope next) async {
    if (_scope == next) {
      return;
    }
    _scope = next;
    notify();

    final state = _states[next]!;
    if (!state.hasLoaded && !state.isLoading) {
      await _fetchFirstPage(next, isRefresh: false);
    }
  }

  /// Reloads the active scope from the first page while keeping current items
  /// visible during the request.
  Future<void> refresh() async {
    await _fetchFirstPage(_scope, isRefresh: true);
  }

  /// Fetches the next keyset page for the active scope when available.
  Future<void> loadMore() async {
    final target = _scope;
    final state = _states[target]!;
    final cursor = state.nextCursor;
    if (cursor == null ||
        cursor.isEmpty ||
        state.isLoading ||
        state.isRefreshing ||
        state.isLoadingMore) {
      return;
    }

    final generation = state.generation;
    state.isLoadingMore = true;
    state.loadMoreError = null;
    notify();

    var newlyAddedIds = const <String>[];
    try {
      final slice = await _service.getFeed(
        scope: target,
        numRecords: _pageSize,
        cursor: cursor,
      );
      if (isDisposed || state.generation != generation) {
        return;
      }
      final existingIds = state.items.map((item) => item.id).toSet();
      final added = <ServerActivitySummary>[
        for (final item in slice.items)
          if (existingIds.add(item.id)) item,
      ];
      newlyAddedIds = <String>[for (final item in added) item.id];
      state
        ..items = <ServerActivitySummary>[...state.items, ...added]
        ..nextCursor = slice.nextCursor
        ..isLoadingMore = false
        ..loadMoreError = null;
    } catch (error) {
      if (isDisposed || state.generation != generation) {
        return;
      }
      state
        ..isLoadingMore = false
        ..loadMoreError = error;
    }
    notify();

    if (target == FeedScope.mine && newlyAddedIds.isNotEmpty) {
      unawaited(
        _fetchImmichPhotoSummaries(
          newlyAddedIds,
          generation: generation,
          replaceExisting: false,
        ),
      );
    }
  }

  Future<void> _fetchFirstPage(
    FeedScope target, {
    required bool isRefresh,
  }) async {
    final state = _states[target]!;
    final generation = ++state.generation;
    if (isRefresh) {
      state.isRefreshing = true;
    } else {
      state.isLoading = true;
    }
    state
      ..isLoadingMore = false
      ..error = null
      ..loadMoreError = null;
    notify();

    var loadedIds = const <String>[];
    try {
      final slice = await _service.getFeed(
        scope: target,
        numRecords: _pageSize,
      );
      if (isDisposed || state.generation != generation) {
        return;
      }
      loadedIds = <String>[for (final item in slice.items) item.id];
      state
        ..items = List<ServerActivitySummary>.of(slice.items)
        ..nextCursor = slice.nextCursor
        ..hasLoaded = true
        ..isLoading = false
        ..isRefreshing = false
        ..error = null
        ..loadMoreError = null;
    } catch (error) {
      if (isDisposed || state.generation != generation) {
        return;
      }
      state
        ..isLoading = false
        ..isRefreshing = false
        ..error = error;
    }
    notify();

    if (target == FeedScope.mine && loadedIds.isNotEmpty) {
      unawaited(
        _fetchImmichPhotoSummaries(
          loadedIds,
          generation: generation,
          replaceExisting: true,
        ),
      );
    }
  }

  Future<void> _fetchImmichPhotoSummaries(
    List<String> activityIds, {
    required int generation,
    required bool replaceExisting,
  }) async {
    final immich = _immichService;
    if (immich == null || activityIds.isEmpty) {
      return;
    }
    try {
      final response = await immich.getActivityPhotoSummaries(activityIds);
      final mineState = _states[FeedScope.mine]!;
      if (isDisposed || mineState.generation != generation) {
        return;
      }
      if (replaceExisting) {
        _immichPhotoSummaries.clear();
      }
      if (!response.configured || !response.enabled || response.error != null) {
        notify();
        return;
      }
      if (response.summaries.isNotEmpty) {
        _immichPhotoSummaries.addAll(response.summaries);
      }
      notify();
    } catch (_) {
      // Immich summary enrichment is strictly best-effort and never blocks feed.
    }
  }

  void _handleConnectionChanged() {
    if (isDisposed) {
      return;
    }
    for (final state in _states.values) {
      state.reset();
    }
    _immichPhotoSummaries.clear();
    notify();
    unawaited(_fetchFirstPage(_scope, isRefresh: false));
  }

  @override
  void dispose() {
    _connectionChanges?.removeListener(_handleConnectionChanged);
    super.dispose();
  }
}

class _ScopeFeedState {
  List<ServerActivitySummary> items = <ServerActivitySummary>[];
  String? nextCursor;
  bool hasLoaded = false;
  bool isLoading = false;
  bool isRefreshing = false;
  bool isLoadingMore = false;
  Object? error;
  Object? loadMoreError;
  int generation = 0;

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  void reset() {
    generation++;
    items = <ServerActivitySummary>[];
    nextCursor = null;
    hasLoaded = false;
    isLoading = false;
    isRefreshing = false;
    isLoadingMore = false;
    error = null;
    loadMoreError = null;
  }
}

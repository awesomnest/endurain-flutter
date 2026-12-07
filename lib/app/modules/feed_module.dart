import 'package:endurain/app/app_infrastructure.dart';
import 'package:endurain/app/modules/auth_module.dart';
import 'package:endurain/features/feed/controllers/activity_feed_controller.dart';
import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:flutter/foundation.dart';

/// Wires the Activities & Followers Feed and Server Activity Detail feature.
///
/// Depends on [AppInfrastructure] (runtime API configuration), [AuthModule]
/// (authenticated API client + active server origin), and optional
/// `connectionChanges` so feed caches clear and reload when the session swaps.
class FeedModule {
  FeedModule({
    required AppInfrastructure infra,
    required AuthModule auth,
    Listenable? connectionChanges,
  }) : _infra = infra,
       _auth = auth,
       _connectionChanges = connectionChanges;

  final AppInfrastructure _infra;
  final AuthModule _auth;
  final Listenable? _connectionChanges;

  /// Authenticated client for `/api/v1/activities/feed`, `/detail`,
  /// `/streams`, and `/api/v1/analytics/activities/{id}`.
  late final ActivityFeedService service = ActivityFeedService(
    apiClient: _auth.apiClient,
    readServerOrigin: _auth.session.getAuthenticatedOrigin,
    config: _infra.config,
  );

  /// Creates a route-owned [ActivityFeedController] for `FeedScreen`.
  ActivityFeedController createFeedController({
    FeedScope initialScope = FeedScope.mine,
    int pageSize = 20,
  }) {
    return ActivityFeedController(
      service: service,
      connectionChanges: _connectionChanges,
      initialScope: initialScope,
      pageSize: pageSize,
    );
  }

  /// Creates a route-owned [ServerActivityDetailController] for
  /// `ServerActivityDetailScreen`.
  ServerActivityDetailController createDetailController(
    String activityId, {
    ServerActivitySummary? initialSummary,
  }) {
    return ServerActivityDetailController(
      service: service,
      activityId: activityId,
      initialSummary: initialSummary,
    );
  }
}

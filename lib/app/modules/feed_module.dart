import 'package:endurain/app/app_infrastructure.dart';
import 'package:endurain/app/modules/auth_module.dart';
import 'package:endurain/features/feed/controllers/activity_feed_controller.dart';
import 'package:endurain/features/feed/controllers/edit_activity_controller.dart';
import 'package:endurain/features/feed/controllers/immich_settings_controller.dart';
import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:endurain/features/feed/services/immich_service.dart';
import 'package:endurain/features/feed/services/media_picker_service.dart';
import 'package:flutter/foundation.dart';

/// Wires the Activities & Followers Feed, Server Activity Detail, In-App
/// Activity Editor, Activity Photos, and Immich Settings feature.
///
/// Depends on [AppInfrastructure] (runtime API configuration), [AuthModule]
/// (authenticated API client + active server origin & user ID), and optional
/// `connectionChanges` so feed caches clear and reload when the session swaps.
class FeedModule {
  FeedModule({
    required AppInfrastructure infra,
    required AuthModule auth,
    Listenable? connectionChanges,
    MediaPickerAdapter? mediaPicker,
  }) : _infra = infra,
       _auth = auth,
       _connectionChanges = connectionChanges,
       _mediaPicker = mediaPicker ?? const MethodChannelMediaPicker();

  final AppInfrastructure _infra;
  final AuthModule _auth;
  final Listenable? _connectionChanges;
  final MediaPickerAdapter _mediaPicker;

  /// Authenticated client for `/api/v1/activities/feed`, `/detail`,
  /// `/streams`, `/media`, `/gears`, and `/api/v1/analytics/activities/{id}`.
  late final ActivityFeedService service = ActivityFeedService(
    apiClient: _auth.apiClient,
    readServerOrigin: _auth.session.getAuthenticatedOrigin,
    readCurrentUserId: () async =>
        (await _auth.session.readSession())?.accountId,
    config: _infra.config,
  );

  /// Authenticated client for `/api/v1/immich/*` configuration and live
  /// activity photo gallery endpoints.
  late final ImmichService immichService = ImmichService(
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
      immichService: immichService,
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
      immichService: immichService,
      mediaPicker: _mediaPicker,
    );
  }

  /// Creates a route-owned [EditActivityController] for `EditActivityScreen`.
  EditActivityController createEditController(ServerActivitySummary activity) {
    return EditActivityController(service: service, initial: activity);
  }

  /// Creates a route-owned [ImmichSettingsController] for
  /// `ImmichSettingsScreen`.
  ImmichSettingsController createImmichSettingsController() {
    return ImmichSettingsController(service: immichService);
  }

  /// Picks a single photo via the zero-permission native picker (e.g. avatar).
  Future<String?> pickSingleImagePath() async {
    final paths = await _mediaPicker.pickImages();
    return paths.isEmpty ? null : paths.first;
  }
}

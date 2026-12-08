import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/services/map_settings_repository.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/error_localizations.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/screens/segment_creator_screen.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:endurain/features/feed/controllers/edit_activity_controller.dart';
import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/screens/edit_activity_screen.dart';
import 'package:endurain/features/feed/widgets/activity_detail_header_card.dart';
import 'package:endurain/features/feed/widgets/activity_detail_stats_section.dart';
import 'package:endurain/features/feed/widgets/activity_elevate_card.dart';
import 'package:endurain/features/feed/widgets/activity_laps_section.dart';
import 'package:endurain/features/feed/widgets/activity_photos_section.dart';
import 'package:endurain/features/feed/widgets/activity_stream_chart.dart';
import 'package:endurain/features/feed/widgets/feed_status_cards.dart';
import 'package:endurain/features/feed/widgets/interactive_activity_map.dart';
import 'package:endurain/l10n/app_localizations.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Factory creating an [EditActivityController] for editing an owned activity.
typedef FeedEditControllerFactory = EditActivityController Function(
  ServerActivitySummary activity,
);

/// Result returned to `FeedScreen` when an activity was updated or deleted
/// from [ServerActivityDetailScreen].
enum ActivityDetailOutcome { updated, deleted }

/// Rich server activity detail screen combining an interactive route map,
/// activity header, full unit-aware metrics, Elevate training load & zones,
/// multi-overlay telemetry stream charts, activity & Immich photos, laps table,
/// owner editing, segment creation, and notes/device metadata.
class ServerActivityDetailScreen extends StatefulWidget {
  const ServerActivityDetailScreen({
    super.key,
    this.controller,
    this.createController,
    this.createEditController,
    this.analyticsService,
    this.mapSettingsRepository,
    this.urlLauncher = const UrlLauncherService(),
    this.tileServerUrlOverride,
    this.measurementSystem,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final ServerActivityDetailController? controller;
  final ServerActivityDetailController Function()? createController;
  final FeedEditControllerFactory? createEditController;
  final AnalyticsService? analyticsService;
  final MapSettingsRepository? mapSettingsRepository;
  final UrlLauncherService urlLauncher;
  final String? tileServerUrlOverride;
  final MeasurementSystem? measurementSystem;

  @override
  State<ServerActivityDetailScreen> createState() =>
      _ServerActivityDetailScreenState();
}

class _ServerActivityDetailScreenState extends State<ServerActivityDetailScreen>
    with OwnedControllers {
  late final ServerActivityDetailController _controller;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.load());
  }

  Future<void> _openEditScreen(ServerActivitySummary summary) async {
    final factory = widget.createEditController;
    if (factory == null) {
      return;
    }
    final result = await Navigator.of(context).push<EditActivityResult>(
      MaterialPageRoute<EditActivityResult>(
        builder: (_) =>
            EditActivityScreen(createController: () => factory(summary)),
      ),
    );
    if (!mounted || result == null) {
      return;
    }
    if (result.deleted) {
      Navigator.of(context).pop(ActivityDetailOutcome.deleted);
      return;
    }
    if (result.updated != null) {
      _controller.applyEditedSummary(result.updated!);
    }
  }

  Future<void> _openSegmentCreator(ServerActivitySummary summary) async {
    final analyticsService = widget.analyticsService;
    final indexedPoints = _controller.streams.indexedMapPoints;
    if (analyticsService == null || indexedPoints.length < 2) {
      return;
    }
    await Navigator.of(context).push<PrivateSegmentItem>(
      MaterialPageRoute<PrivateSegmentItem>(
        builder: (_) => SegmentCreatorScreen(
          activityId: summary.id,
          activityName: summary.name,
          points: indexedPoints,
          analyticsService: analyticsService,
          mapSettingsRepository: widget.mapSettingsRepository,
          urlLauncher: widget.urlLauncher,
          tileServerUrlOverride: widget.tileServerUrlOverride,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final summary = _controller.summary;
        final canEdit =
            summary != null &&
            _controller.isOwner &&
            widget.createEditController != null;

        return PopScope<ActivityDetailOutcome>(
          canPop: !_controller.hasChanges,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && mounted) {
              Navigator.of(context).pop(ActivityDetailOutcome.updated);
            }
          },
          child: AdaptiveScaffold(
            title: summary?.name ?? 'Activity',
            actions: canEdit
                ? <Widget>[
                    IconButton(
                      key: const ValueKey<String>(
                        'activity-detail-edit-button',
                      ),
                      tooltip: 'Edit activity',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => unawaited(_openEditScreen(summary)),
                    ),
                  ]
                : null,
            body: _buildBody(context),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    final summary = _controller.summary;
    if (summary == null && _controller.isLoading) {
      return const Center(child: AdaptiveLoadingIndicator());
    }
    if (summary == null && _controller.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(UIConstants.paddingLarge),
          child: FeedStateCard(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load activity',
            message: _formatError(context, _controller.error!),
            actionLabel: 'Try Again',
            onAction: () => unawaited(_controller.load()),
          ),
        ),
      );
    }
    if (summary == null) {
      return const Center(child: Text('Activity unavailable.'));
    }

    final sections = _buildSections(context, summary);
    final padding = readableContentPadding(context);

    if (PlatformUtils.isApplePlatform) {
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: _controller.refresh),
          SliverPadding(
            padding: padding,
            sliver: SliverList.list(children: sections),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: sections,
      ),
    );
  }

  List<Widget> _buildSections(
    BuildContext context,
    ServerActivitySummary summary,
  ) {
    final brand = BrandColors.of(context);
    final routePoints = _controller.routePoints;
    final hasInteractiveMap = !summary.hideMap && routePoints.isNotEmpty;
    final hasThumbnailFallback =
        !summary.hideMap &&
        !hasInteractiveMap &&
        summary.mapThumbnailUrl != null &&
        summary.mapThumbnailUrl!.isNotEmpty;
    final canCreateSegment =
        _controller.isOwner &&
        widget.analyticsService != null &&
        _controller.streams.indexedMapPoints.length >= 2;
    final deviceLabel = summary.deviceLabel;
    final showPhotos =
        _controller.isOwner ||
        summary.media.isNotEmpty ||
        _controller.immichPhotos.items.isNotEmpty;

    return <Widget>[
      if (_controller.error != null) ...[
        FeedErrorBanner(
          message: _formatError(context, _controller.error!),
          onRetry: () => unawaited(_controller.refresh()),
        ),
        const SizedBox(height: UIConstants.paddingMedium),
      ],
      if (hasInteractiveMap) ...[
        InteractiveActivityMap(
          points: routePoints,
          title: summary.name,
          mapSettingsRepository: widget.mapSettingsRepository,
          urlLauncher: widget.urlLauncher,
          tileServerUrlOverride: widget.tileServerUrlOverride,
        ),
        if (canCreateSegment) ...[
          const SizedBox(height: UIConstants.paddingCompact),
          AdaptiveButton(
            key: const ValueKey<String>('activity-detail-create-segment-button'),
            label: 'Create Segment',
            variant: AdaptiveButtonVariant.secondary,
            icon: const AdaptiveIcon(
              materialIcon: Icons.flag_outlined,
              cupertinoIcon: CupertinoIcons.flag,
              size: 16,
            ),
            expand: true,
            onPressed: () => unawaited(_openSegmentCreator(summary)),
          ),
        ],
        const SizedBox(height: UIConstants.paddingMedium),
      ] else if (hasThumbnailFallback) ...[
        ActivityFallbackMapThumbnail(
          url: summary.mapThumbnailUrl!,
          hairline: brand.hairline,
        ),
        const SizedBox(height: UIConstants.paddingMedium),
      ],
      ActivityDetailHeaderCard(
        summary: summary,
        owner: _controller.owner,
        isSyncing: _controller.isLoading || _controller.isRefreshing,
      ),
      const SizedBox(height: UIConstants.paddingMedium),
      ActivityDetailStatsSection(
        activity: summary,
        measurementSystem: widget.measurementSystem,
      ),
      if (showPhotos) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityPhotosSection(
          media: summary.media,
          immichPhotos: _controller.immichPhotos,
          isOwner: _controller.isOwner,
          isUploading: _controller.isUploadingPhotos,
          errorMessage: _controller.photoActionError,
          onAddPhotos: _controller.isOwner
              ? () => unawaited(_controller.pickAndUploadPhotos())
              : null,
          onDeleteMedia: _controller.isOwner ? _controller.deleteMedia : null,
          onImportImmichPhoto: _controller.isOwner
              ? _controller.importImmichPhoto
              : null,
        ),
      ],
      if (_controller.analytics != null) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityElevateCard(analytics: _controller.analytics!),
      ],
      if (_controller.streams.availableMetrics.isNotEmpty) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityStreamChart(
          streams: _controller.streams,
          selectedMetrics: _controller.selectedMetrics,
          onToggleMetric: _controller.toggleMetric,
          xAxisMode: _controller.xAxisMode,
          onXAxisModeChanged: _controller.setXAxisMode,
          totalDistanceMeters: summary.distance > 0
              ? summary.distance.toDouble()
              : null,
          measurementSystem: widget.measurementSystem,
        ),
      ],
      if (_controller.laps.isNotEmpty && !summary.hideLaps) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityLapsSection(
          activity: summary,
          laps: _controller.laps,
          measurementSystem: widget.measurementSystem,
        ),
      ],
      if (summary.description != null && summary.description!.isNotEmpty) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityDetailNotesCard(
          title: 'Description',
          body: summary.description!,
        ),
      ],
      if (summary.privateNotes != null && summary.privateNotes!.isNotEmpty) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityDetailNotesCard(
          title: 'Private Notes',
          body: summary.privateNotes!,
          icon: Icons.lock_outline_rounded,
        ),
      ],
      if (deviceLabel != null) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityDetailDeviceCard(deviceLabel: deviceLabel),
      ],
      const SizedBox(height: UIConstants.paddingLarge),
    ];
  }

  String _formatError(BuildContext context, Object error) {
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      return localizedErrorMessage(error, l10n);
    }
    return error.toString();
  }
}

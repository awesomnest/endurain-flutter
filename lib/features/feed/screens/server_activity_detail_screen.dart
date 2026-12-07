import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/services/map_settings_repository.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/error_localizations.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/widgets/activity_detail_header_card.dart';
import 'package:endurain/features/feed/widgets/activity_detail_stats_section.dart';
import 'package:endurain/features/feed/widgets/activity_laps_section.dart';
import 'package:endurain/features/feed/widgets/activity_stream_chart.dart';
import 'package:endurain/features/feed/widgets/feed_status_cards.dart';
import 'package:endurain/features/feed/widgets/interactive_activity_map.dart';
import 'package:endurain/l10n/app_localizations.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Rich server activity detail screen combining an interactive route map,
/// activity header, full unit-aware metrics, Elevate training load & zones,
/// interactive telemetry stream charts, laps table, and notes/device metadata.
class ServerActivityDetailScreen extends StatefulWidget {
  const ServerActivityDetailScreen({
    super.key,
    this.controller,
    this.createController,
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final summary = _controller.summary;
        return AdaptiveScaffold(
          title: summary?.name ?? 'Activity',
          body: _buildBody(context),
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
    final deviceLabel = summary.deviceLabel;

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
      if (summary.description != null && summary.description!.isNotEmpty) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityDetailNotesCard(
          title: 'Description',
          body: summary.description!,
        ),
      ],
      const SizedBox(height: UIConstants.paddingMedium),
      ActivityDetailStatsSection(
        activity: summary,
        analytics: _controller.analytics,
        measurementSystem: widget.measurementSystem,
      ),
      if (_controller.streams.availableMetrics.isNotEmpty) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        ActivityStreamChart(
          streams: _controller.streams,
          selectedMetric: _controller.selectedMetric,
          onSelectMetric: _controller.selectMetric,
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

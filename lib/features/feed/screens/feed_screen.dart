import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/services/map_settings_repository.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/utils/error_localizations.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:endurain/features/feed/controllers/activity_feed_controller.dart';
import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/screens/server_activity_detail_screen.dart';
import 'package:endurain/features/feed/widgets/feed_activity_card.dart';
import 'package:endurain/features/feed/widgets/feed_status_cards.dart';
import 'package:endurain/l10n/app_localizations.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:endurain/shared/widgets/tadej_brand_logo.dart';
import 'package:material_ui/material_ui.dart';

/// Builder override for navigating to an activity detail route.
typedef FeedDetailScreenBuilder = Widget Function(
  BuildContext context,
  ServerActivitySummary activity,
);

/// Factory creating a detail controller for a tapped activity.
typedef FeedDetailControllerFactory = ServerActivityDetailController Function(
  String activityId, {
  ServerActivitySummary? initialSummary,
});

/// Activities & Followers Feed landing screen.
///
/// Hosts a branded `tadej` header, optional [topBanner] slot (e.g. update
/// notification banner), segmented **My Activities** / **Following** scope
/// switch, pull-to-refresh, cursor-paginated infinite scroll, guest mode state,
/// and tap-through into [ServerActivityDetailScreen].
class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    this.controller,
    this.createController,
    this.createDetailController,
    this.createEditController,
    this.detailBuilder,
    this.analyticsService,
    this.mapSettingsRepository,
    this.urlLauncher = const UrlLauncherService(),
    this.topBanner,
    this.isGuest = false,
    this.onSignIn,
    this.onOpenLocalHistory,
    this.onOpenNotifications,
    this.loadUnreadNotificationsCount,
    this.measurementSystem,
  }) : assert(
         isGuest || controller != null || createController != null,
         'Pass a controller or a factory for one when not in guest mode.',
       );

  final ActivityFeedController? controller;
  final ActivityFeedController Function()? createController;
  final FeedDetailControllerFactory? createDetailController;
  final FeedEditControllerFactory? createEditController;
  final FeedDetailScreenBuilder? detailBuilder;
  final AnalyticsService? analyticsService;
  final MapSettingsRepository? mapSettingsRepository;
  final UrlLauncherService urlLauncher;
  final Widget? topBanner;
  final bool isGuest;
  final VoidCallback? onSignIn;
  final VoidCallback? onOpenLocalHistory;
  final Future<void> Function()? onOpenNotifications;
  final Future<int> Function()? loadUnreadNotificationsCount;
  final MeasurementSystem? measurementSystem;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> with OwnedControllers {
  ActivityFeedController? _controller;
  final ScrollController _scrollController = ScrollController();
  int _unreadNotifications = 0;

  static const Map<FeedScope, String> _scopeLabels = <FeedScope, String>{
    FeedScope.mine: 'My Activities',
    FeedScope.following: 'Following',
  };

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    if (!widget.isGuest) {
      _initController();
      unawaited(_refreshUnreadNotifications());
    }
  }

  @override
  void didUpdateWidget(covariant FeedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isGuest && !widget.isGuest && _controller == null) {
      _initController();
      unawaited(_refreshUnreadNotifications());
    }
  }

  void _initController() {
    final controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    _controller = controller;
    unawaited(controller.loadInitial());
  }

  Future<void> _refreshUnreadNotifications() async {
    final loader = widget.loadUnreadNotificationsCount;
    if (loader == null || widget.isGuest) return;
    try {
      final count = await loader();
      if (mounted) {
        setState(() => _unreadNotifications = count < 0 ? 0 : count);
      }
    } catch (_) {
      // Best-effort badge refresh.
    }
  }

  Future<void> _handleOpenNotifications() async {
    final handler = widget.onOpenNotifications;
    if (handler == null) return;
    await handler();
    if (mounted) {
      unawaited(_refreshUnreadNotifications());
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleScroll() {
    final controller = _controller;
    if (controller == null || !_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 280) {
      unawaited(controller.loadMore());
    }
  }

  Future<void> _openActivityDetail(ServerActivitySummary activity) async {
    Widget? destination;
    if (widget.detailBuilder != null) {
      destination = widget.detailBuilder!(context, activity);
    } else if (widget.createDetailController != null) {
      destination = ServerActivityDetailScreen(
        createController: () => widget.createDetailController!(
          activity.id,
          initialSummary: activity,
        ),
        createEditController: widget.createEditController,
        analyticsService: widget.analyticsService,
        mapSettingsRepository: widget.mapSettingsRepository,
        urlLauncher: widget.urlLauncher,
        measurementSystem: widget.measurementSystem,
      );
    }
    if (destination == null) {
      return;
    }
    final outcome = await Navigator.of(context).push<ActivityDetailOutcome>(
      MaterialPageRoute<ActivityDetailOutcome>(builder: (_) => destination!),
    );
    if (!mounted) {
      return;
    }
    if (outcome == ActivityDetailOutcome.updated ||
        outcome == ActivityDetailOutcome.deleted) {
      unawaited(_controller?.refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isGuest) {
      return AdaptiveScaffold(body: _buildGuestBody(context));
    }

    final controller = _controller!;
    return AdaptiveScaffold(
      body: AnimatedBuilder(
        animation: controller,
        builder: (context, _) => _buildSignedInBody(context, controller),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    bool showRefresh = false,
    bool isRefreshing = false,
    VoidCallback? onRefresh,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        const TadejBrandLogo(iconSize: 28, showWordmark: true),
        const Spacer(),
        if (!widget.isGuest && widget.onOpenNotifications != null)
          IconButton(
            key: const ValueKey<String>('feed-notifications-button'),
            tooltip: 'Notifications',
            onPressed: () => unawaited(_handleOpenNotifications()),
            icon: Badge(
              isLabelVisible: _unreadNotifications > 0,
              label: Text(
                _unreadNotifications > 99 ? '99+' : '$_unreadNotifications',
              ),
              child: Icon(
                _unreadNotifications > 0
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_outlined,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (widget.onOpenLocalHistory != null)
          IconButton(
            tooltip: 'Local recordings',
            icon: Icon(
              Icons.history_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: widget.onOpenLocalHistory,
          ),
        if (showRefresh)
          IconButton(
            tooltip: 'Refresh feed',
            onPressed: isRefreshing ? null : onRefresh,
            icon: isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: AdaptiveLoadingIndicator(),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
      ],
    );
  }

  Widget _buildGuestBody(BuildContext context) {
    final padding = readableContentPadding(context);
    return ListView(
      padding: padding,
      children: [
        _buildHeader(context),
        if (widget.topBanner != null) ...[
          const SizedBox(height: UIConstants.paddingMedium),
          widget.topBanner!,
        ],
        const SizedBox(height: UIConstants.paddingLarge),
        FeedGuestCard(
          onSignIn: widget.onSignIn,
          onOpenLocalHistory: widget.onOpenLocalHistory,
        ),
      ],
    );
  }

  Widget _buildSignedInBody(
    BuildContext context,
    ActivityFeedController controller,
  ) {
    final padding = readableContentPadding(context);
    final items = controller.items;
    final listChildren = <Widget>[
      _buildHeader(
        context,
        showRefresh: true,
        isRefreshing: controller.isRefreshing,
        onRefresh: () {
          unawaited(controller.refresh());
          unawaited(_refreshUnreadNotifications());
        },
      ),
      if (widget.topBanner != null) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        widget.topBanner!,
      ],
      const SizedBox(height: UIConstants.paddingMedium),
      AdaptiveSegmentedControl<FeedScope>(
        labels: _scopeLabels,
        selected: controller.scope,
        onChanged: (next) => unawaited(controller.setScope(next)),
      ),
      if (controller.error != null && items.isNotEmpty) ...[
        const SizedBox(height: UIConstants.paddingMedium),
        FeedErrorBanner(
          message: _formatError(context, controller.error!),
          onRetry: () => unawaited(controller.refresh()),
        ),
      ],
      const SizedBox(height: UIConstants.paddingMedium),
      ..._buildContentChildren(context, controller),
    ];

    if (PlatformUtils.isApplePlatform) {
      return CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: controller.refresh),
          SliverPadding(
            padding: padding,
            sliver: SliverList.list(children: listChildren),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: listChildren,
      ),
    );
  }

  List<Widget> _buildContentChildren(
    BuildContext context,
    ActivityFeedController controller,
  ) {
    final items = controller.items;
    if (controller.isLoading && items.isEmpty) {
      return const <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: AdaptiveLoadingIndicator()),
        ),
      ];
    }

    if (controller.error != null && items.isEmpty) {
      return <Widget>[
        FeedStateCard(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load feed',
          message: _formatError(context, controller.error!),
          actionLabel: 'Retry',
          onAction: () => unawaited(controller.refresh()),
        ),
      ];
    }

    if (items.isEmpty) {
      final isMine = controller.scope == FeedScope.mine;
      return <Widget>[
        FeedStateCard(
          icon: isMine ? Icons.directions_bike_rounded : Icons.group_outlined,
          title: isMine ? 'No activities yet' : 'No follower activities yet',
          message: isMine
              ? 'Record an activity or upload one from your device to see it here.'
              : 'Activities shared by athletes you follow will appear here.',
          actionLabel: 'Refresh',
          onAction: () => unawaited(controller.refresh()),
        ),
      ];
    }

    return <Widget>[
      for (var i = 0; i < items.length; i++) ...[
        FeedActivityCard(
          key: ValueKey<String>('feed-card-${items[i].id}'),
          activity: items[i],
          immichPhotoSummary: controller.scope == FeedScope.mine
              ? controller.immichSummaryFor(items[i].id)
              : null,
          measurementSystem: widget.measurementSystem,
          onTap: () => _openActivityDetail(items[i]),
        ),
        if (i < items.length - 1)
          const SizedBox(height: UIConstants.paddingMedium),
      ],
      if (controller.isLoadingMore)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: UIConstants.paddingStandard),
          child: Center(child: AdaptiveLoadingIndicator()),
        )
      else if (controller.loadMoreError != null)
        Padding(
          padding: const EdgeInsets.only(top: UIConstants.paddingMedium),
          child: FeedErrorBanner(
            message: _formatError(context, controller.loadMoreError!),
            onRetry: () => unawaited(controller.loadMore()),
          ),
        )
      else if (controller.hasMore)
        Padding(
          padding: const EdgeInsets.only(top: UIConstants.paddingMedium),
          child: Center(
            child: TextButton(
              onPressed: () => unawaited(controller.loadMore()),
              child: const Text('Load more'),
            ),
          ),
        ),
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

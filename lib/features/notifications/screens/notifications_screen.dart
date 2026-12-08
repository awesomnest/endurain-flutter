import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/notifications/controllers/notifications_controller.dart';
import 'package:endurain/features/notifications/models/notification_models.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Displays the user's notifications with All/Unread filtering, swipe-to-delete,
/// Mark All Read, cursor pagination, and deep-link navigation callbacks.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.controller,
    this.createController,
    this.onOpenActivity,
    this.onOpenIntegrations,
    this.onOpenSecurity,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final NotificationsController? controller;
  final NotificationsController Function()? createController;
  final ValueChanged<String>? onOpenActivity;
  final VoidCallback? onOpenIntegrations;
  final VoidCallback? onOpenSecurity;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with OwnedControllers {
  late final NotificationsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.refresh());
  }

  Future<void> _handleTap(AppNotification notification) async {
    unawaited(_controller.markRead(notification));
    switch (notification.navigationTarget) {
      case NotificationNavigationTarget.activity:
        final id = notification.activityId;
        if (id != null && id.isNotEmpty) {
          widget.onOpenActivity?.call(id);
        }
      case NotificationNavigationTarget.integrations:
        widget.onOpenIntegrations?.call();
      case NotificationNavigationTarget.security:
        widget.onOpenSecurity?.call();
      case NotificationNavigationTarget.none:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Notifications',
      actions: [
        ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final hasUnread = _controller.unreadCount > 0;
            return TextButton(
              onPressed: hasUnread ? _controller.markAllRead : null,
              child: const Text('Mark all read'),
            );
          },
        ),
      ],
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          return Column(
            children: [
              Padding(
                padding: readableContentPadding(
                  context,
                ).copyWith(bottom: UIConstants.paddingCompact),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    segments: [
                      const ButtonSegment<bool>(
                        value: false,
                        label: Text('All'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text(
                          _controller.unreadCount > 0
                              ? 'Unread (${_controller.unreadCount})'
                              : 'Unread',
                        ),
                      ),
                    ],
                    selected: <bool>{_controller.unreadOnly},
                    onSelectionChanged: (selection) {
                      if (selection.isNotEmpty) {
                        unawaited(_controller.setUnreadOnly(selection.first));
                      }
                    },
                  ),
                ),
              ),
              Expanded(child: _buildBody(context)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_controller.isLoading && _controller.items.isEmpty) {
      return const Center(child: AdaptiveLoadingIndicator());
    }
    if (_controller.error != null && _controller.items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load notifications.'),
            const SizedBox(height: UIConstants.paddingCompact),
            FilledButton(
              onPressed: _controller.refresh,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (_controller.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _controller.refresh,
        child: ListView(
          padding: readableContentPadding(context),
          children: [
            const SizedBox(height: 64),
            Icon(
              Icons.notifications_none_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            Center(
              child: Text(
                _controller.unreadOnly
                    ? 'You are all caught up!'
                    : 'No notifications yet.',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ],
        ),
      );
    }

    final itemCount =
        _controller.items.length + (_controller.hasMore ? 1 : 0);

    return RefreshIndicator(
      onRefresh: _controller.refresh,
      child: ListView.separated(
        padding: readableContentPadding(context),
        itemCount: itemCount,
        separatorBuilder: (_, _) =>
            const SizedBox(height: UIConstants.paddingCompact),
        itemBuilder: (context, index) {
          if (index >= _controller.items.length) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: UIConstants.paddingMedium,
                ),
                child: _controller.isLoadingMore
                    ? const AdaptiveLoadingIndicator()
                    : OutlinedButton(
                        onPressed: _controller.loadMore,
                        child: const Text('Load more'),
                      ),
              ),
            );
          }
          final item = _controller.items[index];
          return _NotificationTile(
            notification: item,
            onTap: () => unawaited(_handleTap(item)),
            onDismissed: () => unawaited(_controller.deleteNotification(item)),
          );
        },
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.onTap,
    required this.onDismissed,
  });

  final AppNotification notification;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final timestamp = DateFormat('MMM d, HH:mm').format(
      notification.createdAt.toLocal(),
    );

    return Dismissible(
      key: ValueKey<String>(notification.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDismissed(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: colors.error,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete_outline_rounded, color: colors.onError),
      ),
      child: Card(
        margin: EdgeInsets.zero,
        color: notification.read
            ? null
            : colors.primaryContainer.withValues(alpha: 0.28),
        child: ListTile(
          onTap: onTap,
          leading: Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                backgroundColor: colors.secondaryContainer,
                foregroundColor: colors.onSecondaryContainer,
                child: Icon(notification.icon, size: 20),
              ),
              if (!notification.read)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          title: Text(
            notification.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: notification.read ? FontWeight.w500 : FontWeight.w700,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Text(notification.subtitle),
              const SizedBox(height: 4),
              Text(
                timestamp,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          isThreeLine: true,
        ),
      ),
    );
  }
}

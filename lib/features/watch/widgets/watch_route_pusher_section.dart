import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/features/activity/models/local_activity_record.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Breadcrumb GPX route pusher section shown on `WatchSettingsScreen`.
class WatchRoutePusherSection extends StatelessWidget {
  const WatchRoutePusherSection({
    super.key,
    required this.activities,
    required this.pushedRouteIds,
    required this.busyRouteId,
    required this.onPush,
    required this.onDelete,
  });

  final List<LocalActivityRecord> activities;
  final Set<String> pushedRouteIds;
  final String? busyRouteId;
  final ValueChanged<LocalActivityRecord> onPush;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    return AdaptiveListSection(
      header: 'Breadcrumb Routes (Local GPX)',
      children: [
        if (activities.isEmpty)
          const AdaptiveEmptyStateText(
            message: 'No local GPX activities available to send to the watch.',
          )
        else
          for (final record in activities)
            _RouteActivityTile(
              record: record,
              isPushed: pushedRouteIds.contains(record.id),
              isBusy: busyRouteId == record.id,
              anyBusy: busyRouteId != null,
              onPush: () => onPush(record),
              onDelete: () => onDelete(record.id),
            ),
      ],
    );
  }
}

class _RouteActivityTile extends StatelessWidget {
  const _RouteActivityTile({
    required this.record,
    required this.isPushed,
    required this.isBusy,
    required this.anyBusy,
    required this.onPush,
    required this.onDelete,
  });

  final LocalActivityRecord record;
  final bool isPushed;
  final bool isBusy;
  final bool anyBusy;
  final VoidCallback onPush;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final date = record.startedAt.toLocal();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final km = (record.distanceMeters / 1000).toStringAsFixed(1);
    final sport = record.activityType.apiValue;
    final label = '${sport[0].toUpperCase()}${sport.substring(1)}';

    return AdaptiveListTile(
      leading: const AdaptiveIcon(
        materialIcon: Icons.route,
        cupertinoIcon: CupertinoIcons.map,
      ),
      title: '$label • ${date.year}-$month-$day',
      subtitle: isPushed
          ? '$km km • On watch'
          : '$km km • ${record.pointCount} points',
      trailing: isBusy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: AdaptiveLoadingIndicator(),
            )
          : isPushed
          ? AdaptiveButton(
              label: 'Remove',
              variant: AdaptiveButtonVariant.secondary,
              destructive: true,
              onPressed: anyBusy ? null : onDelete,
            )
          : AdaptiveButton(
              label: 'Send',
              variant: AdaptiveButtonVariant.secondary,
              onPressed: anyBusy ? null : onPush,
            ),
      onTap: anyBusy ? null : (isPushed ? onDelete : onPush),
    );
  }
}

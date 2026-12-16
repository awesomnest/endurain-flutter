import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Displays live companion watch link status, installed watch app version,
/// Bluetooth OTA update shortcut, and manual watch data sync action on
/// `WatchSettingsScreen`.
class WatchLinkStatusSection extends StatelessWidget {
  const WatchLinkStatusSection({
    super.key,
    required this.status,
    required this.onRefresh,
    this.watchInfo,
    this.isWatchUpdateAvailable = false,
    this.watchTargetVersionTag,
    this.onOpenUpdates,
    this.canSyncWatchData = false,
    this.isSyncingWatchData = false,
    this.onSyncWatchData,
  });

  final WatchLinkStatus status;
  final VoidCallback onRefresh;
  final WatchDeviceInfo? watchInfo;
  final bool isWatchUpdateAvailable;
  final String? watchTargetVersionTag;
  final VoidCallback? onOpenUpdates;
  final bool canSyncWatchData;
  final bool isSyncingWatchData;
  final VoidCallback? onSyncWatchData;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final info = watchInfo;
    final isInstalledOnWatch =
        status == WatchLinkStatus.connected ||
        status == WatchLinkStatus.disconnected;
    final showPreOtaTile =
        info == null && isInstalledOnWatch && onOpenUpdates != null;
    final showUpdateButton = isWatchUpdateAvailable && onOpenUpdates != null;
    final showSyncButton = canSyncWatchData && onSyncWatchData != null;

    return AdaptiveListSection(
      header: 'Watch Link Status',
      children: [
        AdaptiveListTile(
          leading: AdaptiveIcon(
            materialIcon: status.isReachable ? Icons.watch : Icons.watch_off,
            cupertinoIcon: CupertinoIcons.device_phone_portrait,
            color: status.isReachable ? brand.brand : null,
          ),
          title: _labelForStatus(status),
          subtitle: _descriptionForStatus(status),
          trailing: const AdaptiveIcon(
            materialIcon: Icons.refresh,
            cupertinoIcon: CupertinoIcons.refresh,
          ),
          onTap: onRefresh,
        ),
        if (info != null)
          AdaptiveListTile(
            leading: AdaptiveIcon(
              materialIcon: isWatchUpdateAvailable
                  ? Icons.system_update
                  : Icons.verified_outlined,
              cupertinoIcon: isWatchUpdateAvailable
                  ? CupertinoIcons.arrow_down_circle
                  : CupertinoIcons.checkmark_seal,
              color: isWatchUpdateAvailable ? brand.brand : null,
            ),
            title: 'Watch App Version: ${info.displayVersion}',
            subtitle: _versionSubtitle(info),
            trailing: onOpenUpdates == null
                ? null
                : const AdaptiveIcon(
                    materialIcon: Icons.chevron_right,
                    cupertinoIcon: CupertinoIcons.chevron_forward,
                  ),
            onTap: onOpenUpdates,
          )
        else if (showPreOtaTile)
          AdaptiveListTile(
            leading: const AdaptiveIcon(
              materialIcon: Icons.info_outline,
              cupertinoIcon: CupertinoIcons.info_circle,
            ),
            title: 'Watch App Version: Pre-OTA Build',
            subtitle: 'Install the latest release once to unlock 1-tap Bluetooth updates.',
            trailing: const AdaptiveIcon(
              materialIcon: Icons.chevron_right,
              cupertinoIcon: CupertinoIcons.chevron_forward,
            ),
            onTap: onOpenUpdates,
          ),
        if (showUpdateButton || showSyncButton)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              UIConstants.paddingStandard,
              UIConstants.paddingCompact,
              UIConstants.paddingStandard,
              UIConstants.paddingStandard,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showUpdateButton)
                  AdaptiveButton(
                    key: const ValueKey<String>('watch-open-updates-button'),
                    label: watchTargetVersionTag == null
                        ? 'Update Watch over Bluetooth'
                        : 'Update Watch ($watchTargetVersionTag)',
                    expand: true,
                    onPressed: onOpenUpdates,
                  ),
                if (showUpdateButton && showSyncButton)
                  const SizedBox(height: UIConstants.paddingCompact),
                if (showSyncButton)
                  AdaptiveButton(
                    key: const ValueKey<String>('watch-sync-now-button'),
                    label: isSyncingWatchData
                        ? 'Syncing Watch Data...'
                        : 'Sync Watch Data Now',
                    variant: AdaptiveButtonVariant.secondary,
                    expand: true,
                    onPressed: isSyncingWatchData ? null : onSyncWatchData,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  String _versionSubtitle(WatchDeviceInfo info) {
    if (isWatchUpdateAvailable) {
      final tag = watchTargetVersionTag;
      return tag == null
          ? 'Newer release available — tap to update over Bluetooth.'
          : 'Update $tag available — tap to update over Bluetooth.';
    }
    if (info.canInstallPackages) {
      return 'Up to date • Bluetooth OTA updates enabled.';
    }
    return 'One-time ADB install permission needed for Bluetooth updates.';
  }

  static String _labelForStatus(WatchLinkStatus status) {
    return switch (status) {
      WatchLinkStatus.connected => 'Connected',
      WatchLinkStatus.disconnected => 'Disconnected',
      WatchLinkStatus.appNotInstalled => 'Watch app not installed',
      WatchLinkStatus.unpaired => 'No watch paired',
      WatchLinkStatus.unavailable => 'Watch services unavailable',
      WatchLinkStatus.unsupported => 'Not supported on this device',
    };
  }

  static String _descriptionForStatus(WatchLinkStatus status) {
    return switch (status) {
      WatchLinkStatus.connected =>
        'Ready to sync workouts, settings, and breadcrumb routes.',
      WatchLinkStatus.disconnected =>
        'Changes are queued and will sync when the watch reconnects.',
      WatchLinkStatus.appNotInstalled =>
        'Install the tadej app on your paired watch to enable sync.',
      WatchLinkStatus.unpaired =>
        'Pair a Wear OS watch with this phone to connect.',
      WatchLinkStatus.unavailable =>
        'Wearable Data Layer services are unavailable on this phone.',
      WatchLinkStatus.unsupported =>
        'Companion watch sync is unavailable on this build or platform.',
    };
  }
}

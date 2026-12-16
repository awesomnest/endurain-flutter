import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/updates/controllers/watch_apk_update_controller.dart';
import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Wear OS companion update section shown on `AppUpdatesScreen`.
///
/// When a Wear OS Data Layer stack is available on Android, shows the paired
/// watch's live installed version, 1-tap Bluetooth OTA update controls with
/// download + `ChannelClient` transfer progress, and a copyable one-time ADB
/// permission command when `REQUEST_INSTALL_PACKAGES` has not yet been granted
/// on the watch. Falls back to the manual `wear-release.apk` download card on
/// platforms without a paired Wear OS transport.
class WearOtaUpdateSection extends StatefulWidget {
  const WearOtaUpdateSection({
    super.key,
    required this.onOpenUrl,
    this.watchController,
    this.release,
  });

  final Future<void> Function(String url) onOpenUrl;
  final WatchApkUpdateController? watchController;
  final AppReleaseInfo? release;

  @override
  State<WearOtaUpdateSection> createState() => _WearOtaUpdateSectionState();
}

class _WearOtaUpdateSectionState extends State<WearOtaUpdateSection> {
  bool _copiedAdbCommand = false;

  Future<void> _copyAdbCommand() async {
    await Clipboard.setData(
      const ClipboardData(text: WatchApkUpdateController.adbGrantCommand),
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _copiedAdbCommand = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final watchController = widget.watchController;
    if (watchController == null || !watchController.isSupported) {
      final release = widget.release;
      final wearApkUrl = release?.wearApkUrl;
      if (release == null || wearApkUrl == null || wearApkUrl.isEmpty) {
        return const SizedBox.shrink();
      }
      return _ManualWearDownloadCard(
        tagName: release.tagName,
        wearApkUrl: wearApkUrl,
        onOpenUrl: widget.onOpenUrl,
      );
    }

    final brand = BrandColors.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final info = watchController.watchInfo;
    final linkStatus = watchController.linkStatus;
    final phase = watchController.phase;
    final progress = watchController.progress;
    final isOutdated = watchController.isWatchOutdated;
    final isLegacy = watchController.isLegacyWatchBuild;
    final targetTag = watchController.targetVersionTag;
    final wearRelease = watchController.latestWearRelease ?? widget.release;
    final wearApkUrl = wearRelease?.wearApkUrl;
    final showAdbCard =
        phase == WatchOtaPhase.permissionRequired ||
        (info != null && !info.canInstallPackages);

    return AdaptiveListSection(
      header: isOutdated
          ? 'Wear OS Watch Update Available'
          : 'Wear OS Companion Watch',
      children: [
        AdaptiveListTile(
          leading: AdaptiveIcon(
            materialIcon: linkStatus.isReachable
                ? Icons.watch
                : Icons.watch_off,
            cupertinoIcon: CupertinoIcons.device_phone_portrait,
            color: brand.brand,
          ),
          title: _watchTitle(
            isLoaded: watchController.isLoaded,
            info: info,
            isLegacy: isLegacy,
            linkStatus: linkStatus,
          ),
          subtitle: _watchSubtitle(
            isLoaded: watchController.isLoaded,
            info: info,
            isLegacy: isLegacy,
            isOutdated: isOutdated,
            targetTag: targetTag,
            linkStatus: linkStatus,
            phase: phase,
          ),
          trailing: AdaptiveIcon(
            materialIcon: Icons.refresh,
            cupertinoIcon: CupertinoIcons.refresh,
            color: colorScheme.onSurfaceVariant,
          ),
          onTap: watchController.isBusy
              ? null
              : () => unawaited(watchController.refreshWatchState()),
        ),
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
              if (_phaseMessage(watchController) case final message?) ...[
                Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: phase == WatchOtaPhase.error
                        ? colorScheme.error
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: UIConstants.paddingMedium),
              ],
              if (watchController.isBusy) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    color: brand.brand,
                  ),
                ),
                const SizedBox(height: UIConstants.paddingMedium),
              ],
              if (showAdbCard) ...[
                _AdbPermissionSetupCard(
                  copied: _copiedAdbCommand,
                  onCopy: _copyAdbCommand,
                ),
                const SizedBox(height: UIConstants.paddingMedium),
              ],
              ..._buildActions(
                watchController: watchController,
                info: info,
                isOutdated: isOutdated,
                targetTag: targetTag,
                wearApkUrl: wearApkUrl,
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildActions({
    required WatchApkUpdateController watchController,
    required WatchDeviceInfo? info,
    required bool isOutdated,
    required String? targetTag,
    required String? wearApkUrl,
  }) {
    final actions = <Widget>[];
    if (!watchController.isBusy && info != null) {
      final label = isOutdated
          ? 'Update Watch over Bluetooth'
                '${targetTag != null ? ' ($targetTag)' : ''}'
          : 'Reinstall Watch APK over Bluetooth';
      actions.add(
        AdaptiveButton(
          key: const ValueKey<String>('wear-ota-push-button'),
          label: label,
          variant: isOutdated
              ? AdaptiveButtonVariant.primary
              : AdaptiveButtonVariant.secondary,
          expand: true,
          onPressed: () => unawaited(watchController.downloadAndPushToWatch()),
        ),
      );
    }

    if (!watchController.isBusy &&
        wearApkUrl != null &&
        wearApkUrl.isNotEmpty) {
      if (actions.isNotEmpty) {
        actions.add(const SizedBox(height: UIConstants.paddingCompact));
      }
      actions.add(
        AdaptiveButton(
          label: 'Download Wear APK',
          variant: AdaptiveButtonVariant.secondary,
          expand: true,
          onPressed: () => unawaited(widget.onOpenUrl(wearApkUrl)),
        ),
      );
    }

    return actions;
  }

  String _watchTitle({
    required bool isLoaded,
    required WatchDeviceInfo? info,
    required bool isLegacy,
    required WatchLinkStatus linkStatus,
  }) {
    if (!isLoaded) {
      return 'Checking Paired Watch…';
    }
    if (info != null) {
      return 'Watch Version: ${info.displayVersion}';
    }
    if (isLegacy) {
      return 'Watch Installed (Pre-OTA Build)';
    }
    return switch (linkStatus) {
      WatchLinkStatus.appNotInstalled => 'Watch App Not Installed',
      WatchLinkStatus.unpaired => 'No Wear OS Watch Paired',
      _ => 'Paired Wear OS Watch',
    };
  }

  String _watchSubtitle({
    required bool isLoaded,
    required WatchDeviceInfo? info,
    required bool isLegacy,
    required bool isOutdated,
    required String? targetTag,
    required WatchLinkStatus linkStatus,
    required WatchOtaPhase phase,
  }) {
    if (!isLoaded) {
      return 'Reading watch version over Wearable Data Layer…';
    }
    if (info != null) {
      final conn = linkStatus == WatchLinkStatus.connected
          ? 'Connected'
          : 'Disconnected';
      if (phase == WatchOtaPhase.installed && !isOutdated) {
        return '$conn • Watch is up to date.';
      }
      if (isOutdated) {
        final label = targetTag ?? 'New version';
        return '$conn • $label is ready to install over Bluetooth.';
      }
      final otaStatus = info.canInstallPackages
          ? 'Bluetooth OTA ready'
          : 'One-time ADB permission needed';
      return '$conn • Up to date ($otaStatus).';
    }
    if (isLegacy) {
      return 'Your watch is running an older build without the Bluetooth '
          'self-updater. Install this release once via Wear Installer or ADB '
          'to unlock 1-tap Bluetooth updates.';
    }
    if (linkStatus == WatchLinkStatus.appNotInstalled) {
      return 'First-time install requires Wear Installer or Wireless ADB once. '
          'Future updates happen directly from this screen over Bluetooth.';
    }
    return 'Pair your Wear OS watch with this phone to check and push updates.';
  }

  String? _phaseMessage(WatchApkUpdateController controller) {
    final pct = controller.progress == null
        ? null
        : (controller.progress! * 100).round();
    return switch (controller.phase) {
      WatchOtaPhase.idle => null,
      WatchOtaPhase.downloading =>
        pct == null
            ? 'Downloading Wear OS APK…'
            : 'Downloading Wear OS APK ($pct%)…',
      WatchOtaPhase.transferring =>
        pct == null
            ? 'Sending update to watch over Bluetooth…'
            : 'Sending update to watch over Bluetooth ($pct%)…',
      WatchOtaPhase.awaitingWatchConfirm =>
        'Package transferred to watch. Tap the update prompt or notification '
            'on your watch if Wear OS asks to confirm.',
      WatchOtaPhase.permissionRequired =>
        'Grant the one-time install permission on your watch using the ADB '
            'command below, then tap Update Watch over Bluetooth.',
      WatchOtaPhase.installed =>
        'Watch updated to '
            '${controller.watchInfo?.displayVersion ?? controller.targetVersionTag ?? 'latest'}.',
      WatchOtaPhase.error =>
        controller.errorMessage ?? 'Could not update the watch.',
    };
  }
}

class _AdbPermissionSetupCard extends StatelessWidget {
  const _AdbPermissionSetupCard({required this.copied, required this.onCopy});

  final bool copied;
  final Future<void> Function() onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingMedium),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(
          color: colorScheme.outlineVariant,
          width: AppThemeTokens.hairlineWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'One-Time Wear OS Permission',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: UIConstants.paddingSmall),
          Text(
            'Wear OS hides the "Install unknown apps" toggle on most watches. '
            'Run this command once over Wireless ADB to enable Bluetooth OTA '
            'updates for all future releases:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          SelectableText(
            WatchApkUpdateController.adbGrantCommand,
            style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          AdaptiveButton(
            key: const ValueKey<String>('wear-ota-copy-adb-button'),
            label: copied ? 'Copied ADB Command' : 'Copy ADB Command',
            variant: AdaptiveButtonVariant.secondary,
            expand: true,
            onPressed: () => unawaited(onCopy()),
          ),
        ],
      ),
    );
  }
}

class _ManualWearDownloadCard extends StatelessWidget {
  const _ManualWearDownloadCard({
    required this.tagName,
    required this.wearApkUrl,
    required this.onOpenUrl,
  });

  final String tagName;
  final String wearApkUrl;
  final Future<void> Function(String url) onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return AdaptiveListSection(
      header: 'Wear OS Update Available',
      children: [
        AdaptiveListTile(
          leading: AdaptiveIcon(
            materialIcon: Icons.watch,
            cupertinoIcon: CupertinoIcons.device_phone_portrait,
            color: brand.brand,
          ),
          title: 'wear-release.apk ($tagName)',
          subtitle:
              'Included in this release for sideloading to your watch via '
              'Wear Installer or ADB.',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            UIConstants.paddingStandard,
            UIConstants.paddingSmall,
            UIConstants.paddingStandard,
            UIConstants.paddingStandard,
          ),
          child: AdaptiveButton(
            label: 'Download Wear APK',
            variant: AdaptiveButtonVariant.secondary,
            expand: true,
            onPressed: () => unawaited(onOpenUrl(wearApkUrl)),
          ),
        ),
      ],
    );
  }
}

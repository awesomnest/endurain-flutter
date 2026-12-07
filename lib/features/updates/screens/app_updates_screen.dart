import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/updates/controllers/app_update_controller.dart';
import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:material_ui/material_ui.dart';

/// Displays installed app version, GitHub Releases update status, release
/// notes, in-app Android APK installation controls, and Wear OS APK download.
class AppUpdatesScreen extends StatefulWidget {
  const AppUpdatesScreen({
    super.key,
    required this.controller,
    required this.urlLauncher,
  });

  final AppUpdateController controller;
  final UrlLauncherService urlLauncher;

  @override
  State<AppUpdatesScreen> createState() => _AppUpdatesScreenState();
}

class _AppUpdatesScreenState extends State<AppUpdatesScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.loadInstalledVersion());
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'App Updates',
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final controller = widget.controller;
          final release = controller.availableRelease;
          final wearApkUrl = release?.wearApkUrl;
          final hasWearApk = wearApkUrl != null && wearApkUrl.isNotEmpty;

          return ListView(
            padding: readableContentPadding(context),
            children: [
              _VersionStatusSection(
                controller: controller,
                onOpenUrl: _openExternalUrl,
              ),
              if (release != null &&
                  release.releaseNotes.trim().isNotEmpty) ...[
                const SizedBox(height: UIConstants.paddingStandard),
                _ReleaseNotesSection(
                  release: release,
                  onOpenUrl: _openExternalUrl,
                ),
              ],
              if (hasWearApk) ...[
                const SizedBox(height: UIConstants.paddingStandard),
                _WearUpdateSection(
                  tagName: release!.tagName,
                  wearApkUrl: wearApkUrl,
                  onOpenUrl: _openExternalUrl,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) {
      return;
    }
    await widget.urlLauncher.launchExternalApplication(uri);
  }
}

class _VersionStatusSection extends StatelessWidget {
  const _VersionStatusSection({
    required this.controller,
    required this.onOpenUrl,
  });

  final AppUpdateController controller;
  final Future<void> Function(String url) onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    final status = controller.status;
    final release = controller.availableRelease;
    final versionLabel = controller.currentVersionLabel.isEmpty
        ? 'Loading…'
        : controller.currentVersionLabel;

    final hasPhoneApk =
        release?.phoneApkUrl != null && release!.phoneApkUrl!.isNotEmpty;
    final canInstallInApp = controller.isInstallerSupported && hasPhoneApk;

    return AdaptiveListSection(
      header: 'Status',
      children: [
        AdaptiveListTile(
          leading: AdaptiveIcon(
            materialIcon: Icons.info_outline,
            cupertinoIcon: CupertinoIcons.info_circle,
            color: brand.brand,
          ),
          title: 'Installed Version',
          subtitle: versionLabel,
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
              _StatusSummaryText(
                status: status,
                release: release,
                downloadProgress: controller.downloadProgress,
                errorMessage: controller.errorMessage,
                colorScheme: colorScheme,
              ),
              if (status == AppUpdateStatus.checking) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                const AdaptiveProgressBar(),
              ],
              if (status == AppUpdateStatus.downloading) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: controller.downloadProgress,
                    minHeight: 6,
                    color: brand.brand,
                  ),
                ),
              ],
              const SizedBox(height: UIConstants.paddingStandard),
              ..._buildActionButtons(
                status: status,
                release: release,
                canInstallInApp: canInstallInApp,
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildActionButtons({
    required AppUpdateStatus status,
    required AppReleaseInfo? release,
    required bool canInstallInApp,
  }) {
    final actions = <Widget>[];
    final isBusy =
        status == AppUpdateStatus.checking ||
        status == AppUpdateStatus.downloading;

    if (status == AppUpdateStatus.available && canInstallInApp) {
      actions.add(
        AdaptiveButton(
          label: 'Download & Install Update',
          expand: true,
          onPressed: () => unawaited(controller.downloadAndInstall()),
        ),
      );
    } else if (status == AppUpdateStatus.available &&
        release != null &&
        release.htmlUrl.isNotEmpty) {
      actions.add(
        AdaptiveButton(
          label: 'View Release on GitHub',
          expand: true,
          onPressed: () => unawaited(onOpenUrl(release.htmlUrl)),
        ),
      );
    } else if (status == AppUpdateStatus.permissionRequired) {
      actions.add(
        AdaptiveButton(
          label: 'Allow Installs in Settings',
          expand: true,
          onPressed: () =>
              unawaited(controller.openInstallPermissionSettings()),
        ),
      );
      actions.add(const SizedBox(height: UIConstants.paddingCompact));
      actions.add(
        AdaptiveButton(
          label: 'Install Downloaded Update',
          variant: AdaptiveButtonVariant.secondary,
          expand: true,
          onPressed: () => unawaited(controller.retryInstallAfterPermission()),
        ),
      );
    } else if (status == AppUpdateStatus.installing) {
      actions.add(
        AdaptiveButton(
          label: 'Install Downloaded Update',
          expand: true,
          onPressed: () => unawaited(controller.retryInstallAfterPermission()),
        ),
      );
    }

    if (!isBusy) {
      if (actions.isNotEmpty) {
        actions.add(const SizedBox(height: UIConstants.paddingCompact));
      }
      actions.add(
        AdaptiveButton(
          label: 'Check for Updates',
          variant: actions.isEmpty
              ? AdaptiveButtonVariant.primary
              : AdaptiveButtonVariant.secondary,
          expand: true,
          onPressed: () => unawaited(controller.checkNow()),
        ),
      );
    }

    return actions;
  }
}

class _StatusSummaryText extends StatelessWidget {
  const _StatusSummaryText({
    required this.status,
    required this.release,
    required this.downloadProgress,
    required this.errorMessage,
    required this.colorScheme,
  });

  final AppUpdateStatus status;
  final AppReleaseInfo? release;
  final double? downloadProgress;
  final String? errorMessage;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.bodyMedium;
    final message = switch (status) {
      AppUpdateStatus.idle => 'Check GitHub Releases to see if a newer version of tadej is available.',
      AppUpdateStatus.checking => 'Checking GitHub Releases…',
      AppUpdateStatus.upToDate => 'You are running the latest version.',
      AppUpdateStatus.available => _availableSummary(release),
      AppUpdateStatus.downloading =>
        downloadProgress == null
            ? 'Downloading update…'
            : 'Downloading update (${(downloadProgress! * 100).round()}%)…',
      AppUpdateStatus.permissionRequired =>
        errorMessage ??
            'Allow tadej to install app updates in Android Settings, then tap '
                'Install Downloaded Update.',
      AppUpdateStatus.installing => 'Package installer launched. Follow Android\'s prompt to finish updating.',
      AppUpdateStatus.error =>
        errorMessage ?? 'Unable to complete the update check.',
    };

    final color = status == AppUpdateStatus.error
        ? colorScheme.error
        : colorScheme.onSurfaceVariant;

    return Text(message, style: textStyle?.copyWith(color: color));
  }

  String _availableSummary(AppReleaseInfo? release) {
    if (release == null) {
      return 'An update is available.';
    }
    final sizeBytes = release.phoneApkSizeBytes;
    if (sizeBytes != null && sizeBytes > 0) {
      final sizeMb = (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
      return 'Version ${release.tagName} is available ($sizeMb MB).';
    }
    return 'Version ${release.tagName} is available.';
  }
}

class _ReleaseNotesSection extends StatelessWidget {
  const _ReleaseNotesSection({required this.release, required this.onOpenUrl});

  final AppReleaseInfo release;
  final Future<void> Function(String url) onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AdaptiveListSection(
      header: 'Release Notes',
      children: [
        Padding(
          padding: const EdgeInsets.all(UIConstants.paddingStandard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                release.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: UIConstants.paddingCompact),
              Text(
                release.releaseNotes.trim(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (release.htmlUrl.isNotEmpty) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                AdaptiveButton(
                  label: 'Open on GitHub',
                  variant: AdaptiveButtonVariant.secondary,
                  expand: true,
                  onPressed: () => unawaited(onOpenUrl(release.htmlUrl)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _WearUpdateSection extends StatelessWidget {
  const _WearUpdateSection({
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

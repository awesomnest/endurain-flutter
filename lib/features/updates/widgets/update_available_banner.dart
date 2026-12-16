import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/updates/controllers/app_update_controller.dart';
import 'package:endurain/features/updates/controllers/watch_apk_update_controller.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Compact tadej-themed banner prompting the user when a newer GitHub Release
/// is available for the phone or paired Wear OS watch, with inline download
/// progress and install permission controls.
class UpdateAvailableBanner extends StatelessWidget {
  const UpdateAvailableBanner({
    super.key,
    required this.controller,
    this.watchController,
    this.onOpenUpdates,
  });

  final AppUpdateController controller;
  final WatchApkUpdateController? watchController;
  final VoidCallback? onOpenUpdates;

  @override
  Widget build(BuildContext context) {
    final listenable = watchController == null
        ? controller
        : Listenable.merge([controller, watchController]);
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        if (!controller.shouldShowBanner) {
          final watch = watchController;
          if (watch != null && watch.isWatchOutdated && onOpenUpdates != null) {
            return _WatchOnlyUpdateBanner(
              watchController: watch,
              onOpenUpdates: onOpenUpdates!,
            );
          }
          return const SizedBox.shrink();
        }
        final release = controller.availableRelease!;
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final brand = BrandColors.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final status = controller.status;

        final cardColor = isDark ? brand.brandDarkSurface : brand.brandLight;
        final borderColor = isDark
            ? brand.brand.withValues(alpha: 0.45)
            : brand.brand.withValues(alpha: 0.30);

        final progress = controller.downloadProgress;
        final progressPercent = progress == null
            ? null
            : (progress * 100).round();

        return Container(
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
            border: Border.all(
              color: borderColor,
              width: AppThemeTokens.hairlineWidth,
            ),
          ),
          padding: const EdgeInsets.all(UIConstants.paddingStandard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: onOpenUpdates,
                borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(UIConstants.paddingCompact),
                      decoration: BoxDecoration(
                        color: brand.brand.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(
                          AppThemeTokens.radiusInput,
                        ),
                      ),
                      child: AdaptiveIcon(
                        materialIcon: Icons.system_update,
                        cupertinoIcon: CupertinoIcons.arrow_down_circle_fill,
                        color: brand.brand,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: UIConstants.paddingMedium),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _headlineFor(status, release.tagName),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: UIConstants.paddingSmall),
                          Text(
                            _subtitleFor(status, progressPercent),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (status == AppUpdateStatus.downloading) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    color: brand.brand,
                  ),
                ),
              ],
              if (status != AppUpdateStatus.downloading) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                Row(
                  children: [
                    Expanded(
                      child: _buildPrimaryAction(
                        status: status,
                        hasPhoneApk:
                            release.phoneApkUrl != null &&
                            release.phoneApkUrl!.isNotEmpty,
                      ),
                    ),
                    if (status == AppUpdateStatus.permissionRequired) ...[
                      const SizedBox(width: UIConstants.paddingCompact),
                      AdaptiveButton(
                        label: 'Install',
                        variant: AdaptiveButtonVariant.secondary,
                        onPressed: () =>
                            unawaited(controller.retryInstallAfterPermission()),
                      ),
                    ] else ...[
                      const SizedBox(width: UIConstants.paddingCompact),
                      AdaptiveButton(
                        label: 'Later',
                        variant: AdaptiveButtonVariant.secondary,
                        onPressed: () => unawaited(controller.dismissBanner()),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPrimaryAction({
    required AppUpdateStatus status,
    required bool hasPhoneApk,
  }) {
    if (status == AppUpdateStatus.permissionRequired) {
      return AdaptiveButton(
        label: 'Grant Permission',
        expand: true,
        onPressed: () => unawaited(controller.openInstallPermissionSettings()),
      );
    }
    if (status == AppUpdateStatus.installing) {
      return AdaptiveButton(
        label: 'Install',
        expand: true,
        onPressed: () => unawaited(controller.retryInstallAfterPermission()),
      );
    }
    final canInstallInApp = controller.isInstallerSupported && hasPhoneApk;
    return AdaptiveButton(
      label: 'Update',
      expand: true,
      onPressed: canInstallInApp
          ? () => unawaited(controller.downloadAndInstall())
          : onOpenUpdates,
    );
  }

  String _headlineFor(AppUpdateStatus status, String tagName) {
    return switch (status) {
      AppUpdateStatus.downloading => 'Downloading $tagName…',
      AppUpdateStatus.permissionRequired => 'Allow app installs to update',
      AppUpdateStatus.installing => 'Ready to install $tagName',
      _ => 'Update available ($tagName)',
    };
  }

  String _subtitleFor(AppUpdateStatus status, int? progressPercent) {
    return switch (status) {
      AppUpdateStatus.downloading =>
        progressPercent == null
            ? 'Downloading release APK…'
            : 'Downloading release APK ($progressPercent%)',
      AppUpdateStatus.permissionRequired =>
        'Grant install permission in Android Settings, then tap Install.',
      AppUpdateStatus.installing =>
        'Tap Install if Android did not open the package installer.',
      _ => 'A newer version of tadej is ready from GitHub Releases.',
    };
  }
}

class _WatchOnlyUpdateBanner extends StatelessWidget {
  const _WatchOnlyUpdateBanner({
    required this.watchController,
    required this.onOpenUpdates,
  });

  final WatchApkUpdateController watchController;
  final VoidCallback onOpenUpdates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark ? brand.brandDarkSurface : brand.brandLight;
    final borderColor = isDark
        ? brand.brand.withValues(alpha: 0.45)
        : brand.brand.withValues(alpha: 0.30);
    final tag = watchController.targetVersionTag;
    final watchVersion = watchController.watchInfo?.displayVersion;

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        border: Border.all(
          color: borderColor,
          width: AppThemeTokens.hairlineWidth,
        ),
      ),
      padding: const EdgeInsets.all(UIConstants.paddingStandard),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onOpenUpdates,
            borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(UIConstants.paddingCompact),
                  decoration: BoxDecoration(
                    color: brand.brand.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(
                      AppThemeTokens.radiusInput,
                    ),
                  ),
                  child: AdaptiveIcon(
                    materialIcon: Icons.watch,
                    cupertinoIcon: CupertinoIcons.device_phone_portrait,
                    color: brand.brand,
                    size: 20,
                  ),
                ),
                const SizedBox(width: UIConstants.paddingMedium),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tag == null
                            ? 'Watch update available'
                            : 'Watch update available ($tag)',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: UIConstants.paddingSmall),
                      Text(
                        watchVersion == null || watchVersion.isEmpty
                            ? 'Update your paired Wear OS watch over Bluetooth.'
                            : 'Paired watch is on $watchVersion. Update it over '
                                  'Bluetooth — no ADB needed.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          AdaptiveButton(
            label: 'Update Watch',
            expand: true,
            onPressed: onOpenUpdates,
          ),
        ],
      ),
    );
  }
}

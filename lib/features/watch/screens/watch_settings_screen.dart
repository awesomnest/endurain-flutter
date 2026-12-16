import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/watch/controllers/watch_settings_controller.dart';
import 'package:endurain/features/watch/widgets/watch_link_status_section.dart';
import 'package:endurain/features/watch/widgets/watch_route_pusher_section.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Companion-watch configuration screen: displays live watch link status and
/// installed version, 24/7 passive health tracking toggle, HR zone thresholds,
/// optional Home-LAN direct Wi-Fi upload credentials, and a GPX route pusher.
class WatchSettingsScreen extends StatefulWidget {
  const WatchSettingsScreen({
    super.key,
    this.controller,
    this.createController,
    this.onOpenWellness,
    this.watchUpdateListenable,
    this.isWatchUpdateAvailable,
    this.watchTargetVersionTag,
    this.onOpenUpdates,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final WatchSettingsController? controller;
  final WatchSettingsController Function()? createController;
  final VoidCallback? onOpenWellness;
  final Listenable? watchUpdateListenable;
  final bool Function()? isWatchUpdateAvailable;
  final String? Function()? watchTargetVersionTag;
  final VoidCallback? onOpenUpdates;

  @override
  State<WatchSettingsScreen> createState() => _WatchSettingsScreenState();
}

class _WatchSettingsScreenState extends State<WatchSettingsScreen>
    with OwnedControllers {
  late final WatchSettingsController _controller;
  final TextEditingController _maxHrController = TextEditingController();
  final TextEditingController _restingHrController = TextEditingController();
  final TextEditingController _directUrlController = TextEditingController();
  final TextEditingController _directApiKeyController = TextEditingController();

  bool _fieldsHydrated = false;
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
      onChanged: _onControllerChanged,
    );
    widget.watchUpdateListenable?.addListener(_onWatchUpdateChanged);
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    widget.watchUpdateListenable?.removeListener(_onWatchUpdateChanged);
    _maxHrController.dispose();
    _restingHrController.dispose();
    _directUrlController.dispose();
    _directApiKeyController.dispose();
    super.dispose();
  }

  void _onWatchUpdateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    if (_controller.isLoaded && !_fieldsHydrated) {
      _fieldsHydrated = true;
      _maxHrController.text = _controller.maxHr?.toString() ?? '';
      _restingHrController.text = _controller.restingHr?.toString() ?? '';
      _directUrlController.text = _controller.directUploadUrl ?? '';
      _directApiKeyController.text = _controller.directUploadApiKey ?? '';
    }
    setState(() {});
  }

  Future<void> _saveSettings() async {
    final maxHrText = _maxHrController.text.trim();
    final restingHrText = _restingHrController.text.trim();
    final maxHr = maxHrText.isEmpty ? null : int.tryParse(maxHrText);
    final restingHr = restingHrText.isEmpty
        ? null
        : int.tryParse(restingHrText);
    if ((maxHrText.isNotEmpty && maxHr == null) ||
        (restingHrText.isNotEmpty && restingHr == null)) {
      await _controller.saveAndPublishSettings(
        maxHr: maxHrText.isNotEmpty && maxHr == null ? -1 : maxHr,
        restingHr: restingHrText.isNotEmpty && restingHr == null
            ? -1
            : restingHr,
        directUploadUrl: _directUrlController.text,
        directUploadApiKey: _directApiKeyController.text,
      );
      return;
    }
    await _controller.saveAndPublishSettings(
      maxHr: maxHr,
      restingHr: restingHr,
      directUploadUrl: _directUrlController.text,
      directUploadApiKey: _directApiKeyController.text,
    );
  }

  Future<void> _syncHrZonesFromServer() async {
    final synced = await _controller.syncHrZonesFromServer();
    if (!mounted || !synced) {
      return;
    }
    _maxHrController.text = _controller.maxHr?.toString() ?? '';
    _restingHrController.text = _controller.restingHr?.toString() ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Watch Companion',
      body: !_controller.isLoaded
          ? const Center(child: AdaptiveLoadingIndicator())
          : ListView(
              padding: readableContentPadding(context),
              children: [
                WatchLinkStatusSection(
                  status: _controller.linkStatus,
                  watchInfo: _controller.watchInfo,
                  isWatchUpdateAvailable:
                      widget.isWatchUpdateAvailable?.call() ?? false,
                  watchTargetVersionTag: widget.watchTargetVersionTag?.call(),
                  onOpenUpdates: widget.onOpenUpdates,
                  canSyncWatchData: _controller.canSyncWatchData,
                  isSyncingWatchData: _controller.isSyncingWatchData,
                  onSyncWatchData: () =>
                      unawaited(_controller.syncWatchDataNow()),
                  onRefresh: () => unawaited(_controller.refreshLinkStatus()),
                ),
                if (_controller.errorMessage case final error?) ...[
                  const SizedBox(height: UIConstants.paddingSmall),
                  _FeedbackBanner(message: error, isError: true),
                ],
                if (_controller.statusMessage case final status?) ...[
                  const SizedBox(height: UIConstants.paddingSmall),
                  _FeedbackBanner(message: status, isError: false),
                ],
                const SizedBox(height: UIConstants.paddingStandard),
                AdaptiveListSection(
                  header: '24/7 Health Tracking (Direct Wear OS)',
                  children: [
                    AdaptiveSwitchListTile(
                      title: 'Steps, Sleep & Resting HR',
                      subtitle:
                          'Collect directly from watch sensors with zero '
                          'Samsung Health or Health Connect.',
                      value: _controller.passiveHealthEnabled,
                      onChanged: _controller.isSaving
                          ? null
                          : (enabled) => unawaited(
                              _controller.setPassiveHealthEnabled(enabled),
                            ),
                    ),
                    if (widget.onOpenWellness != null)
                      AdaptiveListTile(
                        leading: const AdaptiveIcon(
                          materialIcon: Icons.favorite_outline,
                          cupertinoIcon: CupertinoIcons.heart,
                        ),
                        title: 'Open Health & Wellness',
                        subtitle: 'View synced steps, sleep hypnograms & RHR',
                        trailing: const AdaptiveIcon(
                          materialIcon: Icons.chevron_right,
                          cupertinoIcon: CupertinoIcons.chevron_forward,
                        ),
                        onTap: widget.onOpenWellness,
                      ),
                  ],
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                _HeartRateZonesSection(
                  maxHrController: _maxHrController,
                  restingHrController: _restingHrController,
                  canSyncFromServer: _controller.canSyncHrZonesFromServer,
                  isSyncingFromServer: _controller.isSyncingServerHrZones,
                  onSyncFromServer:
                      _controller.isSaving || _controller.isSyncingServerHrZones
                      ? null
                      : () => unawaited(_syncHrZonesFromServer()),
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                _DirectUploadSection(
                  urlController: _directUrlController,
                  apiKeyController: _directApiKeyController,
                  obscureApiKey: _obscureApiKey,
                  onToggleObscure: () {
                    setState(() {
                      _obscureApiKey = !_obscureApiKey;
                    });
                  },
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                AdaptiveButton(
                  label: _controller.isSaving
                      ? 'Syncing to Watch...'
                      : 'Save & Sync to Watch',
                  expand: true,
                  onPressed: _controller.isSaving ? null : _saveSettings,
                ),
                const SizedBox(height: UIConstants.paddingLarge),
                WatchRoutePusherSection(
                  activities: _controller.gpxActivities,
                  pushedRouteIds: _controller.pushedRouteIds,
                  busyRouteId: _controller.busyRouteId,
                  onPush: (record) =>
                      unawaited(_controller.pushActivityRoute(record)),
                  onDelete: (id) =>
                      unawaited(_controller.deletePushedRoute(id)),
                ),
              ],
            ),
    );
  }
}

class _HeartRateZonesSection extends StatelessWidget {
  const _HeartRateZonesSection({
    required this.maxHrController,
    required this.restingHrController,
    required this.canSyncFromServer,
    required this.isSyncingFromServer,
    required this.onSyncFromServer,
  });

  final TextEditingController maxHrController;
  final TextEditingController restingHrController;
  final bool canSyncFromServer;
  final bool isSyncingFromServer;
  final VoidCallback? onSyncFromServer;

  @override
  Widget build(BuildContext context) {
    return AdaptiveListSection(
      header: 'Heart Rate Zones',
      children: [
        Padding(
          padding: const EdgeInsets.all(UIConstants.paddingStandard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdaptiveTextFormField(
                label: 'Max HR (bpm)',
                placeholder: 'e.g. 190',
                controller: maxHrController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              AdaptiveTextFormField(
                label: 'Resting HR (bpm)',
                placeholder: 'e.g. 55',
                controller: restingHrController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
              if (canSyncFromServer) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                AdaptiveButton(
                  key: const ValueKey<String>('watch-sync-server-hr-button'),
                  label: isSyncingFromServer
                      ? 'Syncing HR Zones...'
                      : 'Sync HR Zones from Server',
                  variant: AdaptiveButtonVariant.secondary,
                  expand: true,
                  onPressed: onSyncFromServer,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DirectUploadSection extends StatelessWidget {
  const _DirectUploadSection({
    required this.urlController,
    required this.apiKeyController,
    required this.obscureApiKey,
    required this.onToggleObscure,
  });

  final TextEditingController urlController;
  final TextEditingController apiKeyController;
  final bool obscureApiKey;
  final VoidCallback onToggleObscure;

  @override
  Widget build(BuildContext context) {
    return AdaptiveListSection(
      header: 'Home-LAN Direct Wi-Fi Upload (Optional)',
      children: [
        Padding(
          padding: const EdgeInsets.all(UIConstants.paddingStandard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Allow the watch to upload finished .fit workouts directly over '
                'home Wi-Fi using a tadej activities:upload API key.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              AdaptiveTextFormField(
                label: 'Server URL',
                placeholder: 'http://192.168.1.50:8080',
                controller: urlController,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              AdaptiveTextFormField(
                label: 'activities:upload API Key',
                placeholder: 'Optional scoped API key',
                controller: apiKeyController,
                obscureText: obscureApiKey,
                autocorrect: false,
                enableSuggestions: false,
                suffix: IconButton(
                  tooltip: obscureApiKey ? 'Show API key' : 'Hide API key',
                  onPressed: onToggleObscure,
                  icon: AdaptiveIcon(
                    materialIcon: obscureApiKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    cupertinoIcon: obscureApiKey
                        ? CupertinoIcons.eye
                        : CupertinoIcons.eye_slash,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = isError ? colorScheme.error : colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: UIConstants.paddingStandard,
        vertical: UIConstants.paddingSmall,
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: foreground),
      ),
    );
  }
}

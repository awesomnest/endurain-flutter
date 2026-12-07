import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/activity/models/local_activity_record.dart';
import 'package:endurain/features/watch/controllers/watch_settings_controller.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Companion-watch configuration screen: displays live watch link status,
/// heart-rate zone thresholds, optional Home-LAN direct Wi-Fi upload
/// credentials, and a GPX route pusher backed by local GPX activities.
class WatchSettingsScreen extends StatefulWidget {
  const WatchSettingsScreen({super.key, this.controller, this.createController})
    : assert(
        controller != null || createController != null,
        'Pass a controller or a factory for one.',
      );

  final WatchSettingsController? controller;
  final WatchSettingsController Function()? createController;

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
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _maxHrController.dispose();
    _restingHrController.dispose();
    _directUrlController.dispose();
    _directApiKeyController.dispose();
    super.dispose();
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
                _LinkStatusSection(
                  status: _controller.linkStatus,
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
                _RoutePusherSection(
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

class _LinkStatusSection extends StatelessWidget {
  const _LinkStatusSection({required this.status, required this.onRefresh});

  final WatchLinkStatus status;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return AdaptiveListSection(
      header: 'Watch Link Status',
      children: [
        AdaptiveListTile(
          leading: AdaptiveIcon(
            materialIcon: status.isReachable ? Icons.watch : Icons.watch_off,
            cupertinoIcon: CupertinoIcons.device_phone_portrait,
          ),
          title: _labelForStatus(status),
          subtitle: _descriptionForStatus(status),
          trailing: const AdaptiveIcon(
            materialIcon: Icons.refresh,
            cupertinoIcon: CupertinoIcons.refresh,
          ),
          onTap: onRefresh,
        ),
      ],
    );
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
        'Install the Endurain app on your paired watch to enable sync.',
      WatchLinkStatus.unpaired =>
        'Pair a Wear OS watch with this phone to connect.',
      WatchLinkStatus.unavailable =>
        'Wearable Data Layer services are unavailable on this phone.',
      WatchLinkStatus.unsupported =>
        'Companion watch sync is unavailable on this build or platform.',
    };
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
                'home Wi-Fi using an Endurain activities:upload API key.',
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

class _RoutePusherSection extends StatelessWidget {
  const _RoutePusherSection({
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

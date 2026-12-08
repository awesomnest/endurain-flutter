import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/integrations/controllers/integrations_controller.dart';
import 'package:endurain/features/integrations/models/integration_models.dart';
import 'package:endurain/features/integrations/services/integrations_service.dart';
import 'package:endurain/features/integrations/widgets/garmin_integration_card.dart';
import 'package:endurain/features/integrations/widgets/strava_integration_card.dart';
import 'package:endurain/features/integrations/widgets/sync_date_range_sheet.dart';
import 'package:endurain/features/integrations/widgets/wahoo_integration_card.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Unified Connected Services hub combining Wahoo Cloud, Strava, Garmin
/// Connect, Immich navigation, and global manual activity refresh.
class IntegrationsScreen extends StatefulWidget {
  const IntegrationsScreen({
    super.key,
    this.controller,
    this.createController,
    this.onOpenImmich,
    this.onOpenWebSecurity,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final IntegrationsController? controller;
  final IntegrationsController Function()? createController;
  final VoidCallback? onOpenImmich;
  final VoidCallback? onOpenWebSecurity;

  @override
  State<IntegrationsScreen> createState() => _IntegrationsScreenState();
}

class _IntegrationsScreenState extends State<IntegrationsScreen>
    with OwnedControllers {
  late final IntegrationsController _controller;
  bool _mfaDialogOpen = false;
  String? _promptedMfaJobId;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    _controller.addListener(_handleControllerUpdate);
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.removeListener(_handleControllerUpdate);
    super.dispose();
  }

  void _handleControllerUpdate() {
    if (!mounted) return;
    final jobId = _controller.activeJob?.id;
    if (_controller.isGarminMfaRequired &&
        !_mfaDialogOpen &&
        jobId != null &&
        _promptedMfaJobId != jobId) {
      _promptedMfaJobId = jobId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.isGarminMfaRequired && !_mfaDialogOpen) {
          unawaited(_promptGarminMfa());
        }
      });
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<StepUpPayload?> _promptStepUp(String title, String subtitle) {
    final overview = _controller.overview;
    return showStepUpVerificationDialog(
      context,
      hasLocalPassword: overview.hasLocalPassword,
      mfaEnabled: overview.mfaEnabled,
      title: title,
      subtitle: subtitle,
      onOpenWebSecurity: widget.onOpenWebSecurity,
    );
  }

  Future<void> _promptGarminMfa() async {
    if (_mfaDialogOpen) return;
    _mfaDialogOpen = true;
    try {
      final code = await showGarminMfaDialog(context);
      if (code == null || !mounted) return;
      final ok = await _controller.submitGarminMfa(code);
      _showFeedback(ok);
    } finally {
      _mfaDialogOpen = false;
    }
  }

  void _showFeedback(bool ok) {
    if (!mounted) return;
    if (ok && _controller.statusMessage != null) {
      _showSnack(_controller.statusMessage!);
    } else if (!ok && _controller.errorMessage != null) {
      _showSnack(_controller.errorMessage!);
    }
  }

  Future<void> _syncWahoo() async {
    final range = await showSyncDateRangeSheet(
      context,
      title: 'Sync Wahoo Activities',
      subtitle: 'Choose the inclusive date window to import from Wahoo Cloud.',
    );
    if (range == null || !mounted) return;
    final ok = await _controller.syncWahooActivities(
      startDate: range.start,
      endDate: range.end,
    );
    _showFeedback(ok);
  }

  Future<void> _configureStrava(int clientId, String clientSecret) async {
    final stepUp = await _promptStepUp(
      'Save Strava Credentials',
      'Verify your identity before storing Strava API credentials.',
    );
    if (stepUp == null || !mounted) return;
    final ok = await _controller.saveStravaClient(
      clientId: clientId,
      clientSecret: clientSecret,
      stepUp: stepUp,
    );
    _showFeedback(ok);
  }

  Future<void> _syncStravaActivities() async {
    final range = await showSyncDateRangeSheet(
      context,
      title: 'Sync Strava Activities',
      subtitle: 'Choose the inclusive date window to import from Strava.',
    );
    if (range == null || !mounted) return;
    final ok = await _controller.syncStravaActivities(
      startDate: range.start,
      endDate: range.end,
    );
    _showFeedback(ok);
  }

  Future<void> _disconnectStrava() async {
    final stepUp = await _promptStepUp(
      'Disconnect Strava',
      'Disconnecting Strava revokes access and removes Strava-imported data.',
    );
    if (stepUp == null || !mounted) return;
    final ok = await _controller.unlinkStrava(stepUp);
    _showFeedback(ok);
  }

  Future<void> _syncGarminActivities() async {
    final range = await showSyncDateRangeSheet(
      context,
      title: 'Sync Garmin Activities',
      subtitle: 'Choose the inclusive date window to import from Garmin Connect.',
    );
    if (range == null || !mounted) return;
    final ok = await _controller.syncGarminActivities(
      startDate: range.start,
      endDate: range.end,
    );
    _showFeedback(ok);
  }

  Future<void> _syncGarminHealth() async {
    final range = await showSyncDateRangeSheet(
      context,
      title: 'Sync Garmin Health Data',
      subtitle: 'Select up to 31 days of health metrics to sync.',
      maxDays: IntegrationsService.maxGarminHealthDays,
    );
    if (range == null || !mounted) return;
    final ok = await _controller.syncGarminHealth(
      startDate: range.start,
      endDate: range.end,
    );
    _showFeedback(ok);
  }

  Future<void> _disconnectGarmin() async {
    final stepUp = await _promptStepUp(
      'Disconnect Garmin Connect',
      'Verify your identity to unlink your Garmin Connect account.',
    );
    if (stepUp == null || !mounted) return;
    final ok = await _controller.unlinkGarmin(stepUp);
    _showFeedback(ok);
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Connected Services',
      actions: [
        IconButton(
          tooltip: 'Refresh Now',
          icon: const Icon(Icons.sync_rounded),
          onPressed: _controller.isBusy
              ? null
              : () async {
                  final ok = await _controller.refreshActivities();
                  _showFeedback(ok);
                },
        ),
      ],
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.isLoading &&
              !_controller.wahooStatus.linked &&
              !_controller.overview.isStravaLinked &&
              !_controller.overview.isGarminLinked) {
            return const Center(child: AdaptiveLoadingIndicator());
          }
          return RefreshIndicator(
            onRefresh: _controller.load,
            child: ListView(
              padding: readableContentPadding(context),
              children: [
                _buildRefreshCard(context),
                const SizedBox(height: UIConstants.paddingStandard),
                if (_controller.activeJob != null) ...[
                  _buildActiveJobBanner(context, _controller.activeJob!),
                  const SizedBox(height: UIConstants.paddingStandard),
                ],
                if (_controller.errorMessage != null) ...[
                  _buildMessageBanner(
                    context,
                    _controller.errorMessage!,
                    isError: true,
                  ),
                  const SizedBox(height: UIConstants.paddingStandard),
                ],
                WahooIntegrationCard(
                  status: _controller.wahooStatus,
                  isBusy: _controller.isBusy,
                  onConfigureClient: (id, secret) async {
                    final ok = await _controller.saveWahooClient(
                      clientId: id,
                      clientSecret: secret,
                    );
                    _showFeedback(ok);
                  },
                  onConnect: () async {
                    final ok = await _controller.startWahooConnect();
                    _showFeedback(ok);
                  },
                  onSyncActivities: _syncWahoo,
                  onDisconnect: () async {
                    final ok = await _controller.unlinkWahoo();
                    _showFeedback(ok);
                  },
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                StravaIntegrationCard(
                  overview: _controller.overview,
                  isBusy: _controller.isBusy,
                  initialClientId: _controller.lastStravaClientId,
                  onConfigureClient: _configureStrava,
                  onConnect: (clientId) async {
                    final ok = await _controller.startStravaConnect(
                      clientId: clientId,
                    );
                    _showFeedback(ok);
                  },
                  onSyncActivities: _syncStravaActivities,
                  onSyncGear: () async {
                    final ok = await _controller.syncStravaGear();
                    _showFeedback(ok);
                  },
                  onDisconnect: _disconnectStrava,
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                GarminIntegrationCard(
                  isLinked: _controller.overview.isGarminLinked,
                  isBusy: _controller.isBusy,
                  isMfaRequired: _controller.isGarminMfaRequired,
                  onSignIn: (user, pwd, isCn) async {
                    final ok = await _controller.linkGarmin(
                      username: user,
                      password: pwd,
                      isCn: isCn,
                    );
                    _showFeedback(ok);
                  },
                  onEnterMfa: _promptGarminMfa,
                  onSyncActivities: _syncGarminActivities,
                  onSyncGear: () async {
                    final ok = await _controller.syncGarminGear();
                    _showFeedback(ok);
                  },
                  onSyncHealth: _syncGarminHealth,
                  onDisconnect: _disconnectGarmin,
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                _buildImmichCard(context),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRefreshCard(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.cloud_sync_outlined),
        title: const Text('Sync Recent Activities'),
        subtitle: const Text('Pull the last 24 hours from all linked services'),
        trailing: FilledButton.tonal(
          onPressed: _controller.isBusy
              ? null
              : () async {
                  final ok = await _controller.refreshActivities();
                  _showFeedback(ok);
                },
          child: const Text('Refresh Now'),
        ),
      ),
    );
  }

  Widget _buildActiveJobBanner(
    BuildContext context,
    IntegrationJobStatus job,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = job.isFailed
        ? colors.errorContainer
        : (job.isSucceeded
              ? colors.primaryContainer
              : colors.secondaryContainer);
    final fg = job.isFailed
        ? colors.onErrorContainer
        : (job.isSucceeded
              ? colors.onPrimaryContainer
              : colors.onSecondaryContainer);
    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingMedium),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          if (job.isActive)
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            )
          else
            Icon(
              job.isFailed
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              color: fg,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${job.kindLabel}: ${job.status}'
              '${job.errorCode != null ? ' (${job.errorCode})' : ''}',
              style: theme.textTheme.bodyMedium?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBanner(
    BuildContext context,
    String message, {
    required bool isError,
  }) {
    final colors = Theme.of(context).colorScheme;
    final bg = isError ? colors.errorContainer : colors.primaryContainer;
    final fg = isError ? colors.onErrorContainer : colors.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingMedium),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            color: fg,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: fg)),
          ),
        ],
      ),
    );
  }

  Widget _buildImmichCard(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.photo_library_outlined),
        title: const Text('Immich Photos'),
        subtitle: const Text(
          'Automatically match activity photos from your Immich server',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: widget.onOpenImmich,
      ),
    );
  }
}

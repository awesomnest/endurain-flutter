import 'dart:async';

import 'package:endurain/app/app_services.dart';
import 'package:endurain/app/measurement_system_scope.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/features/feed/screens/immich_settings_screen.dart';
import 'package:endurain/features/feed/screens/server_activity_detail_screen.dart';
import 'package:endurain/features/goals/screens/goals_screen.dart';
import 'package:endurain/features/import/screens/bulk_import_screen.dart';
import 'package:endurain/features/integrations/screens/integrations_screen.dart';
import 'package:endurain/features/notifications/screens/notifications_screen.dart';
import 'package:endurain/features/profile/screens/profile_settings_screen.dart';
import 'package:endurain/features/security/screens/security_settings_screen.dart';
import 'package:endurain/features/summary/screens/summary_screen.dart';
import 'package:endurain/features/wellness/screens/wellness_screen.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Screen builders for Goals, Summary, Notifications, Profile, Security,
/// Bulk Imports, Connected Services, and Health & Wellness.
///
/// Extracted from `AppScreens` so every composition-root file remains compact
/// and well under the 500-line architecture limit.
class AccountScreens {
  const AccountScreens(this._services);

  final AppServices _services;

  MeasurementSystem _measurementSystem(BuildContext context) {
    return MeasurementSystemScope.of(
      context,
      View.of(context).platformDispatcher.locale,
      listen: false,
    );
  }

  /// Launches `<serverOrigin>/settings/security` in the external browser for
  /// passwordless SSO step-up fallbacks.
  void openWebSecurity() {
    unawaited(_launchWebSecurity());
  }

  Future<void> _launchWebSecurity() async {
    try {
      final origin = await _services.auth.session.getAuthenticatedOrigin();
      final trimmed = origin?.trim().replaceFirst(RegExp(r'/+$'), '');
      if (trimmed == null || trimmed.isEmpty) {
        return;
      }
      await _services.infra.urlLauncher.launchExternalApplication(
        Uri.parse('$trimmed/settings/security'),
      );
    } catch (_) {
      // Best-effort browser fallback.
    }
  }

  /// Opens a server activity detail screen by its UUID (used from Summary
  /// calendar day lists and Notification deep-links).
  void openActivityById(BuildContext context, String activityId) {
    final system = _measurementSystem(context);
    unawaited(
      adaptivePush<void>(
        context,
        (_) => ServerActivityDetailScreen(
          createController: () =>
              _services.feed.createDetailController(activityId),
          createEditController: _services.feed.createEditController,
          analyticsService: _services.analytics.service,
          mapSettingsRepository: _services.createMapSettingsRepository(),
          urlLauncher: _services.infra.urlLauncher,
          measurementSystem: system,
        ),
      ),
    );
  }

  Widget goals(BuildContext context) {
    return GoalsScreen(
      createController: _services.account.createGoalsController,
      isImperial: _measurementSystem(context) == MeasurementSystem.imperial,
    );
  }

  Widget summary(BuildContext context) {
    return SummaryScreen(
      createController: _services.account.createSummaryController,
      isImperial: _measurementSystem(context) == MeasurementSystem.imperial,
      onOpenActivity: (activityId) => openActivityById(context, activityId),
      onOpenGoals: () => adaptivePush<void>(context, goals),
    );
  }

  Widget notifications(BuildContext context) {
    return NotificationsScreen(
      createController: _services.account.createNotificationsController,
      onOpenActivity: (activityId) => openActivityById(context, activityId),
      onOpenIntegrations: () => adaptivePush<void>(context, integrations),
      onOpenSecurity: () => adaptivePush<void>(context, security),
    );
  }

  Widget profile(BuildContext context) {
    return ProfileSettingsScreen(
      createController: _services.account.createProfileController,
      onPickAvatarFile: _services.feed.pickSingleImagePath,
      onOpenWebSecurity: openWebSecurity,
    );
  }

  Widget security(BuildContext context) {
    return SecuritySettingsScreen(
      createController: _services.account.createSecurityController,
      urlLauncher: _services.infra.urlLauncher,
      onOpenWebSecurity: openWebSecurity,
    );
  }

  Widget bulkImport(BuildContext context) {
    return BulkImportScreen(
      createController: _services.account.createBulkImportController,
    );
  }

  Widget integrations(BuildContext context) {
    return IntegrationsScreen(
      createController: _services.account.createIntegrationsController,
      onOpenImmich: () => adaptivePush<void>(
        context,
        (_) => ImmichSettingsScreen(
          createController: _services.feed.createImmichSettingsController,
        ),
      ),
      onOpenWebSecurity: openWebSecurity,
    );
  }

  Widget wellness(BuildContext context) {
    return WellnessScreen(
      isImperial: _measurementSystem(context) == MeasurementSystem.imperial,
      createController: () => _services.account.createWellnessController(
        onSyncWatch: () async {
          await _services.watch.companion.syncPendingSessions();
        },
      ),
    );
  }
}

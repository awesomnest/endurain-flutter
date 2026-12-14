import 'package:endurain/app/app_infrastructure.dart';
import 'package:endurain/app/modules/auth_module.dart';
import 'package:endurain/features/goals/controllers/goals_controller.dart';
import 'package:endurain/features/goals/services/goals_service.dart';
import 'package:endurain/features/import/controllers/bulk_import_controller.dart';
import 'package:endurain/features/import/services/bulk_import_service.dart';
import 'package:endurain/features/import/services/document_picker_service.dart';
import 'package:endurain/features/integrations/controllers/integrations_controller.dart';
import 'package:endurain/features/integrations/services/integrations_service.dart';
import 'package:endurain/features/notifications/controllers/notifications_controller.dart';
import 'package:endurain/features/notifications/services/notifications_service.dart';
import 'package:endurain/features/profile/controllers/profile_controller.dart';
import 'package:endurain/features/profile/services/profile_service.dart';
import 'package:endurain/features/security/controllers/security_controller.dart';
import 'package:endurain/features/security/services/security_service.dart';
import 'package:endurain/features/summary/controllers/summary_controller.dart';
import 'package:endurain/features/summary/services/summary_service.dart';
import 'package:endurain/features/wellness/controllers/wellness_controller.dart';
import 'package:endurain/features/wellness/services/wellness_service.dart';

/// Wires the Account, Training Summary, Goals, Notifications, Profile,
/// Security, Bulk Import, Connected Services, and Health & Wellness features
/// against the shared authenticated API client.
class AccountModule {
  AccountModule({
    required AppInfrastructure infra,
    required AuthModule auth,
    DocumentPickerAdapter? documentPicker,
  }) : _infra = infra,
       _auth = auth,
       _documentPicker = documentPicker ?? const DocumentPickerService();

  final AppInfrastructure _infra;
  final AuthModule _auth;
  final DocumentPickerAdapter _documentPicker;

  late final GoalsService goalsService = GoalsService(
    apiClient: _auth.apiClient,
    endpoints: _infra.endpoints,
  );

  late final SummaryService summaryService = SummaryService(
    apiClient: _auth.apiClient,
    endpoints: _infra.endpoints,
  );

  late final NotificationsService notificationsService = NotificationsService(
    apiClient: _auth.apiClient,
    endpoints: _infra.endpoints,
  );

  late final ProfileService profileService = ProfileService(
    apiClient: _auth.apiClient,
    readServerOrigin: _auth.session.getAuthenticatedOrigin,
    endpoints: _infra.endpoints,
  );

  late final SecurityService securityService = SecurityService(
    apiClient: _auth.apiClient,
    endpoints: _infra.endpoints,
  );

  late final BulkImportService bulkImportService = BulkImportService(
    apiClient: _auth.apiClient,
    endpoints: _infra.endpoints,
  );

  late final IntegrationsService integrationsService = IntegrationsService(
    apiClient: _auth.apiClient,
    endpoints: _infra.endpoints,
    readServerOrigin: _auth.session.getAuthenticatedOrigin,
  );

  late final WellnessService wellnessService = WellnessService(
    apiClient: _auth.apiClient,
    endpoints: _infra.endpoints,
  );

  GoalsController createGoalsController() {
    return GoalsController(service: goalsService);
  }

  SummaryController createSummaryController() {
    return SummaryController(service: summaryService);
  }

  NotificationsController createNotificationsController() {
    return NotificationsController(service: notificationsService);
  }

  ProfileController createProfileController() {
    return ProfileController(service: profileService);
  }

  SecurityController createSecurityController() {
    return SecurityController(service: securityService);
  }

  BulkImportController createBulkImportController() {
    return BulkImportController(
      service: bulkImportService,
      documentPicker: _documentPicker,
    );
  }

  IntegrationsController createIntegrationsController() {
    return IntegrationsController(
      service: integrationsService,
      appLinks: _infra.appLinks,
      urlLauncher: _infra.urlLauncher,
    );
  }

  WellnessController createWellnessController({
    Future<void> Function()? onSyncWatch,
  }) {
    return WellnessController(
      service: wellnessService,
      onSyncWatch: onSyncWatch,
    );
  }

  /// Best-effort unread notifications count used by the Feed header bell badge.
  Future<int> loadUnreadNotificationsCount() async {
    try {
      return await notificationsService.getUnreadCount();
    } catch (_) {
      return 0;
    }
  }
}

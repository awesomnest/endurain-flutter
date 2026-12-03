import 'package:endurain/app/app_infrastructure.dart';
import 'package:endurain/app/modules/auth_module.dart';
import 'package:endurain/features/analytics/controllers/analytics_controller.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';

/// Wires the Mobile Analytics feature: the authenticated [AnalyticsService]
/// client and the route-owned [AnalyticsController] factory.
///
/// Depends on [AppInfrastructure] (for runtime API configuration) and
/// [AuthModule] (for the authenticated API client).
class AnalyticsModule {
  AnalyticsModule({required AppInfrastructure infra, required AuthModule auth})
    : _infra = infra,
      _auth = auth;

  final AppInfrastructure _infra;
  final AuthModule _auth;

  /// Authenticated client for `/api/v1/analytics/*` endpoints.
  late final AnalyticsService service = AnalyticsService(
    apiClient: _auth.apiClient,
    config: _infra.config,
  );

  /// Creates a route-owned [AnalyticsController] for the Analytics screen.
  AnalyticsController createController({int? initialYear}) {
    return AnalyticsController(service: service, initialYear: initialYear);
  }
}

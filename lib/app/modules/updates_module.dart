import 'package:endurain/app/app_infrastructure.dart';
import 'package:endurain/features/updates/controllers/app_update_controller.dart';
import 'package:endurain/features/updates/repositories/app_update_preferences_repository.dart';
import 'package:endurain/features/updates/services/android_apk_installer.dart';
import 'package:endurain/features/updates/services/github_release_service.dart';

/// Wires the in-app GitHub Releases updater feature.
class UpdatesModule {
  UpdatesModule({required AppInfrastructure infra}) : _infra = infra;

  final AppInfrastructure _infra;

  late final GitHubReleaseService _releaseService = GitHubReleaseService();

  late final ApkInstallerAdapter _installer = MethodChannelApkInstaller();

  late final AppUpdatePreferencesRepository _preferences =
      AppUpdatePreferencesRepository(preferences: _infra.preferences);

  /// App-lifetime update controller shared between the home update banner and
  /// the App Updates settings screen. Consumers obtain it from the app scope
  /// and must NOT dispose it.
  late final AppUpdateController controller = AppUpdateController(
    releaseService: _releaseService,
    installer: _installer,
    preferences: _preferences,
    packageInfo: _infra.packageInfo,
  );
}

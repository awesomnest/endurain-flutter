import 'package:endurain/app/app_infrastructure.dart';
import 'package:endurain/features/updates/controllers/app_update_controller.dart';
import 'package:endurain/features/updates/controllers/watch_apk_update_controller.dart';
import 'package:endurain/features/updates/repositories/app_update_preferences_repository.dart';
import 'package:endurain/features/updates/services/android_apk_installer.dart';
import 'package:endurain/features/updates/services/github_release_service.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:flutter/foundation.dart';

/// Wires the in-app GitHub Releases updater feature for phone and Wear OS.
class UpdatesModule {
  UpdatesModule({
    required AppInfrastructure infra,
    required WatchTransportAdapter watchTransport,
  }) : _infra = infra,
       _watchTransport = watchTransport;

  final AppInfrastructure _infra;
  final WatchTransportAdapter _watchTransport;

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

  /// App-lifetime companion Wear OS Bluetooth OTA update controller. Consumers
  /// obtain it from the app scope and must NOT dispose it.
  late final WatchApkUpdateController watchController =
      WatchApkUpdateController(
        releaseService: _releaseService,
        watchTransport: _watchTransport,
        readLatestRelease: () => controller.latestRelease,
        readPhoneVersionLabel: () => controller.currentVersionLabel,
        ensureReleaseLoaded: () async {
          await controller.checkNow();
          return controller.latestRelease;
        },
        releaseListenable: controller,
      );

  /// Combined listenable firing when either phone or paired watch update status
  /// changes.
  late final Listenable badgeListenable = Listenable.merge([
    controller,
    watchController,
  ]);

  /// Whether either the phone app or the paired Wear OS watch has an update
  /// available.
  bool get hasAnyUpdateBadge =>
      controller.hasUpdateBadge || watchController.hasWatchUpdateBadge;
}

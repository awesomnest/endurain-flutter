import 'dart:async';

import 'package:endurain/core/services/platform/package_info_service.dart';
import 'package:endurain/core/theme/app_theme.dart';
import 'package:endurain/features/updates/controllers/app_update_controller.dart';
import 'package:endurain/features/updates/controllers/watch_apk_update_controller.dart';
import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:endurain/features/updates/repositories/app_update_preferences_repository.dart';
import 'package:endurain/features/updates/screens/app_updates_screen.dart';
import 'package:endurain/features/updates/services/android_apk_installer.dart';
import 'package:endurain/features/updates/services/github_release_service.dart';
import 'package:endurain/features/updates/widgets/update_available_banner.dart';
import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_fit_handoff.dart';
import 'package:endurain/features/watch/models/watch_health_handoff.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_session_handoff.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../helpers/fake_preferences_store.dart';
import '../../helpers/fake_url_launcher_service.dart';
import '../../helpers/widget_test_app.dart';

class _FakePackageInfoService extends PackageInfoService {
  const _FakePackageInfoService({
    this.version = '0.12.4',
    this.buildNumber = '27',
  });

  final String version;
  final String buildNumber;

  @override
  Future<PackageInfo> fromPlatform() async {
    return PackageInfo(
      appName: 'tadej',
      packageName: 'com.endurain.endurain',
      version: version,
      buildNumber: buildNumber,
    );
  }
}

class _FakeGitHubReleaseService extends GitHubReleaseService {
  _FakeGitHubReleaseService({required this.release});

  AppReleaseInfo release;
  Completer<String>? pendingDownload;

  @override
  Future<AppReleaseInfo> fetchLatestRelease() async => release;

  @override
  Future<String> downloadApk(
    AppReleaseInfo release, {
    required void Function(double progress) onProgress,
  }) async {
    onProgress(0.45);
    if (pendingDownload != null) {
      return pendingDownload!.future;
    }
    onProgress(1.0);
    return '/tmp/updates/tadej-${release.tagName}.apk';
  }

  @override
  Future<String> downloadWearApk(
    AppReleaseInfo release, {
    required void Function(double progress) onProgress,
  }) async {
    onProgress(0.5);
    onProgress(1.0);
    return '/tmp/updates/tadej-wear-${release.tagName}.apk';
  }
}

class _FakeWatchTransport implements WatchTransportAdapter {
  WatchLinkStatus status = WatchLinkStatus.connected;
  WatchDeviceInfo? info;
  final List<String> pushedApkPaths = <String>[];
  final controller = StreamController<WatchTransportEvent>.broadcast();

  @override
  Stream<WatchTransportEvent> get events => controller.stream;

  @override
  Future<WatchLinkStatus> linkStatus() async => status;

  @override
  Future<WatchDeviceInfo?> watchInfo() async => info;

  @override
  Future<void> pushWearApk(String filePath) async {
    pushedApkPaths.add(filePath);
  }

  @override
  Future<List<WatchSessionHandoff>> drainPendingHandoffs() async => const [];

  @override
  Future<void> acknowledgeHandoff(String sessionId) async {}

  @override
  Future<List<WatchFitHandoff>> drainPendingFitHandoffs() async => const [];

  @override
  Future<void> acknowledgeFitHandoff(String sessionId) async {}

  @override
  Future<List<WatchHealthHandoff>> drainPendingHealthHandoffs() async =>
      const [];

  @override
  Future<void> acknowledgeHealthHandoff(String dayKey) async {}

  @override
  Future<void> publishSettings(WatchSettings settings) async {}

  @override
  Future<void> pushRoute({
    required String id,
    required String name,
    required String pointsJson,
  }) async {}

  @override
  Future<void> deleteRoute(String id) async {}

  @override
  Future<void> dispose() async {
    await controller.close();
  }
}

class _FakeApkInstaller implements ApkInstallerAdapter {
  _FakeApkInstaller({this.canInstall = true});

  @override
  bool get isSupported => true;

  bool canInstall;
  int openSettingsCalls = 0;
  final List<String> installedPaths = [];

  @override
  Future<bool> canInstallPackages() async => canInstall;

  @override
  Future<void> openInstallPermissionSettings() async {
    openSettingsCalls++;
  }

  @override
  Future<void> installApk(String filePath) async {
    installedPaths.add(filePath);
  }
}

const _sampleRelease = AppReleaseInfo(
  tagName: 'v0.13.0+28',
  title: 'tadej 0.13.0',
  releaseNotes: '- Added in-app GitHub self-updater\n- Polished dark mode',
  htmlUrl:
      'https://github.com/awesomnest/endurain-flutter/releases/tag/v0.13.0+28',
  phoneApkUrl: 'https://example.com/app-release.apk',
  phoneApkSizeBytes: 20 * 1024 * 1024,
  wearApkUrl: 'https://example.com/wear-release.apk',
);

void main() {
  group('UpdateAvailableBanner', () {
    testWidgets(
      'renders available update, supports dismiss, and shows download progress',
      (tester) async {
        final releaseService = _FakeGitHubReleaseService(
          release: _sampleRelease,
        );
        final installer = _FakeApkInstaller(canInstall: false);
        final controller = AppUpdateController(
          releaseService: releaseService,
          installer: installer,
          preferences: AppUpdatePreferencesRepository(
            preferences: FakePreferencesStore(),
          ),
          packageInfo: const _FakePackageInfoService(),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: UpdateAvailableBanner(controller: controller)),
          ),
        );

        // Hidden before an update is found.
        expect(find.textContaining('Update available'), findsNothing);

        await controller.checkNow();
        await tester.pumpAndSettle();

        expect(find.text('Update available (v0.13.0+28)'), findsOneWidget);
        expect(find.text('Update'), findsOneWidget);
        expect(find.text('Later'), findsOneWidget);

        // Start a paused download to inspect the progress bar.
        releaseService.pendingDownload = Completer<String>();
        await tester.tap(find.text('Update'));
        await tester.pump();

        expect(find.text('Downloading v0.13.0+28…'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);

        // Finish download with install permission disabled -> permissionRequired.
        releaseService.pendingDownload!.complete('/tmp/updates/tadej.apk');
        await tester.pumpAndSettle();

        expect(find.text('Grant Permission'), findsOneWidget);
        expect(find.text('Install'), findsOneWidget);

        await tester.tap(find.text('Grant Permission'));
        await tester.pumpAndSettle();
        expect(installer.openSettingsCalls, 1);

        installer.canInstall = true;
        await tester.tap(find.text('Install'));
        await tester.pumpAndSettle();
        expect(installer.installedPaths, ['/tmp/updates/tadej.apk']);
      },
    );

    testWidgets('tapping Later dismisses the banner', (tester) async {
      final controller = AppUpdateController(
        releaseService: _FakeGitHubReleaseService(release: _sampleRelease),
        installer: _FakeApkInstaller(),
        preferences: AppUpdatePreferencesRepository(
          preferences: FakePreferencesStore(),
        ),
        packageInfo: const _FakePackageInfoService(),
      );
      addTearDown(controller.dispose);

      await controller.checkNow();

      await tester.pumpWidget(
        TestScaffoldApp(child: UpdateAvailableBanner(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Update available (v0.13.0+28)'), findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();

      expect(find.text('Update available (v0.13.0+28)'), findsNothing);
    });

    testWidgets(
      'shows watch-only update prompt when phone is already up to date but paired watch is outdated',
      (tester) async {
        final releaseService = _FakeGitHubReleaseService(
          release: _sampleRelease,
        );
        final watchTransport = _FakeWatchTransport()
          ..info = const WatchDeviceInfo(
            versionName: '0.12.4',
            versionCode: 1000027,
            canInstallPackages: true,
            installState: WatchInstallState.idle,
          );
        addTearDown(watchTransport.dispose);

        final controller = AppUpdateController(
          releaseService: releaseService,
          installer: _FakeApkInstaller(),
          preferences: AppUpdatePreferencesRepository(
            preferences: FakePreferencesStore(),
          ),
          packageInfo: const _FakePackageInfoService(
            version: '0.13.0',
            buildNumber: '28',
          ),
        );
        addTearDown(controller.dispose);

        final watchController = WatchApkUpdateController(
          releaseService: releaseService,
          watchTransport: watchTransport,
          readLatestRelease: () => controller.latestRelease,
          readPhoneVersionLabel: () => controller.currentVersionLabel,
          releaseListenable: controller,
          isAndroidOverride: true,
        );
        addTearDown(watchController.dispose);

        await controller.loadInstalledVersion();
        await watchController.load();

        var openedUpdates = false;
        await tester.pumpWidget(
          TestScaffoldApp(
            child: UpdateAvailableBanner(
              controller: controller,
              watchController: watchController,
              onOpenUpdates: () => openedUpdates = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Watch update available (0.13.0+28)'), findsOneWidget);
        expect(find.textContaining('0.12.4+27'), findsOneWidget);
        await tester.tap(find.text('Update Watch'));
        await tester.pumpAndSettle();
        expect(openedUpdates, isTrue);
      },
    );
  });

  group('AppUpdatesScreen', () {
    testWidgets(
      'displays installed version, checks for updates, shows release notes and Wear OS APK card',
      (tester) async {
        final releaseService = _FakeGitHubReleaseService(
          release: _sampleRelease,
        );
        final installer = _FakeApkInstaller(canInstall: false);
        final urlLauncher = FakeUrlLauncherService(launched: true);
        final controller = AppUpdateController(
          releaseService: releaseService,
          installer: installer,
          preferences: AppUpdatePreferencesRepository(
            preferences: FakePreferencesStore(),
          ),
          packageInfo: const _FakePackageInfoService(),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          TestMaterialApp(
            child: AppUpdatesScreen(
              controller: controller,
              urlLauncher: urlLauncher,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('App Updates'), findsOneWidget);
        expect(find.text('0.12.4+27'), findsOneWidget);
        expect(find.text('Check for Updates'), findsOneWidget);

        await tester.tap(find.text('Check for Updates'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Version v0.13.0+28 is available'),
          findsOneWidget,
        );
        expect(find.text('Download & Install Update'), findsOneWidget);
        expect(find.text('Release Notes'), findsOneWidget);
        expect(
          find.textContaining('Added in-app GitHub self-updater'),
          findsOneWidget,
        );
        // Scroll to and tap Download Wear APK.
        await tester.scrollUntilVisible(
          find.text('Download Wear APK'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Download Wear APK'));
        await tester.pumpAndSettle();
        expect(find.text('Wear OS Update Available'), findsOneWidget);
        expect(find.text('Download Wear APK'), findsOneWidget);
        await tester.tap(find.text('Download Wear APK'));
        await tester.pumpAndSettle();

        expect(urlLauncher.launchedUris, [
          Uri.parse('https://example.com/wear-release.apk'),
        ]);

        // Scroll back up and trigger Download & Install Update -> permissionRequired.
        await tester.scrollUntilVisible(
          find.text('Download & Install Update'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Download & Install Update'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Download & Install Update'));
        await tester.pumpAndSettle();

        expect(find.text('Allow Installs in Settings'), findsOneWidget);
        expect(find.text('Install Downloaded Update'), findsOneWidget);

        await tester.tap(find.text('Allow Installs in Settings'));
        await tester.pumpAndSettle();
        expect(installer.openSettingsCalls, 1);

        installer.canInstall = true;
        await tester.tap(find.text('Install Downloaded Update'));
        await tester.pumpAndSettle();
        expect(installer.installedPaths, ['/tmp/updates/tadej-v0.13.0+28.apk']);
      },
    );

    testWidgets(
      'pushes Wear OS APK over Bluetooth and copies one-time ADB command when permission is missing',
      (tester) async {
        String? clipboardText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              final map = call.arguments as Map<Object?, Object?>;
              clipboardText = map['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final releaseService = _FakeGitHubReleaseService(
          release: _sampleRelease,
        );
        final watchTransport = _FakeWatchTransport()
          ..info = const WatchDeviceInfo(
            versionName: '0.12.4',
            versionCode: 1000027,
            canInstallPackages: false,
            installState: WatchInstallState.idle,
          );
        addTearDown(watchTransport.dispose);

        final controller = AppUpdateController(
          releaseService: releaseService,
          installer: _FakeApkInstaller(),
          preferences: AppUpdatePreferencesRepository(
            preferences: FakePreferencesStore(),
          ),
          packageInfo: const _FakePackageInfoService(
            version: '0.13.0',
            buildNumber: '28',
          ),
        );
        addTearDown(controller.dispose);

        final watchController = WatchApkUpdateController(
          releaseService: releaseService,
          watchTransport: watchTransport,
          readLatestRelease: () => controller.latestRelease,
          readPhoneVersionLabel: () => controller.currentVersionLabel,
          ensureReleaseLoaded: () async {
            await controller.checkNow();
            return controller.latestRelease;
          },
          releaseListenable: controller,
          isAndroidOverride: true,
        );
        addTearDown(watchController.dispose);

        await tester.pumpWidget(
          TestMaterialApp(
            child: AppUpdatesScreen(
              controller: controller,
              watchController: watchController,
              urlLauncher: FakeUrlLauncherService(launched: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Wear OS Watch Update Available'), findsOneWidget);
        expect(find.text('Watch Version: 0.12.4+27'), findsOneWidget);
        expect(find.text('One-Time Wear OS Permission'), findsOneWidget);

        final copyButton = find.byKey(
          const ValueKey<String>('wear-ota-copy-adb-button'),
        );
        await tester.ensureVisible(copyButton);
        await tester.pumpAndSettle();
        await tester.tap(copyButton);
        await tester.pumpAndSettle();

        expect(clipboardText, WatchApkUpdateController.adbGrantCommand);
        expect(find.text('Copied ADB Command'), findsOneWidget);

        // Grant watch install permission and tap Update Watch over Bluetooth.
        watchTransport.info = const WatchDeviceInfo(
          versionName: '0.12.4',
          versionCode: 1000027,
          canInstallPackages: true,
          installState: WatchInstallState.idle,
        );
        final pushButton = find.byKey(
          const ValueKey<String>('wear-ota-push-button'),
        );
        await tester.ensureVisible(pushButton);
        await tester.pumpAndSettle();
        await tester.tap(pushButton);
        await tester.pumpAndSettle();

        expect(watchTransport.pushedApkPaths, [
          '/tmp/updates/tadej-wear-v0.13.0+28.apk',
        ]);
        expect(
          find.textContaining('Package transferred to watch'),
          findsOneWidget,
        );
      },
    );
  });
}

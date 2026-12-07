import 'dart:io';

import 'package:endurain/core/services/platform/package_info_service.dart';
import 'package:endurain/features/updates/controllers/app_update_controller.dart';
import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:endurain/features/updates/repositories/app_update_preferences_repository.dart';
import 'package:endurain/features/updates/services/android_apk_installer.dart';
import 'package:endurain/features/updates/services/github_release_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../helpers/fake_preferences_store.dart';

class _FakePackageInfoService extends PackageInfoService {
  const _FakePackageInfoService();

  @override
  Future<PackageInfo> fromPlatform() async {
    return PackageInfo(
      appName: 'tadej',
      packageName: 'com.endurain.endurain',
      version: '0.12.4',
      buildNumber: '27',
    );
  }
}

class _FakeGitHubReleaseService extends GitHubReleaseService {
  _FakeGitHubReleaseService({this.releaseToReturn, this.fetchError});

  AppReleaseInfo? releaseToReturn;
  Exception? fetchError;
  Exception? downloadError;
  final String downloadedPath = '/tmp/updates/tadej-v0.13.0_28.apk';
  int fetchCount = 0;
  int downloadCount = 0;

  @override
  Future<AppReleaseInfo> fetchLatestRelease() async {
    fetchCount++;
    if (fetchError != null) {
      throw fetchError!;
    }
    return releaseToReturn!;
  }

  @override
  Future<String> downloadApk(
    AppReleaseInfo release, {
    required void Function(double progress) onProgress,
  }) async {
    downloadCount++;
    onProgress(0.5);
    if (downloadError != null) {
      throw downloadError!;
    }
    onProgress(1.0);
    return downloadedPath;
  }
}

class _FakeApkInstaller implements ApkInstallerAdapter {
  _FakeApkInstaller({this.isSupported = true, this.canInstall = true});

  @override
  final bool isSupported;

  bool canInstall;
  int openSettingsCount = 0;
  final List<String> installedPaths = [];

  @override
  Future<bool> canInstallPackages() async => canInstall;

  @override
  Future<void> openInstallPermissionSettings() async {
    openSettingsCount++;
  }

  @override
  Future<void> installApk(String filePath) async {
    installedPaths.add(filePath);
  }
}

const _newerRelease = AppReleaseInfo(
  tagName: 'v0.13.0+28',
  title: 'tadej 0.13.0',
  releaseNotes: '- Improved updater',
  htmlUrl:
      'https://github.com/awesomnest/endurain-flutter/releases/tag/v0.13.0+28',
  phoneApkUrl: 'https://example.com/app-release.apk',
  phoneApkSizeBytes: 24 * 1024 * 1024,
  wearApkUrl: 'https://example.com/wear-release.apk',
);

const _sameRelease = AppReleaseInfo(
  tagName: 'v0.12.4+27',
  title: 'tadej 0.12.4',
  releaseNotes: '',
  htmlUrl:
      'https://github.com/awesomnest/endurain-flutter/releases/tag/v0.12.4+27',
  phoneApkUrl: 'https://example.com/app-release.apk',
);

void main() {
  group('AppUpdateController', () {
    test(
      'throttles background checks and stays silent on network error',
      () async {
        var now = DateTime.utc(2026, 12, 7, 10);
        final prefsStore = FakePreferencesStore();
        final releaseService = _FakeGitHubReleaseService(
          fetchError: const SocketException('offline'),
        );
        final installer = _FakeApkInstaller();

        final controller = AppUpdateController(
          releaseService: releaseService,
          installer: installer,
          preferences: AppUpdatePreferencesRepository(preferences: prefsStore),
          packageInfo: const _FakePackageInfoService(),
          now: () => now,
        );
        addTearDown(controller.dispose);

        // Network failure during background check must not surface an error state.
        await controller.checkInBackgroundIfDue();
        expect(releaseService.fetchCount, 1);
        expect(controller.status, AppUpdateStatus.idle);
        expect(controller.errorMessage, isNull);

        // Next background check succeeds because failure did not record timestamp.
        releaseService.fetchError = null;
        releaseService.releaseToReturn = _newerRelease;
        await controller.checkInBackgroundIfDue();
        expect(releaseService.fetchCount, 2);
        expect(controller.status, AppUpdateStatus.available);
        expect(controller.hasUpdateBadge, isTrue);
        expect(controller.shouldShowBanner, isTrue);
        expect(controller.currentVersionLabel, '0.12.4+27');

        // Within the 6-hour throttle window, background check is skipped.
        now = now.add(const Duration(hours: 2));
        await controller.checkInBackgroundIfDue();
        expect(releaseService.fetchCount, 2);

        // Past the 6-hour throttle window, background check runs again.
        now = now.add(const Duration(hours: 5));
        releaseService.releaseToReturn = _sameRelease;
        await controller.checkInBackgroundIfDue();
        expect(releaseService.fetchCount, 3);
        expect(controller.status, AppUpdateStatus.upToDate);
        expect(controller.hasUpdateBadge, isFalse);
        expect(controller.shouldShowBanner, isFalse);
      },
    );

    test(
      'persists dismissed banner tag without clearing settings badge',
      () async {
        final prefsStore = FakePreferencesStore();
        final prefsRepo = AppUpdatePreferencesRepository(
          preferences: prefsStore,
        );
        final releaseService = _FakeGitHubReleaseService(
          releaseToReturn: _newerRelease,
        );
        final installer = _FakeApkInstaller();

        final controller = AppUpdateController(
          releaseService: releaseService,
          installer: installer,
          preferences: prefsRepo,
          packageInfo: const _FakePackageInfoService(),
        );
        addTearDown(controller.dispose);

        await controller.checkNow();
        expect(controller.shouldShowBanner, isTrue);
        expect(controller.hasUpdateBadge, isTrue);

        await controller.dismissBanner();
        expect(controller.shouldShowBanner, isFalse);
        expect(controller.hasUpdateBadge, isTrue);

        // A new controller instance honours the persisted dismissed tag.
        final secondController = AppUpdateController(
          releaseService: releaseService,
          installer: installer,
          preferences: prefsRepo,
          packageInfo: const _FakePackageInfoService(),
        );
        addTearDown(secondController.dispose);

        await secondController.checkNow();
        expect(secondController.hasUpdateBadge, isTrue);
        expect(secondController.shouldShowBanner, isFalse);

        // A newer tag re-shows the banner.
        releaseService.releaseToReturn = const AppReleaseInfo(
          tagName: 'v0.14.0+29',
          title: 'tadej 0.14.0',
          releaseNotes: '',
          htmlUrl: '',
          phoneApkUrl: 'https://example.com/app-release.apk',
        );
        await secondController.checkNow();
        expect(secondController.shouldShowBanner, isTrue);
      },
    );

    test('handles permissionRequired -> openSettings -> retryInstall without re-downloading', () async {
      final prefsStore = FakePreferencesStore();
      final releaseService = _FakeGitHubReleaseService(
        releaseToReturn: _newerRelease,
      );
      final installer = _FakeApkInstaller(canInstall: false);

      final controller = AppUpdateController(
        releaseService: releaseService,
        installer: installer,
        preferences: AppUpdatePreferencesRepository(preferences: prefsStore),
        packageInfo: const _FakePackageInfoService(),
      );
      addTearDown(controller.dispose);

      await controller.checkNow();
      await controller.downloadAndInstall();

      expect(releaseService.downloadCount, 1);
      expect(controller.status, AppUpdateStatus.permissionRequired);
      expect(controller.downloadProgress, 1.0);
      expect(installer.installedPaths, isEmpty);
      expect(controller.shouldShowBanner, isTrue);

      await controller.openInstallPermissionSettings();
      expect(installer.openSettingsCount, 1);

      // Retry while permission is still off stays in permissionRequired.
      await controller.retryInstallAfterPermission();
      expect(controller.status, AppUpdateStatus.permissionRequired);
      expect(controller.errorMessage, isNotNull);
      expect(installer.installedPaths, isEmpty);
      expect(releaseService.downloadCount, 1);

      // Once permission is enabled, installs cached APK without re-downloading.
      installer.canInstall = true;
      await controller.retryInstallAfterPermission();
      expect(controller.status, AppUpdateStatus.installing);
      expect(controller.errorMessage, isNull);
      expect(releaseService.downloadCount, 1);
      expect(installer.installedPaths, [releaseService.downloadedPath]);
    });

    test(
      'surfaces errors on explicit checkNow and download failures',
      () async {
        final prefsStore = FakePreferencesStore();
        final releaseService = _FakeGitHubReleaseService(
          fetchError: const HttpException('HTTP 503'),
        );
        final installer = _FakeApkInstaller();

        final controller = AppUpdateController(
          releaseService: releaseService,
          installer: installer,
          preferences: AppUpdatePreferencesRepository(preferences: prefsStore),
          packageInfo: const _FakePackageInfoService(),
        );
        addTearDown(controller.dispose);

        await controller.checkNow();
        expect(controller.status, AppUpdateStatus.error);
        expect(controller.errorMessage, 'HTTP 503');

        // Recover check, then fail checksum during download.
        releaseService.fetchError = null;
        releaseService.releaseToReturn = _newerRelease;
        releaseService.downloadError = const FormatException(
          'checksum mismatch',
        );

        await controller.checkNow();
        expect(controller.status, AppUpdateStatus.available);

        await controller.downloadAndInstall();
        expect(controller.status, AppUpdateStatus.error);
        expect(controller.errorMessage, 'checksum mismatch');
      },
    );

    test(
      'reports error when APK installer is unsupported on platform',
      () async {
        final releaseService = _FakeGitHubReleaseService(
          releaseToReturn: _newerRelease,
        );
        final installer = _FakeApkInstaller(isSupported: false);
        final controller = AppUpdateController(
          releaseService: releaseService,
          installer: installer,
          preferences: AppUpdatePreferencesRepository(
            preferences: FakePreferencesStore(),
          ),
          packageInfo: const _FakePackageInfoService(),
        );
        addTearDown(controller.dispose);

        await controller.checkNow();
        expect(controller.isInstallerSupported, isFalse);

        await controller.downloadAndInstall();
        expect(controller.status, AppUpdateStatus.error);
        expect(controller.errorMessage, contains('only supported on Android'));
        expect(releaseService.downloadCount, 0);
      },
    );
  });
}

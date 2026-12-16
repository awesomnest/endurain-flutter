import 'dart:io';

import 'package:endurain/core/services/platform/package_info_service.dart';
import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:endurain/features/updates/repositories/app_update_preferences_repository.dart';
import 'package:endurain/features/updates/services/android_apk_installer.dart';
import 'package:endurain/features/updates/services/github_release_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:flutter/services.dart';

/// Lifecycle state of the in-app GitHub Releases updater.
enum AppUpdateStatus {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  permissionRequired,
  installing,
  error,
}

/// Coordinates release version checks, APK downloads, install permission checks,
/// and home-banner dismissal for in-app self-updates.
class AppUpdateController extends SafeNotifier {
  AppUpdateController({
    required GitHubReleaseService releaseService,
    required ApkInstallerAdapter installer,
    required AppUpdatePreferencesRepository preferences,
    required PackageInfoService packageInfo,
    DateTime Function()? now,
  }) : _releaseService = releaseService,
       _installer = installer,
       _preferences = preferences,
       _packageInfo = packageInfo,
       _now = now ?? DateTime.now;

  final GitHubReleaseService _releaseService;
  final ApkInstallerAdapter _installer;
  final AppUpdatePreferencesRepository _preferences;
  final PackageInfoService _packageInfo;
  final DateTime Function() _now;

  AppUpdateStatus _status = AppUpdateStatus.idle;
  String _currentVersion = '';
  String _currentBuildNumber = '';
  AppReleaseInfo? _latestRelease;
  AppReleaseInfo? _availableRelease;
  double? _downloadProgress;
  String? _errorMessage;
  String? _dismissedTag;
  String? _downloadedApkPath;

  /// Current updater status.
  AppUpdateStatus get status => _status;

  /// Human-readable installed version label (e.g. `0.12.4+27`).
  String get currentVersionLabel {
    if (_currentVersion.isEmpty) {
      return '';
    }
    if (_currentBuildNumber.isEmpty || _currentVersion.contains('+')) {
      return _currentVersion;
    }
    return '$_currentVersion+$_currentBuildNumber';
  }

  /// Most recently fetched GitHub release regardless of whether the phone app
  /// itself is already up to date (used for companion Wear OS update checks).
  AppReleaseInfo? get latestRelease => _latestRelease;

  /// Latest GitHub release when it is newer than the installed app version.
  AppReleaseInfo? get availableRelease => _availableRelease;

  /// Download progress in `[0.0, 1.0]` while downloading an APK.
  double? get downloadProgress => _downloadProgress;

  /// User-facing error message when the last explicit action failed.
  String? get errorMessage => _errorMessage;

  /// Whether a newer release is available (drives settings badge indicators).
  bool get hasUpdateBadge => _availableRelease != null;

  /// Whether the home update banner should be displayed.
  bool get shouldShowBanner {
    final release = _availableRelease;
    if (release == null) {
      return false;
    }
    if (_status == AppUpdateStatus.downloading ||
        _status == AppUpdateStatus.permissionRequired ||
        _status == AppUpdateStatus.installing) {
      return true;
    }
    return _dismissedTag != release.tagName;
  }

  /// Whether this platform can install downloaded APKs natively.
  bool get isInstallerSupported => _installer.isSupported;

  /// Ensures the installed package version is loaded for display.
  Future<void> loadInstalledVersion() async {
    if (_currentVersion.isNotEmpty) {
      return;
    }
    await _ensureInstalledVersionLoaded();
    notify();
  }

  /// Checks GitHub Releases if at least [throttle] has elapsed since the last
  /// successful check. Network and parsing errors are silently ignored so
  /// offline launches are never disrupted.
  Future<void> checkInBackgroundIfDue({
    Duration throttle = const Duration(hours: 6),
  }) async {
    if (_isBusy) {
      return;
    }
    try {
      await _ensureInstalledVersionLoaded();
      final lastCheckedAt = await _preferences.readLastCheckedAt();
      if (lastCheckedAt != null &&
          _now().difference(lastCheckedAt) < throttle) {
        notify();
        return;
      }
      _dismissedTag = await _preferences.readDismissedTag();
      final release = await _releaseService.fetchLatestRelease();
      if (isDisposed) {
        return;
      }
      await _preferences.writeLastCheckedAt(_now());
      _applyReleaseResult(release);
      notify();
    } catch (_) {
      // Background checks stay silent when offline or rate-limited.
    }
  }

  /// Performs an explicit user-initiated check and surfaces errors cleanly.
  Future<void> checkNow() async {
    if (_isBusy) {
      return;
    }
    _status = AppUpdateStatus.checking;
    _errorMessage = null;
    _downloadProgress = null;
    notify();

    try {
      await _ensureInstalledVersionLoaded();
      _dismissedTag = await _preferences.readDismissedTag();
      final release = await _releaseService.fetchLatestRelease();
      if (isDisposed) {
        return;
      }
      await _preferences.writeLastCheckedAt(_now());
      _downloadedApkPath = null;
      _applyReleaseResult(release);
    } catch (error) {
      _status = AppUpdateStatus.error;
      _errorMessage = _formatError(error);
    }
    notify();
  }

  /// Downloads the release APK with progress and launches the Android installer,
  /// or pauses in [AppUpdateStatus.permissionRequired] if install permission
  /// has not been granted yet so the user does not need to re-download.
  Future<void> downloadAndInstall() async {
    if (_status == AppUpdateStatus.downloading) {
      return;
    }
    final release = _availableRelease;
    if (release == null ||
        release.phoneApkUrl == null ||
        release.phoneApkUrl!.isEmpty) {
      _status = AppUpdateStatus.error;
      _errorMessage = 'No Android APK is attached to this release.';
      notify();
      return;
    }
    if (!_installer.isSupported) {
      _status = AppUpdateStatus.error;
      _errorMessage = 'In-app APK installation is only supported on Android.';
      notify();
      return;
    }

    _status = AppUpdateStatus.downloading;
    _downloadProgress = 0.0;
    _errorMessage = null;
    notify();

    try {
      final apkPath = await _releaseService.downloadApk(
        release,
        onProgress: (progress) {
          _downloadProgress = progress;
          notify();
        },
      );
      if (isDisposed) {
        return;
      }
      _downloadedApkPath = apkPath;
      _downloadProgress = 1.0;

      final canInstall = await _installer.canInstallPackages();
      if (isDisposed) {
        return;
      }
      if (!canInstall) {
        _status = AppUpdateStatus.permissionRequired;
        notify();
        return;
      }

      _status = AppUpdateStatus.installing;
      notify();
      await _installer.installApk(apkPath);
    } catch (error) {
      _status = AppUpdateStatus.error;
      _errorMessage = _formatError(error);
      notify();
    }
  }

  /// Opens Android's "Install unknown apps" settings page for this app.
  Future<void> openInstallPermissionSettings() async {
    try {
      await _installer.openInstallPermissionSettings();
    } catch (error) {
      _status = AppUpdateStatus.error;
      _errorMessage = _formatError(error);
      notify();
    }
  }

  /// Re-checks install permission and launches the system installer for the
  /// already-downloaded APK, or prompts again if permission is still off.
  Future<void> retryInstallAfterPermission() async {
    final apkPath = _downloadedApkPath;
    if (apkPath == null) {
      if (_availableRelease != null) {
        await downloadAndInstall();
      }
      return;
    }

    try {
      final canInstall = await _installer.canInstallPackages();
      if (isDisposed) {
        return;
      }
      if (!canInstall) {
        _status = AppUpdateStatus.permissionRequired;
        _errorMessage =
            'Install permission is still disabled. Enable "Allow from this '
            'source" in Settings, then try again.';
        notify();
        return;
      }

      _status = AppUpdateStatus.installing;
      _errorMessage = null;
      notify();
      await _installer.installApk(apkPath);
    } catch (error) {
      _status = AppUpdateStatus.error;
      _errorMessage = _formatError(error);
      notify();
    }
  }

  /// Dismisses the home update banner for the currently available release tag.
  Future<void> dismissBanner() async {
    final release = _availableRelease;
    if (release == null) {
      return;
    }
    _dismissedTag = release.tagName;
    await _preferences.writeDismissedTag(release.tagName);
    notify();
  }

  bool get _isBusy =>
      _status == AppUpdateStatus.checking ||
      _status == AppUpdateStatus.downloading;

  Future<void> _ensureInstalledVersionLoaded() async {
    if (_currentVersion.isNotEmpty) {
      return;
    }
    final info = await _packageInfo.fromPlatform();
    _currentVersion = info.version.trim();
    _currentBuildNumber = info.buildNumber.trim();
  }

  void _applyReleaseResult(AppReleaseInfo release) {
    _latestRelease = release;
    final newer = AppVersionComparator.isNewer(
      candidateTag: release.tagName,
      currentVersion: _currentVersion,
      currentBuildNumber: _currentBuildNumber,
    );
    if (newer) {
      _availableRelease = release;
      _status = AppUpdateStatus.available;
    } else {
      _availableRelease = null;
      _status = AppUpdateStatus.upToDate;
    }
  }

  String _formatError(Object error) {
    if (error is HttpException) {
      return error.message;
    }
    if (error is FormatException) {
      return error.message;
    }
    if (error is PlatformException) {
      return error.message ?? 'Platform error (${error.code}).';
    }
    if (error is SocketException) {
      return 'Unable to reach GitHub. Check your internet connection.';
    }
    return error.toString();
  }
}

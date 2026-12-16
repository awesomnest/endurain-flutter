import 'dart:async';
import 'dart:io';

import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:endurain/features/updates/services/github_release_service.dart';
import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:endurain/features/watch/services/watch_transport_channel.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lifecycle phase of an over-the-air phone-to-watch Wear OS update.
enum WatchOtaPhase {
  idle,
  downloading,
  transferring,
  awaitingWatchConfirm,
  permissionRequired,
  installed,
  error,
}

/// Coordinates checking the paired Wear OS watch's installed version against
/// the latest GitHub Release, downloading `wear-release.apk`, streaming it
/// over Bluetooth (`ChannelClient`), and tracking on-watch `PackageInstaller`
/// completion.
class WatchApkUpdateController extends SafeNotifier {
  WatchApkUpdateController({
    required GitHubReleaseService releaseService,
    required WatchTransportAdapter watchTransport,
    required AppReleaseInfo? Function() readLatestRelease,
    String Function()? readPhoneVersionLabel,
    Future<AppReleaseInfo?> Function()? ensureReleaseLoaded,
    Listenable? releaseListenable,
    bool? isAndroidOverride,
  }) : _releaseService = releaseService,
       _watchTransport = watchTransport,
       _readLatestRelease = readLatestRelease,
       _readPhoneVersionLabel = readPhoneVersionLabel,
       _ensureReleaseLoaded = ensureReleaseLoaded,
       _releaseListenable = releaseListenable,
       _isAndroidOverride = isAndroidOverride {
    _releaseListenable?.addListener(_onReleaseChanged);
  }

  /// One-time ADB command needed on Wear OS watches whose firmware hides the
  /// "Install unknown apps" toggle screen.
  static const String adbGrantCommand =
      'adb shell appops set com.endurain.endurain REQUEST_INSTALL_PACKAGES allow';

  final GitHubReleaseService _releaseService;
  final WatchTransportAdapter _watchTransport;
  final AppReleaseInfo? Function() _readLatestRelease;
  final String Function()? _readPhoneVersionLabel;
  final Future<AppReleaseInfo?> Function()? _ensureReleaseLoaded;
  final Listenable? _releaseListenable;
  final bool? _isAndroidOverride;

  StreamSubscription<WatchTransportEvent>? _eventSubscription;
  WatchLinkStatus _linkStatus = WatchLinkStatus.unsupported;
  WatchDeviceInfo? _watchInfo;
  AppReleaseInfo? _fetchedReleaseFallback;
  WatchOtaPhase _phase = WatchOtaPhase.idle;
  double? _progress;
  String? _errorMessage;
  String? _cachedApkPath;
  String? _cachedApkTag;
  bool _isLoaded = false;

  WatchLinkStatus get linkStatus => _linkStatus;
  WatchDeviceInfo? get watchInfo => _watchInfo;
  WatchOtaPhase get phase => _phase;
  double? get progress => _progress;
  String? get errorMessage => _errorMessage;
  bool get isLoaded => _isLoaded;

  bool get _isAndroid =>
      _isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  /// Whether this phone build supports Wear OS companion communication.
  bool get isSupported =>
      _isAndroid &&
      _linkStatus != WatchLinkStatus.unsupported &&
      _linkStatus != WatchLinkStatus.unavailable;

  /// Latest release carrying a `wear-release.apk` asset, if any.
  AppReleaseInfo? get latestWearRelease {
    final release = _readLatestRelease() ?? _fetchedReleaseFallback;
    final url = release?.wearApkUrl;
    if (release == null || url == null || url.isEmpty) {
      return null;
    }
    return release;
  }

  /// Target version tag to compare the watch against: prefers the fetched
  /// GitHub release tag, falling back to the installed phone app version right
  /// after a phone self-update restart.
  String? get targetVersionTag {
    final releaseTag = latestWearRelease?.tagName;
    if (releaseTag != null && releaseTag.isNotEmpty) {
      return releaseTag;
    }
    final phoneLabel = _readPhoneVersionLabel?.call().trim() ?? '';
    return phoneLabel.isEmpty ? null : phoneLabel;
  }

  /// True when a watch app is installed (`connected`/`disconnected`) but has
  /// not published `/endurain/watch_info` yet (pre-OTA watch build).
  bool get isLegacyWatchBuild =>
      isSupported &&
      (_linkStatus == WatchLinkStatus.connected ||
          _linkStatus == WatchLinkStatus.disconnected) &&
      _watchInfo == null;

  /// True when the watch has reported its version and either the latest GitHub
  /// release or the installed phone app is strictly newer than the watch build.
  bool get isWatchOutdated {
    final candidateTag = targetVersionTag;
    final info = _watchInfo;
    if (!isSupported || candidateTag == null || info == null) {
      return false;
    }
    return AppVersionComparator.isNewer(
      candidateTag: candidateTag,
      currentVersion: info.versionName,
      currentBuildNumber: info.buildNumberString,
    );
  }

  /// Drives settings badges when the watch needs an update even after the
  /// phone app itself is already updated.
  bool get hasWatchUpdateBadge => isWatchOutdated;

  bool get isBusy =>
      _phase == WatchOtaPhase.downloading ||
      _phase == WatchOtaPhase.transferring;

  /// Loads current link status and `/endurain/watch_info` and starts listening
  /// for live watch events.
  Future<void> load() async {
    if (!_isAndroid) {
      _isLoaded = true;
      notify();
      return;
    }
    _eventSubscription ??= _watchTransport.events.listen(
      _handleTransportEvent,
      onError: (_) {},
    );
    await refreshWatchState();
  }

  /// Re-reads link status and `/endurain/watch_info` from the Data Layer.
  Future<void> refreshWatchState() async {
    if (!_isAndroid) {
      return;
    }
    try {
      final results = await Future.wait<Object?>([
        _watchTransport.linkStatus(),
        _watchTransport.watchInfo(),
      ]);
      if (isDisposed) {
        return;
      }
      _linkStatus = results[0]! as WatchLinkStatus;
      final nextInfo = results[1] as WatchDeviceInfo?;
      _applyWatchInfo(nextInfo);
    } catch (_) {
      // Keep existing state on transient Play Services read failures.
    } finally {
      if (!isDisposed) {
        _isLoaded = true;
        notify();
      }
    }
  }

  /// Downloads `wear-release.apk` (with SHA-256 verification) and streams it to
  /// the paired watch over `ChannelClient`.
  Future<void> downloadAndPushToWatch() async {
    if (isBusy) {
      return;
    }
    if (!_isAndroid) {
      _phase = WatchOtaPhase.error;
      _errorMessage =
          'Wear OS Bluetooth updates are only available on Android.';
      notify();
      return;
    }

    await refreshWatchState();
    if (isDisposed) {
      return;
    }

    final info = _watchInfo;
    if (info != null && !info.canInstallPackages) {
      _phase = WatchOtaPhase.permissionRequired;
      _errorMessage = null;
      notify();
      return;
    }

    _errorMessage = null;
    try {
      var release = latestWearRelease;
      if (release == null) {
        _phase = WatchOtaPhase.downloading;
        _progress = null;
        notify();
        final loaded = _ensureReleaseLoaded != null
            ? await _ensureReleaseLoaded()
            : await _releaseService.fetchLatestRelease();
        if (isDisposed) {
          return;
        }
        _fetchedReleaseFallback = loaded;
        release = latestWearRelease;
      }
      if (release == null) {
        _phase = WatchOtaPhase.error;
        _errorMessage = 'No Wear OS APK is attached to the latest release.';
        notify();
        return;
      }
      String apkPath;
      if (_cachedApkPath != null &&
          _cachedApkTag == release.tagName &&
          File(_cachedApkPath!).existsSync()) {
        apkPath = _cachedApkPath!;
      } else {
        _phase = WatchOtaPhase.downloading;
        _progress = 0.0;
        notify();
        apkPath = await _releaseService.downloadWearApk(
          release,
          onProgress: (value) {
            if (!isDisposed) {
              _progress = value;
              notify();
            }
          },
        );
        if (isDisposed) {
          return;
        }
        _cachedApkPath = apkPath;
        _cachedApkTag = release.tagName;
      }

      _phase = WatchOtaPhase.transferring;
      _progress = 0.0;
      notify();

      await _watchTransport.pushWearApk(apkPath);
      if (isDisposed) {
        return;
      }

      final latestInfo = await _watchTransport.watchInfo();
      if (isDisposed) {
        return;
      }
      if (latestInfo != null) {
        _watchInfo = latestInfo;
      }
      _applyPostTransferPhase();
      notify();
    } catch (error) {
      if (isDisposed) {
        return;
      }
      _phase = WatchOtaPhase.error;
      _errorMessage = _formatError(error);
      notify();
    }
  }

  void _applyPostTransferPhase() {
    final info = _watchInfo;
    if (info != null && !isWatchOutdated) {
      _phase = WatchOtaPhase.installed;
      _progress = null;
      return;
    }
    switch (info?.installState) {
      case WatchInstallState.permissionRequired:
        _phase = WatchOtaPhase.permissionRequired;
        _progress = null;
      case WatchInstallState.failed:
        _phase = WatchOtaPhase.error;
        _errorMessage =
            info?.installMessage ?? 'Watch rejected the update package.';
        _progress = null;
      case WatchInstallState.installed:
        _phase = WatchOtaPhase.installed;
        _progress = null;
      case WatchInstallState.idle:
      case WatchInstallState.receiving:
      case WatchInstallState.pendingConfirm:
      case null:
        _phase = WatchOtaPhase.awaitingWatchConfirm;
        _progress = null;
    }
  }

  void _applyWatchInfo(WatchDeviceInfo? nextInfo) {
    _watchInfo = nextInfo;
    if (nextInfo == null) {
      return;
    }
    if (_phase == WatchOtaPhase.permissionRequired &&
        nextInfo.canInstallPackages) {
      _phase = WatchOtaPhase.idle;
      _errorMessage = null;
      return;
    }
    if (_phase == WatchOtaPhase.awaitingWatchConfirm ||
        _phase == WatchOtaPhase.transferring) {
      switch (nextInfo.installState) {
        case WatchInstallState.installed:
          _phase = WatchOtaPhase.installed;
          _progress = null;
          _errorMessage = null;
        case WatchInstallState.permissionRequired:
          _phase = WatchOtaPhase.permissionRequired;
          _progress = null;
        case WatchInstallState.failed:
          _phase = WatchOtaPhase.error;
          _errorMessage =
              nextInfo.installMessage ?? 'Could not install update on watch.';
          _progress = null;
        case WatchInstallState.pendingConfirm:
          _phase = WatchOtaPhase.awaitingWatchConfirm;
          _progress = null;
        case WatchInstallState.idle:
        case WatchInstallState.receiving:
          if (!isWatchOutdated) {
            _phase = WatchOtaPhase.installed;
            _progress = null;
          }
      }
    }
  }

  void _handleTransportEvent(WatchTransportEvent event) {
    switch (event.type) {
      case WatchTransportEventType.linkStatusChanged:
        if (event.linkStatus != null) {
          _linkStatus = event.linkStatus!;
          notify();
        }
        unawaited(refreshWatchState());
      case WatchTransportEventType.watchInfoChanged:
        unawaited(refreshWatchState());
      case WatchTransportEventType.wearApkProgress:
        if (_phase == WatchOtaPhase.transferring && event.progress != null) {
          _progress = event.progress;
          notify();
        }
      case WatchTransportEventType.handoffAvailable:
        break;
    }
  }

  void _onReleaseChanged() {
    if (!isDisposed) {
      if (_phase == WatchOtaPhase.installed && isWatchOutdated) {
        _phase = WatchOtaPhase.idle;
      }
      notify();
    }
  }

  String _formatError(Object error) {
    if (error is PlatformException) {
      if (error.code == WatchTransportChannelContract.errorTransferFailed &&
          error.message != null &&
          error.message!.isNotEmpty) {
        return error.message!;
      }
      return error.message ?? 'Watch transfer error (${error.code}).';
    }
    if (error is HttpException) {
      return error.message;
    }
    if (error is FormatException) {
      return error.message;
    }
    if (error is SocketException) {
      return 'Unable to reach GitHub. Check your internet connection.';
    }
    return error.toString();
  }

  @override
  void dispose() {
    _releaseListenable?.removeListener(_onReleaseChanged);
    unawaited(_eventSubscription?.cancel());
    _eventSubscription = null;
    super.dispose();
  }
}

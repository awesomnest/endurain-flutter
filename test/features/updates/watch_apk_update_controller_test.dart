import 'dart:async';

import 'package:endurain/features/updates/controllers/watch_apk_update_controller.dart';
import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:endurain/features/updates/services/github_release_service.dart';
import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_fit_handoff.dart';
import 'package:endurain/features/watch/models/watch_health_handoff.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_session_handoff.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeReleaseService extends GitHubReleaseService {
  String downloadedWearPath = '/tmp/updates/tadej-wear-v0.12.8_33.apk';
  int wearDownloadCount = 0;
  Exception? downloadError;

  @override
  Future<String> downloadWearApk(
    AppReleaseInfo release, {
    required void Function(double progress) onProgress,
  }) async {
    wearDownloadCount++;
    onProgress(0.4);
    if (downloadError != null) {
      throw downloadError!;
    }
    onProgress(1.0);
    return downloadedWearPath;
  }
}

class _FakeWatchTransport implements WatchTransportAdapter {
  WatchLinkStatus status = WatchLinkStatus.connected;
  WatchDeviceInfo? info;
  final controller = StreamController<WatchTransportEvent>.broadcast();
  final List<String> pushedApkPaths = <String>[];
  PlatformException? pushError;
  Completer<void>? pushGate;

  @override
  Stream<WatchTransportEvent> get events => controller.stream;

  @override
  Future<WatchLinkStatus> linkStatus() async => status;

  @override
  Future<WatchDeviceInfo?> watchInfo() async => info;

  @override
  Future<void> pushWearApk(String filePath) async {
    if (pushError != null) {
      throw pushError!;
    }
    pushedApkPaths.add(filePath);
    controller.add(const WatchTransportEvent.wearApkProgress(0.5));
    if (pushGate != null) {
      await pushGate!.future;
    }
    controller.add(const WatchTransportEvent.wearApkProgress(1.0));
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

const _release33 = AppReleaseInfo(
  tagName: 'v0.12.8+33',
  title: 'tadej 0.12.8',
  releaseNotes: '- OTA watch updates',
  htmlUrl:
      'https://github.com/awesomnest/endurain-flutter/releases/tag/v0.12.8+33',
  phoneApkUrl: 'https://example.com/app-release.apk',
  wearApkUrl: 'https://example.com/wear-release.apk',
  wearApkSizeBytes: 4 * 1024 * 1024,
  wearApkSha256:
      'e58cb6bf94cdea3aa6354faa099efd391b7ab304827cbc92724ca3fce8b4d792',
);

void main() {
  group('WatchDeviceInfo', () {
    test(
      'parses wire map and formats version label using 1,000,000 offset',
      () {
        final info = WatchDeviceInfo.fromChannelMap(<String, Object?>{
          'versionName': '0.12.7',
          'versionCode': 1000032,
          'canInstallPackages': true,
          'installState': 'pending_confirm',
          'installMessage': 'Confirm on watch',
        });

        expect(info, isNotNull);
        expect(info!.displayVersion, '0.12.7+32');
        expect(info.buildNumberString, '32');
        expect(info.canInstallPackages, isTrue);
        expect(info.installState, WatchInstallState.pendingConfirm);
        expect(info.installMessage, 'Confirm on watch');
      },
    );
  });

  group('WatchApkUpdateController', () {
    late _FakeReleaseService releaseService;
    late _FakeWatchTransport transport;
    late ValueNotifier<AppReleaseInfo?> latestReleaseNotifier;

    setUp(() {
      releaseService = _FakeReleaseService();
      transport = _FakeWatchTransport();
      latestReleaseNotifier = ValueNotifier<AppReleaseInfo?>(_release33);
    });

    tearDown(() async {
      latestReleaseNotifier.dispose();
      await transport.dispose();
    });

    WatchApkUpdateController createController() => WatchApkUpdateController(
      releaseService: releaseService,
      watchTransport: transport,
      readLatestRelease: () => latestReleaseNotifier.value,
      releaseListenable: latestReleaseNotifier,
      isAndroidOverride: true,
    );

    test('detects outdated watch even when phone is already updated, streams APK, and tracks watch installation to completion', () async {
      transport.info = const WatchDeviceInfo(
        versionName: '0.12.7',
        versionCode: 1000032,
        canInstallPackages: true,
        installState: WatchInstallState.idle,
      );

      final controller = createController();
      addTearDown(controller.dispose);
      await controller.load();

      expect(controller.isSupported, isTrue);
      expect(controller.isWatchOutdated, isTrue);
      expect(controller.hasWatchUpdateBadge, isTrue);
      expect(controller.watchInfo?.displayVersion, '0.12.7+32');

      transport.pushGate = Completer<void>();
      final pushFuture = controller.downloadAndPushToWatch();
      await Future<void>.delayed(Duration.zero);

      expect(controller.phase, WatchOtaPhase.transferring);
      expect(controller.progress, 0.5);

      transport.pushGate!.complete();
      await pushFuture;

      expect(releaseService.wearDownloadCount, 1);
      expect(transport.pushedApkPaths, [releaseService.downloadedWearPath]);
      expect(controller.phase, WatchOtaPhase.awaitingWatchConfirm);

      // Watch finishes installing and publishes new version info over Data Layer.
      transport.info = const WatchDeviceInfo(
        versionName: '0.12.8',
        versionCode: 1000033,
        canInstallPackages: true,
        installState: WatchInstallState.installed,
      );
      transport.controller.add(const WatchTransportEvent.watchInfoChanged());
      await Future<void>.delayed(Duration.zero);

      expect(controller.phase, WatchOtaPhase.installed);
      expect(controller.isWatchOutdated, isFalse);
      expect(controller.hasWatchUpdateBadge, isFalse);
      expect(controller.watchInfo?.displayVersion, '0.12.8+33');
    });

    test('stops before streaming when watch reports canInstallPackages is false and recovers once granted', () async {
      transport.info = const WatchDeviceInfo(
        versionName: '0.12.7',
        versionCode: 1000032,
        canInstallPackages: false,
        installState: WatchInstallState.idle,
      );

      final controller = createController();
      addTearDown(controller.dispose);
      await controller.load();

      await controller.downloadAndPushToWatch();

      expect(controller.phase, WatchOtaPhase.permissionRequired);
      expect(transport.pushedApkPaths, isEmpty);
      expect(
        WatchApkUpdateController.adbGrantCommand,
        'adb shell appops set com.endurain.endurain REQUEST_INSTALL_PACKAGES allow',
      );

      // User runs one-time appops grant and opens watch app -> watchInfoChanged.
      transport.info = const WatchDeviceInfo(
        versionName: '0.12.7',
        versionCode: 1000032,
        canInstallPackages: true,
        installState: WatchInstallState.idle,
      );
      transport.controller.add(const WatchTransportEvent.watchInfoChanged());
      await Future<void>.delayed(Duration.zero);

      expect(controller.phase, WatchOtaPhase.idle);
      await controller.downloadAndPushToWatch();
      expect(transport.pushedApkPaths, [releaseService.downloadedWearPath]);
    });

    test(
      'identifies pre-OTA legacy watch build when connected without watchInfo',
      () async {
        transport.status = WatchLinkStatus.connected;
        transport.info = null;

        final controller = createController();
        addTearDown(controller.dispose);
        await controller.load();

        expect(controller.isLegacyWatchBuild, isTrue);
        expect(controller.isWatchOutdated, isFalse);
      },
    );

    test('surfaces Bluetooth transfer PlatformException cleanly', () async {
      transport.info = const WatchDeviceInfo(
        versionName: '0.12.7',
        versionCode: 1000032,
        canInstallPackages: true,
        installState: WatchInstallState.idle,
      );
      transport.pushError = PlatformException(
        code: 'transfer_failed',
        message: 'Watch is out of range or asleep.',
      );

      final controller = createController();
      addTearDown(controller.dispose);
      await controller.load();

      await controller.downloadAndPushToWatch();

      expect(controller.phase, WatchOtaPhase.error);
      expect(controller.errorMessage, 'Watch is out of range or asleep.');
    });

    test('detects outdated watch from installed phone version before GitHub check and lazily fetches release on push', () async {
      latestReleaseNotifier.value = null;
      transport.info = const WatchDeviceInfo(
        versionName: '0.12.7',
        versionCode: 1000032,
        canInstallPackages: true,
        installState: WatchInstallState.idle,
      );
      var lazyFetchCalls = 0;

      final controller = WatchApkUpdateController(
        releaseService: releaseService,
        watchTransport: transport,
        readLatestRelease: () => latestReleaseNotifier.value,
        readPhoneVersionLabel: () => '0.12.8+33',
        ensureReleaseLoaded: () async {
          lazyFetchCalls++;
          return _release33;
        },
        releaseListenable: latestReleaseNotifier,
        isAndroidOverride: true,
      );
      addTearDown(controller.dispose);
      await controller.load();

      expect(controller.isWatchOutdated, isTrue);
      expect(controller.targetVersionTag, '0.12.8+33');

      await controller.downloadAndPushToWatch();
      expect(lazyFetchCalls, 1);
      expect(transport.pushedApkPaths, [releaseService.downloadedWearPath]);
    });
  });
}

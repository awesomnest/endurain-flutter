import 'dart:async';

import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_fit_handoff.dart';
import 'package:endurain/features/watch/models/watch_health_handoff.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_session_handoff.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/services/watch_transport_adapter.dart';
import 'package:flutter/services.dart';

/// Channel names, method/event identifiers, and error codes shared with the
/// native watch transports (Wearable Data Layer on Android, WatchConnectivity
/// on iOS).
///
/// Mirrors the shape of `NativeActivityRecorderChannelContract` so both native
/// bridges follow one convention.
class WatchTransportChannelContract {
  const WatchTransportChannelContract._();

  /// Schema version for method arguments and event payloads. The native
  /// channel handlers ship in the same app build, so they reject any other
  /// version with an `unsupported_version` error; the handoffs they pass on
  /// follow the version rule in [WatchSessionHandoff].
  static const int payloadVersion = WatchSessionHandoff.currentPayloadVersion;

  static const String methodChannelName = 'endurain/watch_transport/methods';
  static const String eventChannelName = 'endurain/watch_transport/events';

  // Method names.
  static const String linkStatus = 'linkStatus';
  static const String watchInfo = 'watchInfo';
  static const String pushWearApk = 'pushWearApk';
  static const String drainHandoffs = 'drainHandoffs';
  static const String acknowledgeHandoff = 'acknowledgeHandoff';
  static const String drainFitHandoffs = 'drainFitHandoffs';
  static const String acknowledgeFitHandoff = 'acknowledgeFitHandoff';
  static const String drainHealthHandoffs = 'drainHealthHandoffs';
  static const String acknowledgeHealthHandoff = 'acknowledgeHealthHandoff';
  static const String publishSettings = 'publishSettings';
  static const String pushRoute = 'pushRoute';
  static const String deleteRoute = 'deleteRoute';

  // Method argument keys.
  static const String argVersion = 'version';
  static const String argSessionId = 'sessionId';
  static const String argDayKey = 'dayKey';
  static const String argFilePath = 'filePath';
  static const String argAutoPauseEnabled = 'autoPauseEnabled';
  static const String argAutoPauseDelaySeconds = 'autoPauseDelaySeconds';
  static const String argMaxHr = 'maxHr';
  static const String argRestingHr = 'restingHr';
  static const String argDirectUploadUrl = 'directUploadUrl';
  static const String argDirectUploadApiKey = 'directUploadApiKey';
  static const String argPassiveHealthEnabled = 'passiveHealthEnabled';
  static const String argRouteId = 'id';
  static const String argRouteName = 'name';
  static const String argPointsJson = 'pointsJson';

  // Event payload keys.
  static const String eventType = 'type';
  static const String eventLinkStatus = 'linkStatus';
  static const String eventProgress = 'progress';

  // Event type values.
  static const String eventLinkStatusChanged = 'linkStatusChanged';
  static const String eventHandoffAvailable = 'handoffAvailable';
  static const String eventWatchInfoChanged = 'watchInfoChanged';
  static const String eventWearApkProgress = 'wearApkProgress';

  // PlatformException codes raised by the native handlers.
  //
  /// Required argument missing or malformed.
  static const String errorInvalidArguments = 'invalid_arguments';

  /// The native side rejected [payloadVersion].
  static const String errorUnsupportedVersion = 'unsupported_version';

  /// The pending-handoff store could not be read.
  static const String errorStoreReadFailed = 'store_read_failed';

  /// Validation or Bluetooth `ChannelClient` transfer of `wear-release.apk` failed.
  static const String errorTransferFailed = 'transfer_failed';
}

/// [WatchTransportAdapter] backed by platform channels.
///
/// The native sides are `ios/Runner/Watch/WatchTransportChannel.swift`
/// (WatchConnectivity) and
/// `android/app/src/main/kotlin/com/endurain/endurain/watch/WatchTransportChannel.kt`
/// (the Wearable Data Layer, or an "unsupported" stub in builds without the
/// Wear OS link). Where no native handler is registered (the test
/// host, other platforms), every call raises [MissingPluginException]; that
/// is translated into the "unsupported" result so the seam stays inert.
class MethodChannelWatchTransport implements WatchTransportAdapter {
  MethodChannelWatchTransport({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel = methodChannel ?? _defaultMethodChannel,
       _eventChannel = eventChannel ?? _defaultEventChannel;

  static const MethodChannel _defaultMethodChannel = MethodChannel(
    WatchTransportChannelContract.methodChannelName,
  );

  static const EventChannel _defaultEventChannel = EventChannel(
    WatchTransportChannelContract.eventChannelName,
  );

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  StreamController<WatchTransportEvent>? _events;
  StreamSubscription<dynamic>? _nativeEvents;
  bool _disposed = false;

  @override
  Stream<WatchTransportEvent> get events {
    if (_disposed) {
      // A disposed transport must not re-activate the native stream.
      return const Stream<WatchTransportEvent>.empty();
    }
    final existing = _events;
    if (existing != null) {
      return existing.stream;
    }
    final controller = StreamController<WatchTransportEvent>.broadcast();
    _events = controller;
    unawaited(_activate(controller));
    return controller.stream;
  }

  /// Activates the native broadcast stream only once the transport is known to
  /// exist.
  ///
  /// `EventChannel.receiveBroadcastStream` reports an activation failure (such
  /// as the [MissingPluginException] raised on a build without the native
  /// bridge) through `FlutterError.reportError` rather than through the
  /// returned stream, which would surface as a false crash report. Probing the
  /// method channel first keeps the seam genuinely inert instead of merely
  /// quiet.
  Future<void> _activate(
    StreamController<WatchTransportEvent> controller,
  ) async {
    if (!await _transportIsPresent() || !identical(_events, controller)) {
      await controller.close();
      return;
    }
    _nativeEvents = _eventChannel.receiveBroadcastStream().listen(
      (payload) {
        final event = _parseEvent(payload);
        if (event != null) {
          controller.add(event);
        }
      },
      onError: controller.addError,
      onDone: () => unawaited(controller.close()),
    );
  }

  /// Whether the native transport answered the probe at all.
  ///
  /// Only a missing bridge or an explicit `unsupported` answer suppresses the
  /// push stream: a transient native failure must not disable watch events for
  /// the rest of the process lifetime.
  Future<bool> _transportIsPresent() async {
    try {
      final result = await _methodChannel.invokeMethod<String>(
        WatchTransportChannelContract.linkStatus,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
        },
      );
      return result != WatchLinkStatus.unsupported.toJson();
    } on MissingPluginException {
      return false;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<WatchLinkStatus> linkStatus() async {
    try {
      final result = await _methodChannel.invokeMethod<String>(
        WatchTransportChannelContract.linkStatus,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
        },
      );
      return WatchLinkStatus.fromJson(result);
    } on MissingPluginException {
      return WatchLinkStatus.unsupported;
    }
  }

  @override
  Future<WatchDeviceInfo?> watchInfo() async {
    try {
      final result = await _methodChannel.invokeMethod<Map<Object?, Object?>>(
        WatchTransportChannelContract.watchInfo,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
        },
      );
      return WatchDeviceInfo.fromChannelMap(result);
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> pushWearApk(String filePath) async {
    try {
      await _methodChannel.invokeMethod<void>(
        WatchTransportChannelContract.pushWearApk,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
          WatchTransportChannelContract.argFilePath: filePath,
        },
      );
    } on MissingPluginException {
      throw UnsupportedError('Wear OS APK streaming is not supported.');
    }
  }

  @override
  Future<List<WatchSessionHandoff>> drainPendingHandoffs() async {
    final result = await _invokeDrain(
      WatchTransportChannelContract.drainHandoffs,
    );
    if (result == null) {
      return const <WatchSessionHandoff>[];
    }

    final handoffs = <WatchSessionHandoff>[];
    for (final entry in result) {
      if (entry is! Map) {
        continue;
      }
      try {
        handoffs.add(WatchSessionHandoff.fromJson(entry));
      } on FormatException {
        // Skip an unreadable envelope: the native side keeps it queued (it is
        // never acknowledged), so a later app version can still ingest it.
        continue;
      }
    }
    return handoffs;
  }

  @override
  Future<List<WatchFitHandoff>> drainPendingFitHandoffs() async {
    final result = await _invokeDrain(
      WatchTransportChannelContract.drainFitHandoffs,
    );
    if (result == null) {
      return const <WatchFitHandoff>[];
    }

    final handoffs = <WatchFitHandoff>[];
    for (final entry in result) {
      if (entry is! Map) {
        continue;
      }
      try {
        handoffs.add(WatchFitHandoff.fromChannelMap(entry));
      } on FormatException {
        continue;
      }
    }
    return handoffs;
  }

  @override
  Future<List<WatchHealthHandoff>> drainPendingHealthHandoffs() async {
    final result = await _invokeDrain(
      WatchTransportChannelContract.drainHealthHandoffs,
    );
    if (result == null) {
      return const <WatchHealthHandoff>[];
    }
    final handoffs = <WatchHealthHandoff>[];
    for (final entry in result) {
      if (entry is! Map) continue;
      try {
        handoffs.add(WatchHealthHandoff.fromChannelMap(entry));
      } on FormatException {
        continue;
      }
    }
    return handoffs;
  }

  /// Returns `null` when the native transport is absent or returned nothing.
  Future<List<Object?>?> _invokeDrain(String method) async {
    try {
      return await _methodChannel.invokeMethod<List<Object?>>(method, {
        WatchTransportChannelContract.argVersion:
            WatchTransportChannelContract.payloadVersion,
      });
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> acknowledgeHandoff(String sessionId) async {
    try {
      await _methodChannel.invokeMethod<void>(
        WatchTransportChannelContract.acknowledgeHandoff,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
          WatchTransportChannelContract.argSessionId: sessionId,
        },
      );
    } on MissingPluginException {
      return;
    }
  }

  @override
  Future<void> acknowledgeFitHandoff(String sessionId) async {
    try {
      await _methodChannel.invokeMethod<void>(
        WatchTransportChannelContract.acknowledgeFitHandoff,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
          WatchTransportChannelContract.argSessionId: sessionId,
        },
      );
    } on MissingPluginException {
      return;
    }
  }

  @override
  Future<void> acknowledgeHealthHandoff(String dayKey) async {
    try {
      await _methodChannel.invokeMethod<void>(
        WatchTransportChannelContract.acknowledgeHealthHandoff,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
          WatchTransportChannelContract.argDayKey: dayKey,
        },
      );
    } on MissingPluginException {
      return;
    }
  }

  @override
  Future<void> publishSettings(WatchSettings settings) async {
    try {
      await _methodChannel.invokeMethod<void>(
        WatchTransportChannelContract.publishSettings,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
          WatchTransportChannelContract.argAutoPauseEnabled:
              settings.autoPauseEnabled,
          WatchTransportChannelContract.argAutoPauseDelaySeconds:
              settings.autoPauseDelaySeconds,
          WatchTransportChannelContract.argPassiveHealthEnabled:
              settings.passiveHealthEnabled,
          if (settings.maxHr != null)
            WatchTransportChannelContract.argMaxHr: settings.maxHr,
          if (settings.restingHr != null)
            WatchTransportChannelContract.argRestingHr: settings.restingHr,
          if (settings.directUploadUrl != null)
            WatchTransportChannelContract.argDirectUploadUrl:
                settings.directUploadUrl,
          if (settings.directUploadApiKey != null)
            WatchTransportChannelContract.argDirectUploadApiKey:
                settings.directUploadApiKey,
        },
      );
    } on MissingPluginException {
      return;
    }
  }

  @override
  Future<void> pushRoute({
    required String id,
    required String name,
    required String pointsJson,
  }) async {
    try {
      await _methodChannel.invokeMethod<void>(
        WatchTransportChannelContract.pushRoute,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
          WatchTransportChannelContract.argRouteId: id,
          WatchTransportChannelContract.argRouteName: name,
          WatchTransportChannelContract.argPointsJson: pointsJson,
        },
      );
    } on MissingPluginException {
      return;
    }
  }

  @override
  Future<void> deleteRoute(String id) async {
    try {
      await _methodChannel.invokeMethod<void>(
        WatchTransportChannelContract.deleteRoute,
        {
          WatchTransportChannelContract.argVersion:
              WatchTransportChannelContract.payloadVersion,
          WatchTransportChannelContract.argRouteId: id,
        },
      );
    } on MissingPluginException {
      return;
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    // Cancelling the native subscription deactivates the EventChannel on the
    // platform side; the broadcast controller is closed so late listeners get
    // a terminated stream instead of a silent one.
    await _nativeEvents?.cancel();
    _nativeEvents = null;
    final controller = _events;
    _events = null;
    await controller?.close();
  }

  WatchTransportEvent? _parseEvent(Object? payload) {
    if (payload is! Map) {
      return null;
    }
    switch (payload[WatchTransportChannelContract.eventType]) {
      case WatchTransportChannelContract.eventLinkStatusChanged:
        return WatchTransportEvent.linkStatusChanged(
          WatchLinkStatus.fromJson(
            payload[WatchTransportChannelContract.eventLinkStatus],
          ),
        );
      case WatchTransportChannelContract.eventHandoffAvailable:
        return const WatchTransportEvent.handoffAvailable();
      case WatchTransportChannelContract.eventWatchInfoChanged:
        return const WatchTransportEvent.watchInfoChanged();
      case WatchTransportChannelContract.eventWearApkProgress:
        final rawProgress =
            payload[WatchTransportChannelContract.eventProgress];
        if (rawProgress is num) {
          return WatchTransportEvent.wearApkProgress(
            rawProgress.toDouble().clamp(0.0, 1.0),
          );
        }
        return null;
      default:
        return null;
    }
  }
}

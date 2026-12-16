import 'package:endurain/features/watch/models/watch_device_info.dart';
import 'package:endurain/features/watch/models/watch_fit_handoff.dart';
import 'package:endurain/features/watch/models/watch_health_handoff.dart';
import 'package:endurain/features/watch/models/watch_link_status.dart';
import 'package:endurain/features/watch/models/watch_session_handoff.dart';
import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';

/// Injectable seam between the phone and a paired companion watch.
///
/// ## Contract
/// - Implementations MUST NOT throw for an unsupported or unavailable
///   platform: return [WatchLinkStatus.unsupported] and an empty handoff list
///   instead, so callers never need a platform check.
/// - [drainPendingHandoffs], [drainPendingFitHandoffs], and
///   [drainPendingHealthHandoffs] are *reads*: the native side keeps a handoff
///   queued until acknowledged.
/// - Implementations MUST NEVER log coordinates or device identifiers.
abstract class WatchTransportAdapter {
  /// Push notifications from the native transport (link changes, pending
  /// handoffs). A broadcast stream; late subscribers do not replay history.
  Stream<WatchTransportEvent> get events;

  /// Current reachability of the paired companion watch.
  Future<WatchLinkStatus> linkStatus();

  /// Reads the paired Wear OS watch's installed version and OTA install
  /// readiness, or returns `null` when unavailable/unsupported.
  Future<WatchDeviceInfo?> watchInfo() async => null;

  /// Streams the verified Wear OS APK at [filePath] to the paired watch over
  /// the Wearable Data Layer `ChannelClient`.
  Future<void> pushWearApk(String filePath) async {
    throw UnsupportedError('Wear OS APK streaming is not supported.');
  }

  /// Returns every session the watch has handed over and that the phone has
  /// not yet acknowledged.
  Future<List<WatchSessionHandoff>> drainPendingHandoffs();

  /// Confirms that [sessionId] is durably stored on the phone, allowing the
  /// native side (and in turn the watch) to drop its copy.
  Future<void> acknowledgeHandoff(String sessionId);

  /// Returns every binary `.fit` session the watch has handed over and that
  /// the phone has not yet acknowledged.
  Future<List<WatchFitHandoff>> drainPendingFitHandoffs();

  /// Confirms that binary `.fit` session [sessionId] is durably stored on the
  /// phone, allowing the native side (and in turn the watch) to drop its copy.
  Future<void> acknowledgeFitHandoff(String sessionId);

  /// Returns every daily passive health batch queued from the watch.
  Future<List<WatchHealthHandoff>> drainPendingHealthHandoffs() async =>
      const <WatchHealthHandoff>[];

  /// Confirms that passive health data for [dayKey] has been synced.
  Future<void> acknowledgeHealthHandoff(String dayKey) async {}

  /// Sends [settings] to the paired watch, which keeps the latest and applies
  /// them to the next workout it records.
  Future<void> publishSettings(WatchSettings settings);

  /// Pushes a simplified breadcrumb route (`pointsJson` is a JSON array of
  /// `[lat, lon]` pairs) to the paired watch.
  Future<void> pushRoute({
    required String id,
    required String name,
    required String pointsJson,
  });

  /// Deletes a previously pushed breadcrumb route from the paired watch.
  Future<void> deleteRoute(String id);

  Future<void> dispose();
}

/// [WatchTransportAdapter] for platforms with no companion-watch support
/// (desktop, web, the test host runtime) and for builds whose native transport
/// is not present.
class UnsupportedWatchTransport implements WatchTransportAdapter {
  const UnsupportedWatchTransport();

  @override
  Stream<WatchTransportEvent> get events => const Stream.empty();

  @override
  Future<WatchLinkStatus> linkStatus() async => WatchLinkStatus.unsupported;

  @override
  Future<WatchDeviceInfo?> watchInfo() async => null;

  @override
  Future<void> pushWearApk(String filePath) async {
    throw UnsupportedError('Wear OS APK streaming is not supported.');
  }

  @override
  Future<List<WatchSessionHandoff>> drainPendingHandoffs() async =>
      const <WatchSessionHandoff>[];

  @override
  Future<void> acknowledgeHandoff(String sessionId) async {}

  @override
  Future<List<WatchFitHandoff>> drainPendingFitHandoffs() async =>
      const <WatchFitHandoff>[];

  @override
  Future<void> acknowledgeFitHandoff(String sessionId) async {}

  @override
  Future<List<WatchHealthHandoff>> drainPendingHealthHandoffs() async =>
      const <WatchHealthHandoff>[];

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
  Future<void> dispose() async {}
}

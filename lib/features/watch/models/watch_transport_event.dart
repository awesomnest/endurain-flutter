import 'package:endurain/features/watch/models/watch_link_status.dart';

/// Kinds of event the watch transport can push to the phone.
enum WatchTransportEventType {
  /// The reachability of the paired watch changed.
  linkStatusChanged,

  /// The native side holds at least one pending session handoff. The phone
  /// responds by calling `WatchTransportAdapter.drainPendingHandoffs`.
  handoffAvailable,

  /// The watch published updated version or OTA install status metadata.
  watchInfoChanged,

  /// Streaming `wear-release.apk` over `ChannelClient` advanced (`[0.0, 1.0]`).
  wearApkProgress,
}

/// A single event emitted by `WatchTransportAdapter.events`.
class WatchTransportEvent {
  const WatchTransportEvent._(this.type, this.linkStatus, this.progress);

  const WatchTransportEvent.linkStatusChanged(WatchLinkStatus status)
    : this._(WatchTransportEventType.linkStatusChanged, status, null);

  const WatchTransportEvent.handoffAvailable()
    : this._(WatchTransportEventType.handoffAvailable, null, null);

  const WatchTransportEvent.watchInfoChanged()
    : this._(WatchTransportEventType.watchInfoChanged, null, null);

  const WatchTransportEvent.wearApkProgress(double progress)
    : this._(WatchTransportEventType.wearApkProgress, null, progress);

  final WatchTransportEventType type;

  /// Set only for [WatchTransportEventType.linkStatusChanged].
  final WatchLinkStatus? linkStatus;

  /// Set only for [WatchTransportEventType.wearApkProgress].
  final double? progress;
}

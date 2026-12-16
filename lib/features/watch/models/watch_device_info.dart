import 'package:flutter/foundation.dart';

/// OTA self-update state reported by the paired Wear OS watch over
/// `/endurain/watch_info`.
enum WatchInstallState {
  idle,
  receiving,
  pendingConfirm,
  installed,
  permissionRequired,
  failed;

  /// Decodes the wire string written by `WatchProtocol.kt`.
  static WatchInstallState fromWire(Object? raw) {
    return switch (raw) {
      'receiving' => WatchInstallState.receiving,
      'pending_confirm' => WatchInstallState.pendingConfirm,
      'installed' => WatchInstallState.installed,
      'permission_required' => WatchInstallState.permissionRequired,
      'failed' => WatchInstallState.failed,
      _ => WatchInstallState.idle,
    };
  }
}

/// App version and OTA installation readiness reported by a paired Wear OS
/// watch over the Wearable Data Layer.
@immutable
class WatchDeviceInfo {
  const WatchDeviceInfo({
    required this.versionName,
    required this.versionCode,
    required this.canInstallPackages,
    required this.installState,
    this.versionLabel,
    this.installMessage,
  });

  /// Offset added to the Flutter build number in `android/wear/build.gradle.kts`.
  static const int wearVersionCodeOffset = 1000000;

  final String versionName;
  final int versionCode;
  final String? versionLabel;
  final bool canInstallPackages;
  final WatchInstallState installState;
  final String? installMessage;

  /// Extracted Flutter build number string (e.g. `'32'` from `1000032`).
  String get buildNumberString {
    if (versionCode > wearVersionCodeOffset) {
      return '${versionCode - wearVersionCodeOffset}';
    }
    if (versionCode > 0) {
      return '$versionCode';
    }
    return '';
  }

  /// Human-readable `<versionName>+<build>` label matching GitHub release tags.
  String get displayVersion {
    final explicit = versionLabel?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }
    final trimmedName = versionName.trim();
    if (trimmedName.isEmpty) {
      return '';
    }
    if (trimmedName.contains('+')) {
      return trimmedName;
    }
    final build = buildNumberString;
    return build.isEmpty ? trimmedName : '$trimmedName+$build';
  }

  /// Decodes the channel map returned by `WatchTransportChannel.watchInfo`.
  static WatchDeviceInfo? fromChannelMap(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final rawName = raw['versionName'];
    final versionName = rawName is String ? rawName.trim() : '';
    final rawCode = raw['versionCode'];
    final versionCode = rawCode is num ? rawCode.toInt() : 0;
    if (versionName.isEmpty && versionCode <= 0) {
      return null;
    }
    final rawLabel = raw['versionLabel'];
    final versionLabel = rawLabel is String && rawLabel.trim().isNotEmpty
        ? rawLabel.trim()
        : null;
    final canInstall = raw['canInstallPackages'] == true;
    final installState = WatchInstallState.fromWire(raw['installState']);
    final rawMessage = raw['installMessage'];
    final installMessage = rawMessage is String && rawMessage.trim().isNotEmpty
        ? rawMessage.trim()
        : null;

    return WatchDeviceInfo(
      versionName: versionName,
      versionCode: versionCode,
      versionLabel: versionLabel,
      canInstallPackages: canInstall,
      installState: installState,
      installMessage: installMessage,
    );
  }
}

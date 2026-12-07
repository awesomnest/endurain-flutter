import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform boundary for launching Android's package installer on a downloaded
/// release APK.
abstract interface class ApkInstallerAdapter {
  /// Whether the current platform supports in-app APK installation.
  bool get isSupported;

  /// Returns `true` when Android allows this app to request package installs.
  Future<bool> canInstallPackages();

  /// Opens Android's "Install unknown apps" settings page for this app.
  Future<void> openInstallPermissionSettings();

  /// Hands the APK at [filePath] to Android's package installer.
  Future<void> installApk(String filePath);
}

/// [ApkInstallerAdapter] backed by the Android `AppUpdaterChannel`.
class MethodChannelApkInstaller implements ApkInstallerAdapter {
  MethodChannelApkInstaller({MethodChannel? channel, bool? isAndroidOverride})
    : _channel = channel ?? const MethodChannel(channelName),
      _isAndroidOverride = isAndroidOverride;

  static const String channelName = 'com.endurain.endurain/app_updater';

  final MethodChannel _channel;
  final bool? _isAndroidOverride;

  @override
  bool get isSupported =>
      _isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  @override
  Future<bool> canInstallPackages() async {
    if (!isSupported) {
      return false;
    }
    final allowed = await _channel.invokeMethod<bool>('canInstallPackages');
    return allowed ?? false;
  }

  @override
  Future<void> openInstallPermissionSettings() async {
    if (!isSupported) {
      return;
    }
    await _channel.invokeMethod<void>('openInstallPermissionSettings');
  }

  @override
  Future<void> installApk(String filePath) async {
    if (!isSupported) {
      throw UnsupportedError(
        'In-app APK installation is only supported on Android.',
      );
    }
    await _channel.invokeMethod<void>('installApk', <String, String>{
      'filePath': filePath,
    });
  }
}

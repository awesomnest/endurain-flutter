import 'package:flutter/services.dart';

/// Platform abstraction for picking one or more local photos without
/// requesting broad storage permissions (Android Photo Picker).
abstract interface class MediaPickerAdapter {
  /// Opens the native multi-image picker and returns temporary local file paths
  /// for each chosen photo, or an empty list if cancelled.
  Future<List<String>> pickImages();
}

/// Default [MediaPickerAdapter] backed by the Android `MediaPickerChannel`
/// (`com.endurain.endurain/media_picker`).
class MethodChannelMediaPicker implements MediaPickerAdapter {
  const MethodChannelMediaPicker({
    MethodChannel channel = const MethodChannel(channelName),
  }) : _channel = channel;

  static const String channelName = 'com.endurain.endurain/media_picker';

  final MethodChannel _channel;

  @override
  Future<List<String>> pickImages() async {
    try {
      final result = await _channel.invokeListMethod<String>('pickImages');
      if (result == null) {
        return const <String>[];
      }
      return List<String>.unmodifiable(
        result.where((path) => path.trim().isNotEmpty),
      );
    } on MissingPluginException {
      return const <String>[];
    } on PlatformException {
      return const <String>[];
    }
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Metadata for a document copied into the app's temporary cache by the native
/// document picker.
@immutable
class PickedDocument {
  const PickedDocument({
    required this.path,
    required this.name,
    required this.sizeBytes,
  });

  final String path;
  final String name;
  final int sizeBytes;
}

/// Platform abstraction for selecting a local document (`.zip`, `.csv`, etc.)
/// through the system document picker without broad storage permissions.
abstract interface class DocumentPickerAdapter {
  /// Opens the native document picker filtered by [mimeTypes] and returns the
  /// copied temporary file metadata, or `null` if cancelled.
  Future<PickedDocument?> pickFile({required List<String> mimeTypes});
}

/// Default [DocumentPickerAdapter] backed by the Android `DocumentPickerChannel`
/// (`com.endurain.endurain/document_picker`).
class DocumentPickerService implements DocumentPickerAdapter {
  const DocumentPickerService({
    MethodChannel channel = const MethodChannel(channelName),
  }) : _channel = channel;

  static const String channelName = 'com.endurain.endurain/document_picker';
  static const String pickFileMethod = 'pickFile';

  /// MIME types accepted when selecting a `.zip` archive.
  static const List<String> zipMimeTypes = <String>[
    'application/zip',
    'application/x-zip-compressed',
    'application/octet-stream',
  ];

  /// MIME types accepted when selecting a `.csv` export file.
  static const List<String> csvMimeTypes = <String>[
    'text/csv',
    'text/comma-separated-values',
    'text/plain',
  ];

  final MethodChannel _channel;

  @override
  Future<PickedDocument?> pickFile({required List<String> mimeTypes}) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        pickFileMethod,
        <String, Object>{'mimeTypes': mimeTypes},
      );
      if (raw == null) return null;
      final path = raw['path'];
      final name = raw['name'];
      final size = raw['size'];
      if (path is! String || path.trim().isEmpty) {
        return null;
      }
      final resolvedName = (name is String && name.trim().isNotEmpty)
          ? name.trim()
          : path.split('/').last;
      final resolvedSize = size is int
          ? size
          : (size is num ? size.toInt() : 0);
      return PickedDocument(
        path: path,
        name: resolvedName,
        sizeBytes: resolvedSize,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

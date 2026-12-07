import 'dart:async';
import 'dart:io';

import 'package:endurain/core/diagnostics/diagnostics_service.dart';
import 'package:endurain/core/utils/single_flight.dart';
import 'package:endurain/features/activity/models/activity_type.dart';
import 'package:endurain/features/activity/models/local_activity_record.dart';
import 'package:endurain/features/activity/repositories/local_activity_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Staged workout file received from the OS share sheet (`.fit`, `.gpx`,
/// `.tcx`) waiting in the native inbox to be ingested into
/// [LocalActivityRepository].
@immutable
class SharedActivityFile {
  const SharedActivityFile({
    required this.id,
    required this.fileName,
    required this.extension,
    required this.filePath,
    required this.receivedAt,
    this.bytes,
  });

  final String id;
  final String fileName;
  final String extension;
  final String filePath;
  final DateTime receivedAt;

  /// Optional in-memory bytes used by unit tests; when `null`, bytes are read
  /// directly from [filePath].
  final Uint8List? bytes;
}

/// Platform seam for draining and removing shared workout files staged by the
/// Android `ACTION_SEND` share receiver.
abstract interface class SharedFileChannelAdapter {
  /// Fires whenever the native side stages a new shared file.
  Stream<void> get onSharedFileAvailable;

  /// Returns all staged shared files currently waiting in the native inbox.
  Future<List<SharedActivityFile>> drainSharedFiles();

  /// Deletes a staged shared file from the native inbox after ingestion.
  Future<void> deleteSharedFile(String id);

  Future<void> dispose();
}

/// No-op [SharedFileChannelAdapter] for platforms without a share receiver.
class UnsupportedSharedFileAdapter implements SharedFileChannelAdapter {
  const UnsupportedSharedFileAdapter();

  @override
  Stream<void> get onSharedFileAvailable => const Stream<void>.empty();

  @override
  Future<List<SharedActivityFile>> drainSharedFiles() async =>
      const <SharedActivityFile>[];

  @override
  Future<void> deleteSharedFile(String id) async {}

  @override
  Future<void> dispose() async {}
}

/// [SharedFileChannelAdapter] backed by the Android `endurain/shared_files/*`
/// MethodChannel and EventChannel.
class MethodChannelSharedFileAdapter implements SharedFileChannelAdapter {
  MethodChannelSharedFileAdapter({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel = methodChannel ?? _defaultMethodChannel,
       _eventChannel = eventChannel ?? _defaultEventChannel;

  static const MethodChannel _defaultMethodChannel = MethodChannel(
    'endurain/shared_files/methods',
  );
  static const EventChannel _defaultEventChannel = EventChannel(
    'endurain/shared_files/events',
  );

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  StreamController<void>? _events;
  StreamSubscription<dynamic>? _nativeSubscription;
  bool _disposed = false;

  @override
  Stream<void> get onSharedFileAvailable {
    if (_disposed) {
      return const Stream<void>.empty();
    }
    final existing = _events;
    if (existing != null) {
      return existing.stream;
    }
    _events = StreamController<void>.broadcast();
    _nativeSubscription = _eventChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is Map && event['type'] == 'sharedFileAvailable') {
          final sink = _events;
          if (sink != null && !sink.isClosed) {
            sink.add(null);
          }
        }
      },
      onError: (Object error) {
        if (error is MissingPluginException) {
          return;
        }
      },
    );
    return _events!.stream;
  }

  @override
  Future<List<SharedActivityFile>> drainSharedFiles() async {
    try {
      final raw = await _methodChannel.invokeMethod<List<Object?>>(
        'drainSharedFiles',
      );
      if (raw == null || raw.isEmpty) {
        return const <SharedActivityFile>[];
      }
      final result = <SharedActivityFile>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['id'];
        final fileName = item['fileName'];
        final extension = item['extension'];
        final filePath = item['filePath'];
        final receivedAtRaw = item['receivedAt'];
        if (id is! String ||
            id.isEmpty ||
            extension is! String ||
            filePath is! String ||
            filePath.isEmpty) {
          continue;
        }
        final receivedAt = receivedAtRaw is String
            ? (DateTime.tryParse(receivedAtRaw)?.toUtc() ??
                  DateTime.now().toUtc())
            : DateTime.now().toUtc();
        result.add(
          SharedActivityFile(
            id: id,
            fileName: fileName is String && fileName.isNotEmpty
                ? fileName
                : '$id$extension',
            extension: extension.toLowerCase(),
            filePath: filePath,
            receivedAt: receivedAt,
          ),
        );
      }
      return result;
    } on MissingPluginException {
      return const <SharedActivityFile>[];
    }
  }

  @override
  Future<void> deleteSharedFile(String id) async {
    try {
      await _methodChannel.invokeMethod<void>(
        'deleteSharedFile',
        <String, Object?>{'id': id},
      );
    } on MissingPluginException {
      // Inert where no native receiver is registered.
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _nativeSubscription?.cancel();
    _nativeSubscription = null;
    await _events?.close();
    _events = null;
  }
}

/// Drains `.fit`, `.gpx`, and `.tcx` files shared into Endurain via Android's
/// share sheet, persists each as a pending [LocalActivityRecord], triggers the
/// upload queue, and deletes the staged inbox file.
class SharedFileIngestionService {
  SharedFileIngestionService({
    required SharedFileChannelAdapter adapter,
    required LocalActivityRepository repository,
    Future<void> Function()? onActivitiesIngested,
    DiagnosticsRecorder? diagnostics,
    DateTime Function()? now,
  }) : _adapter = adapter,
       _repository = repository,
       _onActivitiesIngested = onActivitiesIngested,
       _diagnostics = diagnostics ?? const NoopDiagnosticsRecorder(),
       _now = now ?? DateTime.now {
    _eventSubscription = _adapter.onSharedFileAvailable.listen(
      (_) => unawaited(drainPendingFiles()),
      onError: (_) {},
    );
  }

  static const Set<String> _supportedExtensions = <String>{
    '.fit',
    '.gpx',
    '.tcx',
  };
  static const int _maxFileBytes = 32 * 1024 * 1024;

  final SharedFileChannelAdapter _adapter;
  final LocalActivityRepository _repository;
  final Future<void> Function()? _onActivitiesIngested;
  final DiagnosticsRecorder _diagnostics;
  final DateTime Function() _now;

  StreamSubscription<void>? _eventSubscription;
  bool _disposed = false;

  late final SingleFlight<int> _drainFlight = SingleFlight<int>(
    pass: _drainOnce,
    combine: (total, next) => total + next,
    canContinue: () => !_disposed,
  );

  /// Drains all staged shared workout files and queues them for upload.
  ///
  /// Single-flight and never throws: a failed file stays staged for retry.
  Future<int> drainPendingFiles() => _drainFlight.run();

  Future<int> _drainOnce() async {
    final List<SharedActivityFile> files;
    try {
      files = await _adapter.drainSharedFiles();
    } catch (error) {
      _diagnostics.recordBreadcrumbSync(
        DiagnosticsEvents.sharedActivityIngestFailed,
        details: {'stage': 'drain', 'type': error.runtimeType.toString()},
      );
      return 0;
    }

    var ingestedCount = 0;
    for (final file in files) {
      if (_disposed) break;
      final ingested = await _ingestOne(file);
      if (ingested) {
        ingestedCount++;
      }
    }

    if (ingestedCount > 0 && !_disposed) {
      try {
        await _onActivitiesIngested?.call();
      } catch (_) {
        // Upload queue handles and records its own errors.
      }
    }
    return ingestedCount;
  }

  Future<bool> _ingestOne(SharedActivityFile file) async {
    final ext = _resolveExtension(file);
    if (ext == null) {
      await _deleteSafely(file.id);
      return false;
    }

    final localActivityId = _localActivityIdFor(file.id);
    try {
      final existing = await _repository.get(localActivityId);
      if (existing != null) {
        await _deleteSafely(file.id);
        return false;
      }

      final bytes = await _readBytes(file);
      if (bytes == null || bytes.isEmpty || bytes.length > _maxFileBytes) {
        await _deleteSafely(file.id);
        return false;
      }

      final storedFileName = await _repository.writeActivityFileBytes(
        id: localActivityId,
        bytes: bytes,
        extension: ext,
      );
      final timestamp = file.receivedAt.toUtc();
      final nowUtc = _now().toUtc();
      final record = LocalActivityRecord(
        id: localActivityId,
        activityType: ActivityType.other,
        startedAt: timestamp,
        endedAt: timestamp,
        elapsedDurationSeconds: 0,
        distanceMeters: 0,
        pointCount: 0,
        gpxFileName: storedFileName,
        uploadStatus: LocalActivityUploadStatus.pending,
        createdAt: nowUtc,
        updatedAt: nowUtc,
      );
      await _repository.upsert(record);
      await _deleteSafely(file.id);

      _diagnostics.recordBreadcrumbSync(
        DiagnosticsEvents.sharedActivityIngested,
        details: {'format': ext.substring(1), 'bytes': bytes.length},
      );
      return true;
    } catch (error) {
      _diagnostics.recordBreadcrumbSync(
        DiagnosticsEvents.sharedActivityIngestFailed,
        details: {
          'format': ext.substring(1),
          'type': error.runtimeType.toString(),
        },
      );
      return false;
    }
  }

  Future<Uint8List?> _readBytes(SharedActivityFile file) async {
    if (file.bytes != null) {
      return file.bytes;
    }
    final diskFile = File(file.filePath);
    try {
      final length = await diskFile.length();
      if (length <= 0 || length > _maxFileBytes) {
        return null;
      }
      return await diskFile.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  Future<void> _deleteSafely(String id) async {
    try {
      await _adapter.deleteSharedFile(id);
    } catch (_) {
      // Best-effort: duplicate check prevents double-import if deletion fails.
    }
  }

  static String? _resolveExtension(SharedActivityFile file) {
    final ext = file.extension.toLowerCase();
    if (_supportedExtensions.contains(ext)) {
      return ext;
    }
    final lowerName = file.fileName.toLowerCase();
    for (final candidate in _supportedExtensions) {
      if (lowerName.endsWith(candidate)) {
        return candidate;
      }
    }
    return null;
  }

  static String _localActivityIdFor(String sharedId) {
    final safe = sharedId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return 'shared_${safe.isEmpty ? 'file' : safe}';
  }

  Future<void> dispose() async {
    _disposed = true;
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    await _adapter.dispose();
  }
}

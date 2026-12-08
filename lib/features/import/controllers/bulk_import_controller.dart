import 'dart:async';
import 'dart:io';

import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/features/import/models/import_models.dart';
import 'package:endurain/features/import/services/bulk_import_service.dart';
import 'package:endurain/features/import/services/document_picker_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// State and orchestration for Bulk Imports (archive upload, server-folder
/// import, Strava gear CSV upload, and live 3-second job progress polling).
class BulkImportController extends SafeNotifier {
  BulkImportController({
    required BulkImportService service,
    required DocumentPickerAdapter documentPicker,
    Duration pollInterval = const Duration(seconds: 3),
    Future<void> Function(String path)? deleteTempFile,
  }) : _service = service,
       _documentPicker = documentPicker,
       _pollInterval = pollInterval,
       _deleteTempFile = deleteTempFile ?? _defaultDeleteTempFile;

  final BulkImportService _service;
  final DocumentPickerAdapter _documentPicker;
  final Duration _pollInterval;
  final Future<void> Function(String path) _deleteTempFile;

  Timer? _pollTimer;
  bool _isPollInFlight = false;

  BulkImportJob? _activeJob;
  bool _isLoading = false;
  bool _isUploading = false;
  bool _isImportingGear = false;
  String? _uploadingFilename;
  String? _statusMessage;
  String? _errorMessage;

  BulkImportJob? get activeJob => _activeJob;
  bool get isLoading => _isLoading;
  bool get isUploading => _isUploading;
  bool get isImportingGear => _isImportingGear;
  String? get uploadingFilename => _uploadingFilename;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;

  /// Whether any upload, folder trigger, or CSV import is currently in flight.
  bool get isBusy => _isUploading || _isImportingGear;

  /// Whether a bulk-import background job is currently queued or running.
  bool get hasRunningJob => _activeJob?.isActive ?? false;

  /// Loads the most recent bulk-import job and resumes polling if active.
  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notify();
    try {
      final latest = await _service.getLatestBulkImportJob();
      if (isDisposed) return;
      _activeJob = latest;
      if (latest != null && latest.isActive) {
        _startPolling();
      } else {
        _stopPolling();
      }
    } catch (error) {
      if (isDisposed) return;
      _errorMessage = _formatError(error, 'Could not load import status');
    } finally {
      _isLoading = false;
      notify();
    }
  }

  /// Opens the native picker for a `.zip` archive, uploads it for [source],
  /// starts live job polling, and deletes the temporary cached file afterwards.
  Future<bool> pickAndUploadArchive(BulkImportSource source) async {
    if (_isUploading) return false;
    final picked = await _documentPicker.pickFile(
      mimeTypes: DocumentPickerService.zipMimeTypes,
    );
    if (picked == null || isDisposed) return false;

    _isUploading = true;
    _uploadingFilename = picked.name;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      final job = await _service.uploadArchive(
        filePath: picked.path,
        filename: picked.name,
        source: source,
      );
      if (isDisposed) return false;
      _activeJob = job;
      _statusMessage = picked.sizeBytes > 0
          ? 'Queued ${picked.name} (${_formatBytes(picked.sizeBytes)}) for import.'
          : 'Queued ${picked.name} for import.';
      if (job.isActive) {
        _startPolling();
      } else {
        _stopPolling();
      }
      return true;
    } catch (error) {
      if (isDisposed) return false;
      _errorMessage = _formatError(error, 'Archive upload failed');
      return false;
    } finally {
      await _cleanupTempFile(picked.path);
      _isUploading = false;
      _uploadingFilename = null;
      notify();
    }
  }

  /// Triggers a bulk import from the caller's server-side directory for [source].
  Future<bool> triggerFolderImport(BulkImportSource source) async {
    if (_isUploading) return false;
    _isUploading = true;
    _uploadingFilename = null;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      final job = await _service.triggerFolderImport(source);
      if (isDisposed) return false;
      _activeJob = job;
      _statusMessage = 'Started server folder import (${source.label}).';
      if (job.isActive) {
        _startPolling();
      } else {
        _stopPolling();
      }
      return true;
    } catch (error) {
      if (isDisposed) return false;
      _errorMessage = _formatError(error, 'Server folder import failed');
      return false;
    } finally {
      _isUploading = false;
      notify();
    }
  }

  /// Opens the native picker for a Strava `bikes.csv` or `shoes.csv`, uploads
  /// it, and removes the temporary cached file in `finally`.
  Future<int?> pickAndImportStravaGearCsv(GearImportType gearType) async {
    if (_isImportingGear) return null;
    final picked = await _documentPicker.pickFile(
      mimeTypes: DocumentPickerService.csvMimeTypes,
    );
    if (picked == null || isDisposed) return null;

    _isImportingGear = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      final imported = await _service.importStravaGearCsv(
        filePath: picked.path,
        filename: picked.name,
        gearType: gearType,
      );
      if (isDisposed) return null;
      _statusMessage =
          'Imported $imported ${gearType.label.toLowerCase()} from ${picked.name}.';
      return imported;
    } catch (error) {
      if (isDisposed) return null;
      _errorMessage = _formatError(
        error,
        'Could not import ${gearType.defaultFilename}',
      );
      return null;
    } finally {
      await _cleanupTempFile(picked.path);
      _isImportingGear = false;
      notify();
    }
  }

  /// Polls the active job once immediately (useful on pull-to-refresh or tests).
  Future<void> pollNow() async {
    final job = _activeJob;
    if (job == null || job.isTerminal || _isPollInFlight || isDisposed) return;
    _isPollInFlight = true;
    try {
      final updated = await _service.getJobStatus(job.id);
      if (isDisposed) return;
      _activeJob = updated;
      if (updated.isTerminal) {
        _stopPolling();
        if (updated.isSucceeded) {
          final done = updated.filesDone ?? 0;
          final failed = updated.filesFailed ?? 0;
          _statusMessage = failed > 0
              ? 'Import finished: $done imported, $failed failed.'
              : 'Import completed: $done activities imported.';
        } else if (updated.isFailed) {
          _errorMessage = updated.errorCode != null
              ? 'Import failed (${updated.errorCode}).'
              : 'Import failed.';
        }
      }
      notify();
    } catch (_) {
      // Transient polling failures keep the timer alive for the next tick.
    } finally {
      _isPollInFlight = false;
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) {
      unawaited(pollNow());
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _cleanupTempFile(String path) async {
    try {
      await _deleteTempFile(path);
    } catch (_) {
      // Best-effort cleanup of temp cache file.
    }
  }

  static Future<void> _defaultDeleteTempFile(String path) async {
    final file = File(path);
    if (file.existsSync()) {
      file.deleteSync();
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }

  String _formatError(Object error, String fallback) {
    if (error is AppException) {
      final detail = error.details?.trim();
      if (detail != null && detail.isNotEmpty) {
        return detail;
      }
    }
    return fallback;
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}

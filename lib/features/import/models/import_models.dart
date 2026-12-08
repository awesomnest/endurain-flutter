import 'package:endurain/core/utils/json_parsing.dart';
import 'package:flutter/foundation.dart';

/// Archive or server-folder layout supported by the bulk-import endpoints.
enum BulkImportSource {
  strava('strava', 'Strava Export'),
  generic('generic', 'Generic Archive');

  const BulkImportSource(this.apiValue, this.label);

  /// Wire value passed in the `?source=` query parameter.
  final String apiValue;

  /// Human-readable display label.
  final String label;
}

/// Strava CSV export file type accepted by `POST /api/v1/strava/import/gear`.
enum GearImportType {
  bike('bike', 'bikes.csv', 'Bikes'),
  shoes('shoes', 'shoes.csv', 'Shoes');

  const GearImportType(this.apiValue, this.defaultFilename, this.label);

  /// Wire value passed in the `?gear_type=` query parameter.
  final String apiValue;

  /// Default Strava export CSV filename.
  final String defaultFilename;

  /// Human-readable plural label.
  final String label;
}

/// Snapshot of an `activity_bulk_import` background job from `/api/v1/jobs`.
@immutable
class BulkImportJob {
  const BulkImportJob({
    required this.id,
    required this.status,
    this.filename,
    this.importSource,
    this.filesTotal,
    this.filesDone,
    this.filesFailed,
    this.errorCode,
  });

  final String id;
  final String status;
  final String? filename;
  final String? importSource;
  final int? filesTotal;
  final int? filesDone;
  final int? filesFailed;
  final String? errorCode;

  /// Whether the job has reached a final state (`succeeded` or `failed`).
  bool get isTerminal => status == 'succeeded' || status == 'failed';

  /// Whether the job is still queued or actively running.
  bool get isActive => !isTerminal;

  /// Whether the job ended in failure.
  bool get isFailed => status == 'failed';

  /// Whether the job ended in success (possibly with per-file failures).
  bool get isSucceeded => status == 'succeeded';

  /// Total files processed so far (`filesDone + filesFailed`).
  int get filesProcessed => (filesDone ?? 0) + (filesFailed ?? 0);

  /// Whether the job succeeded but skipped/failed one or more files.
  bool get hasPartialFailures => isSucceeded && (filesFailed ?? 0) > 0;

  /// Completion ratio in `[0.0, 1.0]`, or `null` while total is not yet known.
  double? get progress {
    final total = filesTotal;
    if (total == null || total <= 0) return null;
    return (filesProcessed / total).clamp(0.0, 1.0);
  }

  /// Human-readable label for the current job state.
  String get statusLabel {
    return switch (status) {
      'queued' => 'Queued',
      'running' => 'Importing',
      'succeeded' => hasPartialFailures ? 'Completed with Warnings' : 'Completed',
      'failed' => 'Failed',
      _ => status,
    };
  }

  factory BulkImportJob.fromJson(Map<String, dynamic> json) {
    return BulkImportJob(
      id: jsonRequiredString(json['id'], 'id'),
      status: jsonString(json['status']) ?? 'queued',
      filename: jsonString(json['filename']),
      importSource: jsonString(json['import_source']),
      filesTotal: jsonInt(json['files_total']),
      filesDone: jsonInt(json['files_done']),
      filesFailed: jsonInt(json['files_failed']),
      errorCode: jsonString(json['error_code']),
    );
  }
}

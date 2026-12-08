import 'dart:convert';

import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/features/import/controllers/bulk_import_controller.dart';
import 'package:endurain/features/import/models/import_models.dart';
import 'package:endurain/features/import/screens/bulk_import_screen.dart';
import 'package:endurain/features/import/services/bulk_import_service.dart';
import 'package:endurain/features/import/services/document_picker_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

class _FakeBulkImportApiClient extends ApiClient {
  final List<String> calls = <String>[];
  String? lastIdempotencyKey;
  Duration? lastTimeout;
  String? lastUploadField;
  http.StreamedResponse Function(String endpoint)? onUpload;
  Map<String, dynamic> Function(String endpoint)? onGet;
  Map<String, dynamic> Function(String endpoint)? onPost;

  @override
  Future<http.StreamedResponse> uploadFile(
    String endpoint,
    String filePath,
    String fieldName, {
    String method = 'POST',
    Duration? timeout,
    String? idempotencyKey,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('UPLOAD $endpoint');
    lastUploadField = fieldName;
    lastIdempotencyKey = idempotencyKey;
    lastTimeout = timeout;
    if (onUpload != null) return onUpload!(endpoint);
    return _jsonStreamed(202, <String, dynamic>{
      'id': 'job-upload-1',
      'status': 'queued',
      'filename': 'export.zip',
      'import_source': 'strava',
      'files_total': 10,
      'files_done': 0,
      'files_failed': 0,
    });
  }

  @override
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('GET $endpoint');
    if (onGet != null) return onGet!(endpoint);
    return <String, dynamic>{'items': <Object>[]};
  }

  @override
  Future<Map<String, dynamic>> postJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    calls.add('POST $endpoint');
    if (onPost != null) return onPost!(endpoint);
    return <String, dynamic>{
      'id': 'job-folder-1',
      'status': 'queued',
      'import_source': 'generic',
    };
  }
}

class _FakeDocumentPicker implements DocumentPickerAdapter {
  PickedDocument? nextResult;
  List<String>? lastMimeTypes;

  @override
  Future<PickedDocument?> pickFile({required List<String> mimeTypes}) async {
    lastMimeTypes = mimeTypes;
    return nextResult;
  }
}

http.StreamedResponse _jsonStreamed(
  int statusCode,
  Map<String, dynamic> body, {
  Map<String, String> headers = const <String, String>{},
}) {
  final bytes = utf8.encode(jsonEncode(body));
  return http.StreamedResponse(
    Stream<List<int>>.value(bytes),
    statusCode,
    headers: headers,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DocumentPickerService', () {
    const channel = MethodChannel(DocumentPickerService.channelName);

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('parses picked document metadata from method channel', () async {
      List<Object?>? capturedMimes;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'pickFile');
            final args = call.arguments as Map<Object?, Object?>;
            capturedMimes = args['mimeTypes'] as List<Object?>?;
            return <String, Object>{
              'path': '/tmp/picked_import/strava.zip',
              'name': 'strava.zip',
              'size': 2048,
            };
          });

      const picker = DocumentPickerService();
      final doc = await picker.pickFile(
        mimeTypes: DocumentPickerService.zipMimeTypes,
      );

      expect(capturedMimes, DocumentPickerService.zipMimeTypes);
      expect(doc, isNotNull);
      expect(doc!.path, '/tmp/picked_import/strava.zip');
      expect(doc.name, 'strava.zip');
      expect(doc.sizeBytes, 2048);
    });

    test('returns null when user cancels picker', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => null);

      const picker = DocumentPickerService();
      final doc = await picker.pickFile(
        mimeTypes: DocumentPickerService.csvMimeTypes,
      );
      expect(doc, isNull);
    });
  });

  group('BulkImportService', () {
    test('uploadArchive uses source, Idempotency-Key, and 20m timeout', () async {
      final api = _FakeBulkImportApiClient();
      final service = BulkImportService(
        apiClient: api,
        generateIdempotencyKey: () => 'idem-123',
      );

      final job = await service.uploadArchive(
        filePath: '/tmp/strava.zip',
        filename: 'strava.zip',
        source: BulkImportSource.strava,
      );

      expect(api.calls, ['UPLOAD /api/v1/activities/bulk-import?source=strava']);
      expect(api.lastUploadField, 'file');
      expect(api.lastIdempotencyKey, 'idem-123');
      expect(api.lastTimeout, const Duration(minutes: 20));
      expect(job.id, 'job-upload-1');
      expect(job.isActive, isTrue);
    });

    test('uploadArchive recovers existing job on 409 conflict', () async {
      final api = _FakeBulkImportApiClient();
      api.onUpload = (_) => _jsonStreamed(
        409,
        <String, dynamic>{'detail': 'Already running', 'job_id': 'job-99'},
      );
      api.onGet = (endpoint) {
        expect(endpoint, '/api/v1/jobs/job-99');
        return <String, dynamic>{
          'id': 'job-99',
          'status': 'running',
          'files_total': 20,
          'files_done': 8,
          'files_failed': 1,
        };
      };

      final service = BulkImportService(apiClient: api);
      final job = await service.uploadArchive(
        filePath: '/tmp/a.zip',
        filename: 'a.zip',
        source: BulkImportSource.generic,
      );

      expect(job.id, 'job-99');
      expect(job.filesDone, 8);
      expect(job.filesFailed, 1);
      expect(job.progress, closeTo(0.45, 0.001));
    });

    test('importStravaGearCsv uploads with gear_type and returns count', () async {
      final api = _FakeBulkImportApiClient()
        ..onUpload = (_) =>
            _jsonStreamed(200, <String, dynamic>{'imported': 4});
      final service = BulkImportService(apiClient: api);

      final count = await service.importStravaGearCsv(
        filePath: '/tmp/bikes.csv',
        filename: 'bikes.csv',
        gearType: GearImportType.bike,
      );

      expect(api.calls, ['UPLOAD /api/v1/strava/import/gear?gear_type=bike']);
      expect(count, 4);
    });
  });

  group('BulkImportController', () {
    test('uploads archive, cleans up temp file, and polls to partial success', () async {
      var pollCount = 0;
      final deletedPaths = <String>[];
      final api = _FakeBulkImportApiClient()
        ..onGet = (endpoint) {
          if (endpoint.contains('kind=activity_bulk_import')) {
            return <String, dynamic>{'items': <Object>[]};
          }
          pollCount++;
          return <String, dynamic>{
            'id': 'job-upload-1',
            'status': pollCount >= 1 ? 'succeeded' : 'running',
            'filename': 'export.zip',
            'import_source': 'strava',
            'files_total': 10,
            'files_done': 8,
            'files_failed': 2,
          };
        };

      final picker = _FakeDocumentPicker()
        ..nextResult = const PickedDocument(
          path: '/tmp/picked_import/export.zip',
          name: 'export.zip',
          sizeBytes: 4096,
        );
      final controller = BulkImportController(
        service: BulkImportService(apiClient: api),
        documentPicker: picker,
        pollInterval: const Duration(hours: 1),
        deleteTempFile: (path) async => deletedPaths.add(path),
      );
      addTearDown(controller.dispose);

      await controller.load();
      final ok = await controller.pickAndUploadArchive(BulkImportSource.strava);
      expect(ok, isTrue);
      expect(deletedPaths, ['/tmp/picked_import/export.zip']);
      expect(controller.hasRunningJob, isTrue);

      await controller.pollNow();
      expect(controller.activeJob?.isSucceeded, isTrue);
      expect(controller.activeJob?.hasPartialFailures, isTrue);
      expect(controller.statusMessage, contains('8 imported, 2 failed'));
    });

    test('imports gear CSV and cleans up cached file', () async {
      final deletedPaths = <String>[];
      final api = _FakeBulkImportApiClient()
        ..onUpload = (_) =>
            _jsonStreamed(200, <String, dynamic>{'imported': 3});
      final picker = _FakeDocumentPicker()
        ..nextResult = const PickedDocument(
          path: '/tmp/picked_import/shoes.csv',
          name: 'shoes.csv',
          sizeBytes: 512,
        );
      final controller = BulkImportController(
        service: BulkImportService(apiClient: api),
        documentPicker: picker,
        deleteTempFile: (path) async => deletedPaths.add(path),
      );
      addTearDown(controller.dispose);

      final count = await controller.pickAndImportStravaGearCsv(
        GearImportType.shoes,
      );
      expect(count, 3);
      expect(deletedPaths, ['/tmp/picked_import/shoes.csv']);
      expect(controller.statusMessage, contains('Imported 3 shoes'));
    });
  });

  testWidgets('BulkImportScreen renders progress, Strava, and Generic cards', (
    tester,
  ) async {
    final api = _FakeBulkImportApiClient()
      ..onGet = (_) => <String, dynamic>{
        'items': <Object>[
          <String, dynamic>{
            'id': 'job-done-1',
            'status': 'succeeded',
            'filename': 'strava-2026.zip',
            'import_source': 'strava',
            'files_total': 12,
            'files_done': 10,
            'files_failed': 2,
          },
        ],
      };

    final controller = BulkImportController(
      service: BulkImportService(apiClient: api),
      documentPicker: _FakeDocumentPicker(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: BulkImportScreen(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bulk Imports'), findsOneWidget);
    expect(find.text('Import Job Progress'), findsOneWidget);
    expect(find.text('Completed with Warnings'), findsOneWidget);
    expect(find.text('Imported: 10'), findsOneWidget);
    expect(find.text('Failed: 2'), findsOneWidget);
    expect(find.text('Total: 12'), findsOneWidget);
    expect(find.text('Strava Export'), findsOneWidget);
    expect(find.text('Upload bikes.csv'), findsOneWidget);
    expect(find.text('Upload shoes.csv'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Generic Bulk Import'), 200);
    expect(find.text('Generic Bulk Import'), findsOneWidget);
  });
}

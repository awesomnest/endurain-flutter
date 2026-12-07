import 'dart:async';
import 'dart:io';

import 'package:endurain/features/activity/models/local_activity_record.dart';
import 'package:endurain/features/activity/repositories/local_activity_repository.dart';
import 'package:endurain/features/activity/services/shared_file_ingestion_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/sqlite_local_activity_repository.dart';

class _FakeSharedFileAdapter implements SharedFileChannelAdapter {
  final StreamController<void> events = StreamController<void>.broadcast();
  final List<SharedActivityFile> pending = <SharedActivityFile>[];
  final List<String> deletedIds = <String>[];
  bool throwOnDrain = false;

  @override
  Stream<void> get onSharedFileAvailable => events.stream;

  @override
  Future<List<SharedActivityFile>> drainSharedFiles() async {
    if (throwOnDrain) {
      throw StateError('inbox failed');
    }
    return List<SharedActivityFile>.of(pending);
  }

  @override
  Future<void> deleteSharedFile(String id) async {
    deletedIds.add(id);
    pending.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> dispose() async {
    await events.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late LocalActivityRepository repository;
  late _FakeSharedFileAdapter adapter;
  late int uploadDrains;
  late SharedFileIngestionService service;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('shared_file_ingest_test');
    repository = createTestLocalActivityRepository(tempDir);
    adapter = _FakeSharedFileAdapter();
    uploadDrains = 0;
    service = SharedFileIngestionService(
      adapter: adapter,
      repository: repository,
      onActivitiesIngested: () async {
        uploadDrains++;
      },
      now: () => DateTime.utc(2026, 6, 15, 10, 0),
    );
  });

  tearDown(() async {
    await service.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('ingests .fit, .gpx, and .tcx files, queues upload, and deletes staged copies', () async {
    final fitDiskFile = File('${tempDir.path}/wahoo_ride.fit')
      ..writeAsBytesSync(<int>[
        0x0E,
        0x10,
        0x00,
        0x00,
        0,
        0,
        0,
        0,
        0x2E,
        0x46,
        0x49,
        0x54,
      ]);
    final gpxDiskFile = File('${tempDir.path}/trail_run.gpx')
      ..writeAsStringSync('<gpx version="1.1"></gpx>');
    final tcxDiskFile = File('${tempDir.path}/trainer.tcx')
      ..writeAsStringSync('<TrainingCenterDatabase/>');

    adapter.pending.addAll([
      SharedActivityFile(
        id: 'wahoo-1',
        fileName: 'wahoo_ride.fit',
        extension: '.fit',
        filePath: fitDiskFile.path,
        receivedAt: DateTime.utc(2026, 6, 15, 9, 30),
      ),
      SharedActivityFile(
        id: 'gpx-2',
        fileName: 'trail_run.gpx',
        extension: '.gpx',
        filePath: gpxDiskFile.path,
        receivedAt: DateTime.utc(2026, 6, 15, 9, 35),
      ),
      SharedActivityFile(
        id: 'tcx-3',
        fileName: 'trainer.tcx',
        extension: '',
        filePath: tcxDiskFile.path,
        receivedAt: DateTime.utc(2026, 6, 15, 9, 40),
      ),
    ]);

    final count = await service.drainPendingFiles();

    expect(count, 3);
    expect(uploadDrains, 1);
    expect(adapter.deletedIds, ['wahoo-1', 'gpx-2', 'tcx-3']);

    final fitRecord = await repository.get('shared_wahoo-1');
    final gpxRecord = await repository.get('shared_gpx-2');
    final tcxRecord = await repository.get('shared_tcx-3');

    expect(fitRecord?.gpxFileName, 'shared_wahoo-1.fit');
    expect(fitRecord?.uploadStatus, LocalActivityUploadStatus.pending);
    expect(await repository.hasGpx(fitRecord!), isTrue);

    expect(gpxRecord?.gpxFileName, 'shared_gpx-2.gpx');
    expect(await repository.hasGpx(gpxRecord!), isTrue);

    expect(tcxRecord?.gpxFileName, 'shared_tcx-3.tcx');
    expect(await repository.hasGpx(tcxRecord!), isTrue);
  });

  test('skips duplicates, unsupported extensions, empty files, and handles drain errors', () async {
    final emptyFile = File('${tempDir.path}/empty.fit')
      ..writeAsBytesSync(const []);
    adapter.pending.addAll([
      SharedActivityFile(
        id: 'dup-1',
        fileName: 'ride.fit',
        extension: '.fit',
        filePath: '/unused',
        receivedAt: DateTime.utc(2026, 6, 15),
        bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
      ),
      SharedActivityFile(
        id: 'bad-ext',
        fileName: 'photo.jpg',
        extension: '.jpg',
        filePath: '/unused',
        receivedAt: DateTime.utc(2026, 6, 15),
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
      ),
      SharedActivityFile(
        id: 'empty-1',
        fileName: 'empty.fit',
        extension: '.fit',
        filePath: emptyFile.path,
        receivedAt: DateTime.utc(2026, 6, 15),
      ),
    ]);

    expect(await service.drainPendingFiles(), 1);
    expect(uploadDrains, 1);

    // Re-delivering the same id is idempotent and deletes the staged file.
    adapter.pending.add(
      SharedActivityFile(
        id: 'dup-1',
        fileName: 'ride.fit',
        extension: '.fit',
        filePath: '/unused',
        receivedAt: DateTime.utc(2026, 6, 15),
        bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
      ),
    );
    expect(await service.drainPendingFiles(), 0);
    expect(uploadDrains, 1);

    adapter.throwOnDrain = true;
    expect(await service.drainPendingFiles(), 0);
  });

  test('reacts to onSharedFileAvailable stream events', () async {
    final ingested = Completer<void>();
    final streamAdapter = _FakeSharedFileAdapter();
    final streamService = SharedFileIngestionService(
      adapter: streamAdapter,
      repository: repository,
      onActivitiesIngested: () async {
        uploadDrains++;
        if (!ingested.isCompleted) {
          ingested.complete();
        }
      },
      now: () => DateTime.utc(2026, 6, 15, 10, 0),
    );
    addTearDown(streamService.dispose);

    streamAdapter.pending.add(
      SharedActivityFile(
        id: 'stream-1',
        fileName: 'wahoo.fit',
        extension: '.fit',
        filePath: '/unused',
        receivedAt: DateTime.utc(2026, 6, 15),
        bytes: Uint8List.fromList(<int>[9, 8, 7]),
      ),
    );

    streamAdapter.events.add(null);
    await ingested.future.timeout(const Duration(seconds: 5));

    expect(await repository.get('shared_stream-1'), isNotNull);
    expect(uploadDrains, 1);
  });

  test('MethodChannelSharedFileAdapter decodes channel responses and handles MissingPluginException', () async {
    const channel = MethodChannel('test/shared_files/methods');
    const eventChannel = EventChannel('test/shared_files/events');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final deletedCalls = <String>[];

    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'drainSharedFiles') {
        return <Object?>[
          <String, Object?>{
            'id': 'f1',
            'fileName': 'ride.fit',
            'extension': '.FIT',
            'filePath': '/tmp/f1.fit',
            'receivedAt': '2026-06-15T12:00:00Z',
          },
          'malformed-entry',
        ];
      }
      if (call.method == 'deleteSharedFile') {
        deletedCalls.add((call.arguments as Map)['id'] as String);
        return null;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    final methodAdapter = MethodChannelSharedFileAdapter(
      methodChannel: channel,
      eventChannel: eventChannel,
    );
    final drained = await methodAdapter.drainSharedFiles();
    expect(drained, hasLength(1));
    expect(drained.single.id, 'f1');
    expect(drained.single.extension, '.fit');
    expect(drained.single.filePath, '/tmp/f1.fit');

    await methodAdapter.deleteSharedFile('f1');
    expect(deletedCalls, ['f1']);

    // EventChannel stream forwarding
    final eventSeen = Completer<void>();
    final sub = methodAdapter.onSharedFileAvailable.listen((_) {
      if (!eventSeen.isCompleted) eventSeen.complete();
    });
    // Repeat getter returns the same broadcast stream
    expect(methodAdapter.onSharedFileAvailable, isNotNull);
    const codec = StandardMethodCodec();
    messenger.setMockMessageHandler(eventChannel.name, (message) async {
      final call = codec.decodeMethodCall(message);
      if (call.method == 'listen') {
        unawaited(
          Future<void>.microtask(() async {
            await messenger.handlePlatformMessage(
              eventChannel.name,
              codec.encodeSuccessEnvelope(<String, Object?>{
                'type': 'sharedFileAvailable',
              }),
              (_) {},
            );
          }),
        );
      }
      return codec.encodeSuccessEnvelope(null);
    });
    addTearDown(() {
      messenger.setMockMessageHandler(eventChannel.name, null);
    });
    // Trigger a fresh adapter so listen handler receives the envelope
    final streamAdapter = MethodChannelSharedFileAdapter(
      methodChannel: channel,
      eventChannel: eventChannel,
    );
    final streamSeen = Completer<void>();
    final streamSub = streamAdapter.onSharedFileAvailable.listen((_) {
      if (!streamSeen.isCompleted) streamSeen.complete();
    });
    await streamSeen.future.timeout(const Duration(seconds: 2));
    await streamSub.cancel();
    await sub.cancel();
    await streamAdapter.dispose();
    await methodAdapter.dispose();
    // Disposed adapter returns empty stream
    expect(await methodAdapter.onSharedFileAvailable.isEmpty, isTrue);

    // MissingPluginException on unregistered channels returns empty safely
    final unregisteredAdapter = MethodChannelSharedFileAdapter(
      methodChannel: const MethodChannel('test/unregistered_shared/methods'),
      eventChannel: const EventChannel('test/unregistered_shared/events'),
    );
    expect(await unregisteredAdapter.drainSharedFiles(), isEmpty);
    await unregisteredAdapter.deleteSharedFile('x');
    await unregisteredAdapter.dispose();

    // UnsupportedSharedFileAdapter is completely inert
    const unsupportedAdapter = UnsupportedSharedFileAdapter();
    expect(await unsupportedAdapter.onSharedFileAvailable.isEmpty, isTrue);
    expect(await unsupportedAdapter.drainSharedFiles(), isEmpty);
    await unsupportedAdapter.deleteSharedFile('x');
    await unsupportedAdapter.dispose();
  });

  test(
    'ignores missing file on disk and deletes its staged metadata',
    () async {
      adapter.pending.add(
        SharedActivityFile(
          id: 'missing-1',
          fileName: 'ghost.fit',
          extension: '.fit',
          filePath: '${tempDir.path}/does_not_exist.fit',
          receivedAt: DateTime.utc(2026, 6, 15),
        ),
      );

      expect(await service.drainPendingFiles(), 0);
      expect(adapter.deletedIds, ['missing-1']);
    },
  );
}

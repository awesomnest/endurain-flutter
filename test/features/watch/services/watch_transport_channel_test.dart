import 'package:endurain/features/watch/models/watch_settings.dart';
import 'package:endurain/features/watch/models/watch_transport_event.dart';
import 'package:endurain/features/watch/services/watch_transport_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methodChannel = MethodChannel(
    WatchTransportChannelContract.methodChannelName,
  );
  const eventChannel = EventChannel(
    WatchTransportChannelContract.eventChannelName,
  );

  Map<String, Object?> handoffPayload(String sessionId) => {
    'version': WatchTransportChannelContract.payloadVersion,
    'source': 'wearOs',
    'session': {
      'localSessionId': sessionId,
      'activityType': 'run',
      'status': 'completed',
      'startedAt': '2026-06-03T09:00:00.000Z',
    },
    'points': [
      {'t': '2026-06-03T09:00:00.000Z', 'lat': 41.0, 'lon': -8.0, 'seg': 0},
    ],
  };

  tearDown(() {
    messenger.setMockMethodCallHandler(methodChannel, null);
  });

  group('MethodChannelWatchTransport', () {
    test('drains handoffs and skips unreadable envelopes', () async {
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        if (call.method == WatchTransportChannelContract.drainHandoffs) {
          return <Object?>[
            handoffPayload('session_1'),
            {'version': 999, 'source': 'wearOs'},
            'not-a-map',
          ];
        }
        return null;
      });

      final transport = MethodChannelWatchTransport();
      final handoffs = await transport.drainPendingHandoffs();

      expect(handoffs, hasLength(1));
      expect(handoffs.single.sessionId, 'session_1');
    });

    test('sends the auto-pause settings to the watch', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        calls.add(call);
        return null;
      });

      await MethodChannelWatchTransport().publishSettings(
        const WatchSettings(autoPauseEnabled: true, autoPauseDelaySeconds: 15),
      );

      expect(
        calls.single.method,
        WatchTransportChannelContract.publishSettings,
      );
      final arguments = calls.single.arguments as Map<Object?, Object?>;
      expect(
        arguments[WatchTransportChannelContract.argAutoPauseEnabled],
        true,
      );
      expect(
        arguments[WatchTransportChannelContract.argAutoPauseDelaySeconds],
        15,
      );
      expect(
        arguments[WatchTransportChannelContract.argVersion],
        WatchTransportChannelContract.payloadVersion,
      );
    });

    test(
      'publishing settings is a no-op without the native transport',
      () async {
        await MethodChannelWatchTransport().publishSettings(
          const WatchSettings(
            autoPauseEnabled: false,
            autoPauseDelaySeconds: 5,
          ),
        );
      },
    );

    test('sends the session id when acknowledging', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        calls.add(call);
        return null;
      });

      await MethodChannelWatchTransport().acknowledgeHandoff('session_1');

      expect(
        calls.single.method,
        WatchTransportChannelContract.acknowledgeHandoff,
      );
      final arguments = calls.single.arguments as Map<Object?, Object?>;
      final sessionId = arguments[WatchTransportChannelContract.argSessionId];
      expect(sessionId, 'session_1');
      expect(
        arguments[WatchTransportChannelContract.argVersion],
        WatchTransportChannelContract.payloadVersion,
      );
    });

    test('does not activate the event stream when unsupported', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        calls.add(call);
        return 'unsupported';
      });

      final transport = MethodChannelWatchTransport();

      expect(await transport.events.toList(), isEmpty);
      expect(calls.map((call) => call.method), [
        WatchTransportChannelContract.linkStatus,
      ]);
    });

    test('stays inert when the native transport is absent', () async {
      // No mock handler registered: every invocation raises
      // MissingPluginException, which the adapter must absorb.
      final transport = MethodChannelWatchTransport();

      expect(await transport.drainPendingHandoffs(), isEmpty);
      expect(await transport.events.toList(), isEmpty);
      await expectLater(transport.acknowledgeHandoff('session_1'), completes);
    });

    test('keeps the push stream alive after a probe failure', () async {
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        throw PlatformException(
          code: WatchTransportChannelContract.errorStoreReadFailed,
        );
      });
      messenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (arguments, sink) {
            sink.success({
              WatchTransportChannelContract.eventType:
                  WatchTransportChannelContract.eventHandoffAvailable,
            });
            sink.endOfStream();
          },
        ),
      );
      addTearDown(() => messenger.setMockStreamHandler(eventChannel, null));

      final transport = MethodChannelWatchTransport();
      final events = await transport.events.toList();

      expect(events.map((event) => event.type), [
        WatchTransportEventType.handoffAvailable,
      ]);
    });

    test('cancels the native subscription on dispose', () async {
      var cancelled = false;
      messenger.setMockMethodCallHandler(
        methodChannel,
        (call) async => 'connected',
      );
      messenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (arguments, sink) {},
          onCancel: (arguments) {
            cancelled = true;
          },
        ),
      );
      addTearDown(() => messenger.setMockStreamHandler(eventChannel, null));

      final transport = MethodChannelWatchTransport();
      final subscription = transport.events.listen((_) {});
      await pumpEventQueue();

      await transport.dispose();

      expect(cancelled, isTrue);
      await subscription.cancel();
    });

    test('does not re-activate the native stream after dispose', () async {
      var probes = 0;
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        probes++;
        return 'connected';
      });

      final transport = MethodChannelWatchTransport();
      await transport.dispose();

      final events = <WatchTransportEvent>[];
      var done = false;
      transport.events.listen(events.add, onDone: () => done = true);
      await pumpEventQueue();

      expect(probes, 0);
      expect(events, isEmpty);
      expect(done, isTrue);
    });

    test('reads watch linkStatus and absorbs MissingPluginException', () async {
      final absent = MethodChannelWatchTransport();
      expect((await absent.linkStatus()).name, 'unsupported');

      messenger.setMockMethodCallHandler(
        methodChannel,
        (call) async => 'connected',
      );
      expect((await absent.linkStatus()).name, 'connected');
    });

    test('drains binary FIT handoffs and skips malformed entries', () async {
      final fitBytes = Uint8List.fromList(<int>[0x0E, 0x10, 0x2E, 0x46]);
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        if (call.method == WatchTransportChannelContract.drainFitHandoffs) {
          return <Object?>[
            {
              'session_id': 'fit-indoor-1',
              'activity_type': 'run',
              'started_at': '2026-06-03T09:00:00.000Z',
              'ended_at': '2026-06-03T09:30:00.000Z',
              'elapsed_seconds': 1800,
              'distance_meters': 4500.0,
              'point_count': 0,
              'fit_bytes': fitBytes,
            },
            {'session_id': 'missing-bytes'},
          ];
        }
        return null;
      });

      final handoffs = await MethodChannelWatchTransport()
          .drainPendingFitHandoffs();

      expect(handoffs, hasLength(1));
      expect(handoffs.single.sessionId, 'fit-indoor-1');
      expect(handoffs.single.pointCount, 0);
      expect(handoffs.single.fitBytes, fitBytes);
    });

    test('acknowledges binary FIT handoffs', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        calls.add(call);
        return null;
      });

      await MethodChannelWatchTransport().acknowledgeFitHandoff('fit-1');

      expect(
        calls.single.method,
        WatchTransportChannelContract.acknowledgeFitHandoff,
      );
      final args = calls.single.arguments as Map<Object?, Object?>;
      expect(args[WatchTransportChannelContract.argSessionId], 'fit-1');
    });

    test('publishes extended HR zone and direct upload settings', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        calls.add(call);
        return null;
      });

      await MethodChannelWatchTransport().publishSettings(
        const WatchSettings(
          autoPauseEnabled: true,
          autoPauseDelaySeconds: 10,
          maxHr: 192,
          restingHr: 52,
          directUploadUrl: 'http://192.168.1.50:8080',
          directUploadApiKey: 'key-123',
        ),
      );

      final args = calls.single.arguments as Map<Object?, Object?>;
      expect(args[WatchTransportChannelContract.argMaxHr], 192);
      expect(args[WatchTransportChannelContract.argRestingHr], 52);
      expect(
        args[WatchTransportChannelContract.argDirectUploadUrl],
        'http://192.168.1.50:8080',
      );
      expect(
        args[WatchTransportChannelContract.argDirectUploadApiKey],
        'key-123',
      );
    });

    test('pushes and deletes breadcrumb routes', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        calls.add(call);
        return null;
      });

      final transport = MethodChannelWatchTransport();
      await transport.pushRoute(
        id: 'route-1',
        name: 'River Loop',
        pointsJson: '[[41.1,-8.6],[41.2,-8.5]]',
      );
      await transport.deleteRoute('route-1');

      expect(calls, hasLength(2));
      expect(calls[0].method, WatchTransportChannelContract.pushRoute);
      final pushArgs = calls[0].arguments as Map<Object?, Object?>;
      expect(pushArgs[WatchTransportChannelContract.argRouteId], 'route-1');
      expect(
        pushArgs[WatchTransportChannelContract.argRouteName],
        'River Loop',
      );
      expect(
        pushArgs[WatchTransportChannelContract.argPointsJson],
        '[[41.1,-8.6],[41.2,-8.5]]',
      );
      expect(calls[1].method, WatchTransportChannelContract.deleteRoute);
      final deleteArgs = calls[1].arguments as Map<Object?, Object?>;
      expect(deleteArgs[WatchTransportChannelContract.argRouteId], 'route-1');
    });

    test('reads watchInfo, pushes Wear APK, and decodes OTA events', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        calls.add(call);
        if (call.method == WatchTransportChannelContract.linkStatus) {
          return 'connected';
        }
        if (call.method == WatchTransportChannelContract.watchInfo) {
          return <String, Object?>{
            'versionName': '0.12.7',
            'versionCode': 1000032,
            'versionLabel': '0.12.7+32',
            'canInstallPackages': true,
            'installState': 'idle',
          };
        }
        return null;
      });
      messenger.setMockStreamHandler(
        eventChannel,
        MockStreamHandler.inline(
          onListen: (arguments, sink) {
            sink.success({
              WatchTransportChannelContract.eventType:
                  WatchTransportChannelContract.eventWearApkProgress,
              WatchTransportChannelContract.eventProgress: 0.75,
            });
            sink.success({
              WatchTransportChannelContract.eventType:
                  WatchTransportChannelContract.eventWatchInfoChanged,
            });
            sink.endOfStream();
          },
        ),
      );

      final transport = MethodChannelWatchTransport();
      final info = await transport.watchInfo();
      expect(info, isNotNull);
      expect(info!.displayVersion, '0.12.7+32');
      expect(info.canInstallPackages, isTrue);

      await transport.pushWearApk('/tmp/updates/tadej-wear-v0.12.8_33.apk');
      final pushCall = calls.firstWhere(
        (c) => c.method == WatchTransportChannelContract.pushWearApk,
      );
      final pushArgs = pushCall.arguments as Map<Object?, Object?>;
      expect(
        pushArgs[WatchTransportChannelContract.argFilePath],
        '/tmp/updates/tadej-wear-v0.12.8_33.apk',
      );

      final events = await transport.events.toList();
      expect(events, hasLength(2));
      expect(events[0].type, WatchTransportEventType.wearApkProgress);
      expect(events[0].progress, 0.75);
      expect(events[1].type, WatchTransportEventType.watchInfoChanged);
    });
  });
}

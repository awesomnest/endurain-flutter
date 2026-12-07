import 'package:endurain/features/feed/controllers/immich_settings_controller.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/features/feed/screens/immich_settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';
import 'fake_activity_feed_service.dart';

void main() {
  group('ImmichSettingsScreen & ImmichSettingsController', () {
    testWidgets(
      'tests connection, saves Immich config, and disconnects cleanly',
      (tester) async {
        String? savedUrl;
        String? savedKey;
        int? savedBuffer;
        bool? savedEnabled;

        final service = FakeImmichService(
          onGetConfig: () async => ImmichConfig.unconfigured,
          onTestConnection: ({serverUrl, apiKey}) async =>
              const ImmichTestResult(
                ok: true,
                immichUserName: 'Tadej',
                immichEmail: 'tadej@photos.test',
              ),
          onSaveConfig:
              ({
                required serverUrl,
                apiKey,
                required enabled,
                required timeBufferMinutes,
              }) async {
                savedUrl = serverUrl;
                savedKey = apiKey;
                savedEnabled = enabled;
                savedBuffer = timeBufferMinutes;
                return ImmichConfig(
                  configured: true,
                  enabled: enabled,
                  serverUrl: serverUrl,
                  timeBufferMinutes: timeBufferMinutes,
                  hasApiKey: true,
                );
              },
        );

        final controller = ImmichSettingsController(service: service);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          TestMaterialApp(child: ImmichSettingsScreen(controller: controller)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Immich Photos'), findsOneWidget);
        expect(find.text('Disconnect Immich'), findsNothing);

        await tester.enterText(
          find.byKey(const ValueKey<String>('immich-server-url-field')),
          'https://photos.example.test',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('immich-api-key-field')),
          'secret-key-123',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('immich-time-buffer-field')),
          '45',
        );

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('immich-test-button')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('immich-test-button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Connected to Immich as Tadej (tadej@photos.test)'),
          findsOneWidget,
        );

        final saveButton = find.byKey(
          const ValueKey<String>('immich-save-button'),
        );
        await tester.scrollUntilVisible(
          saveButton,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(savedUrl, 'https://photos.example.test');
        expect(savedKey, 'secret-key-123');
        expect(savedEnabled, isTrue);
        expect(savedBuffer, 45);
        expect(find.text('Immich settings saved.'), findsOneWidget);

        // Disconnect with confirmation dialog.
        final disconnectButton = find.byKey(
          const ValueKey<String>('immich-disconnect-button'),
        );
        await tester.scrollUntilVisible(
          disconnectButton,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(disconnectButton);
        await tester.pumpAndSettle();
        expect(find.text('Disconnect Immich'), findsOneWidget);
        await tester.tap(disconnectButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Disconnect'));
        await tester.pumpAndSettle();

        expect(service.disconnectCalls, 1);
        expect(find.text('Immich disconnected.'), findsOneWidget);
        expect(controller.config.configured, isFalse);
      },
    );
  });
}

import 'package:endurain/features/feed/controllers/server_activity_detail_controller.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/activity_photos_section.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';
import 'fake_activity_feed_service.dart';

void main() {
  group('ActivityPhotosSection & Photo/Immich controller flows', () {
    testWidgets(
      'displays uploaded photos + live Immich photos, supports Save copy & Delete in lightbox',
      (tester) async {
        final importedAssets = <String>[];
        final deletedMedia = <String>[];
        var addTapped = 0;

        const media = <ActivityMediaItem>[
          ActivityMediaItem(
            id: 'm-1',
            activityId: 'act-1',
            mediaType: 'photo',
            url: 'https://cdn.example.test/m1.jpg',
          ),
        ];
        final immich = ImmichActivityPhotosResponse(
          configured: true,
          enabled: true,
          items: <ImmichActivityPhoto>[
            ImmichActivityPhoto(
              assetId: 'imm-99',
              originalFilename: 'summit.jpg',
              takenAt: DateTime.utc(2026, 7, 14, 10, 30),
              thumbnailUrl: 'https://cdn.example.test/imm99-thumb.jpg',
              originalUrl: 'https://cdn.example.test/imm99-orig.jpg',
            ),
          ],
        );

        await tester.pumpWidget(
          TestMaterialApp(
            child: Scaffold(
              body: SingleChildScrollView(
                child: ActivityPhotosSection(
                  media: media,
                  immichPhotos: immich,
                  isOwner: true,
                  onAddPhotos: () => addTapped++,
                  onDeleteMedia: (id) async {
                    deletedMedia.add(id);
                    return true;
                  },
                  onImportImmichPhoto: (assetId) async {
                    importedAssets.add(assetId);
                    return ActivityMediaItem(
                      id: 'saved-$assetId',
                      activityId: 'act-1',
                      mediaType: 'photo',
                      url: 'https://cdn.example.test/saved.jpg',
                    );
                  },
                ),
              ),
            ),
          ),
        );

        expect(find.text('Activity Photos (2)'), findsOneWidget);
        expect(find.text('+ Add Photos'), findsOneWidget);
        expect(find.text('From Immich'), findsOneWidget);
        expect(find.text('Immich'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('activity-add-photos-button')),
        );
        expect(addTapped, 1);

        // Tap Immich photo -> lightbox -> Save copy to Activity.
        await tester.tap(
          find.byKey(const ValueKey<String>('immich-photo-imm-99')),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('summit.jpg'), findsOneWidget);
        expect(find.text('Save copy to Activity'), findsOneWidget);

        await tester.tap(find.text('Save copy to Activity'));
        await tester.pumpAndSettle();
        expect(importedAssets, <String>['imm-99']);
        expect(find.text('Saved to Activity'), findsOneWidget);

        // Close lightbox.
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Tap uploaded photo -> lightbox -> Delete.
        await tester.tap(
          find.byKey(const ValueKey<String>('uploaded-photo-m-1')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Delete photo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(deletedMedia, <String>['m-1']);
      },
    );

    test('controller picks photos, uploads them, imports Immich photo, and deletes media', () async {
      const summary = ServerActivitySummary(
        id: 'act-photo-1',
        userId: 'user-owner',
        name: 'Scenic Ride',
        activityType: 'ride',
        distance: 30000,
      );
      final feedService = FakeActivityFeedService(
        currentUserId: 'user-owner',
        onGetDetail: (_) async => const ServerActivityDetail(activity: summary),
      );
      final immichService = FakeImmichService(
        onGetActivityPhotos: (_) async => const ImmichActivityPhotosResponse(
          configured: true,
          enabled: true,
          items: <ImmichActivityPhoto>[
            ImmichActivityPhoto(
              assetId: 'asset-1',
              thumbnailUrl: 'https://cdn.example.test/t.jpg',
              originalUrl: 'https://cdn.example.test/o.jpg',
            ),
          ],
        ),
      );
      final picker = FakeMediaPicker(<String>['/tmp/a.jpg', '/tmp/b.jpg']);

      final controller = ServerActivityDetailController(
        service: feedService,
        activityId: 'act-photo-1',
        immichService: immichService,
        mediaPicker: picker,
      );
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.isOwner, isTrue);
      expect(controller.immichPhotos.items, hasLength(1));

      await controller.pickAndUploadPhotos();
      expect(picker.pickCalls, 1);
      expect(feedService.uploadMediaCalls, hasLength(2));
      expect(controller.summary!.media, hasLength(2));
      expect(controller.hasChanges, isTrue);

      final imported = await controller.importImmichPhoto('asset-1');
      expect(imported?.id, 'imported-asset-1');
      expect(controller.summary!.media, hasLength(3));

      final deleted = await controller.deleteMedia('media-1');
      expect(deleted, isTrue);
      expect(feedService.deleteMediaCalls, hasLength(1));
      expect(controller.summary!.media, hasLength(2));
    });
  });
}

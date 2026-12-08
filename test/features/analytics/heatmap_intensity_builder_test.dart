import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/heatmap_intensity_builder.dart';
import 'package:endurain/features/analytics/widgets/heatmap_panel_widget.dart';
import 'package:endurain/shared/map/map_style.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/widget_test_app.dart';

void main() {
  group('HeatmapIntensityBuilder', () {
    test('deduplicates repeated cells within the same activityId', () {
      // One activity looping back and forth 12 times over the exact same road
      // must remain Tier 1 (Explored 1x), not Tier 4!
      final loopingPoints = <LatLng>[
        for (var i = 0; i < 12; i++) ...[
          const LatLng(45.0000, 6.0000),
          const LatLng(45.0002, 6.0002),
        ],
      ];
      final segments = HeatmapIntensityBuilder.computeTierSegments([
        DecodedHeatmapTrack(
          activityId: 'same-ride',
          sportCategory: 'ride',
          points: loopingPoints,
        ),
      ]);

      expect(segments, isNotEmpty);
      expect(segments.every((s) => s.tier == 1), isTrue);
    });

    test('buckets distinct activities into tiers 1, 2, 3, and 4', () {
      expect(HeatmapIntensityBuilder.tierForCount(1), 1);
      expect(HeatmapIntensityBuilder.tierForCount(2), 2);
      expect(HeatmapIntensityBuilder.tierForCount(4), 2);
      expect(HeatmapIntensityBuilder.tierForCount(5), 3);
      expect(HeatmapIntensityBuilder.tierForCount(9), 3);
      expect(HeatmapIntensityBuilder.tierForCount(10), 4);

      final tracks = <DecodedHeatmapTrack>[
        for (var i = 0; i < 10; i++)
          DecodedHeatmapTrack(
            activityId: 'ride-$i',
            sportCategory: 'ride',
            points: const [
              LatLng(45.0000, 6.0000),
              LatLng(45.0003, 6.0003),
            ],
          ),
        // Add a solo spur visited only once -> Tier 1.
        const DecodedHeatmapTrack(
          activityId: 'solo-run',
          sportCategory: 'run',
          points: [LatLng(46.0000, 7.0000), LatLng(46.0003, 7.0003)],
        ),
      ];

      final segments = HeatmapIntensityBuilder.computeTierSegments(tracks);
      expect(segments.any((s) => s.tier == 1), isTrue);
      expect(segments.any((s) => s.tier == 4), isTrue);
      // Ordered bottom-to-top: tier 1 appears before tier 4.
      final firstTier1 = segments.indexWhere((s) => s.tier == 1);
      final firstTier4 = segments.indexWhere((s) => s.tier == 4);
      expect(firstTier1, lessThan(firstTier4));

      final darkPolylines = HeatmapIntensityBuilder.buildHeatPolylines(
        tracks,
        isDark: true,
      );
      final lightPolylines = HeatmapIntensityBuilder.buildHeatPolylines(
        tracks,
        isDark: false,
      );
      // 1 solo polyline + 10 tier-4 tracks * 2 (halo + core) = 21 polylines.
      expect(darkPolylines.length, 21);
      expect(lightPolylines.length, 21);
      // Halo stroke is thicker than core stroke.
      expect(darkPolylines[1].strokeWidth, greaterThan(darkPolylines.last.strokeWidth));
    });

    test('buildSportPolylines produces one polyline per valid track', () {
      const tracks = <DecodedHeatmapTrack>[
        DecodedHeatmapTrack(
          activityId: 'a1',
          sportCategory: 'run',
          points: [LatLng(45.0, 6.0), LatLng(45.01, 6.01)],
        ),
        DecodedHeatmapTrack(
          activityId: 'a2',
          sportCategory: 'ride',
          points: [LatLng(45.0, 6.0)],
        ),
      ];
      final lines = HeatmapIntensityBuilder.buildSportPolylines(
        tracks,
        brand: BrandColors.light,
        isDark: false,
      );
      expect(lines, hasLength(1));
    });
  });

  group('HeatmapDatePreset', () {
    test('resolves expected ISO date bounds', () {
      final now = DateTime.utc(2026, 8, 14);
      expect(
        HeatmapDatePreset.all.resolveDateRange(now),
        (startDate: null, endDate: null),
      );
      expect(
        HeatmapDatePreset.lastMonth.resolveDateRange(now),
        (startDate: '2026-07-15', endDate: '2026-08-14'),
      );
      expect(
        HeatmapDatePreset.last90Days.resolveDateRange(now),
        (startDate: '2026-05-16', endDate: '2026-08-14'),
      );
      expect(
        HeatmapDatePreset.thisYear.resolveDateRange(now),
        (startDate: '2026-01-01', endDate: '2026-08-14'),
      );
      expect(
        HeatmapDatePreset.lastYear.resolveDateRange(now),
        (startDate: '2025-01-01', endDate: '2025-12-31'),
      );
    });
  });

  group('HeatmapPanelWidget', () {
    testWidgets(
      'hides raw UUID, toggles Heat/Sport & map style, opens info & fullscreen',
      (tester) async {
        HeatmapDatePreset? pickedPreset;
        MapStylePreference? pickedStyle;

        const data = HeatmapData(
          sportCategory: 'ride',
          trackCount: 2,
          tracks: [
            HeatmapTrack(
              activityId: '9a8b7c6d-1111-2222-3333-444455556666',
              activityDate: '2026-04-01',
              sportCategory: 'ride',
              polyline: r'_p~iF~ps|U_ulLnnqC_mqNvxq`@',
              minLat: 38.5,
              maxLat: 43.252,
              minLon: -126.453,
              maxLon: -120.2,
            ),
            HeatmapTrack(
              activityId: '11112222-3333-4444-5555-666677778888',
              activityDate: '2026-05-10',
              sportCategory: 'ride',
              polyline: r'_p~iF~ps|U_ulLnnqC_mqNvxq`@',
              minLat: 38.5,
              maxLat: 43.252,
              minLon: -126.453,
              maxLon: -120.2,
            ),
          ],
        );

        await tester.pumpWidget(
          TestScaffoldApp(
            child: SingleChildScrollView(
              child: HeatmapPanelWidget(
                data: data,
                onDatePresetChanged: (p) => pickedPreset = p,
                onCustomDateRangeChanged: (_, _) {},
                onMapStyleChanged: (s) => pickedStyle = s,
              ),
            ),
          ),
        );
        await tester.pump();

        // Raw activity UUID must NOT be rendered in subtitle.
        expect(find.textContaining('9a8b7c6d'), findsNothing);
        expect(
          find.text('2 routes · 2026-04-01 – 2026-05-10'),
          findsOneWidget,
        );

        // Heat legend visible by default.
        expect(
          find.byKey(const ValueKey<String>('heatmap-heat-legend')),
          findsOneWidget,
        );

        // Switch to Sport mode -> legend swaps.
        await tester.tap(
          find.byKey(const ValueKey<String>('heatmap-color-sport')),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey<String>('heatmap-sport-legend')),
          findsOneWidget,
        );

        // Switch map style to Dark -> updates tile layer and notifies callback.
        await tester.tap(
          find.byKey(const ValueKey<String>('heatmap-style-dark')),
        );
        await tester.pump();
        expect(pickedStyle, MapStylePreference.dark);
        final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
        expect(tileLayer.urlTemplate, cartoDarkTileUrl);

        // Tap 90d date preset.
        await tester.tap(
          find.byKey(const ValueKey<String>('heatmap-date-last90Days')),
        );
        await tester.pump();
        expect(pickedPreset, HeatmapDatePreset.last90Days);

        // Open Info modal.
        await tester.tap(find.byTooltip('About Activity Heatmap'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Core Route'), findsOneWidget);
        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();

        // Tap Recenter and open Full-Screen modal.
        await tester.tap(
          find.byKey(const ValueKey<String>('heatmap-recenter-btn')),
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey<String>('heatmap-fullscreen-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Zoom in'), findsOneWidget);
        expect(find.byTooltip('Zoom out'), findsOneWidget);
      },
    );
  });
}

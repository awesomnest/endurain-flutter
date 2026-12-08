import 'dart:math' as math;

import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:material_ui/material_ui.dart';

/// Compact camera icon + photo count indicator rendered in a feed card header
/// when an activity has uploaded media and/or live-matched Immich photos.
class FeedPhotoCountBadge extends StatelessWidget {
  const FeedPhotoCountBadge({
    super.key,
    required this.count,
    required this.hasImmich,
  });

  final int count;
  final bool hasImmich;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final accent = hasImmich ? brand.info : theme.colorScheme.onSurfaceVariant;
    final bg = hasImmich
        ? brand.info.withValues(alpha: 0.14)
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55);

    return Tooltip(
      message: hasImmich
          ? '$count ${count == 1 ? 'photo' : 'photos'} (includes Immich)'
          : '$count ${count == 1 ? 'photo' : 'photos'}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: hasImmich
                ? brand.info.withValues(alpha: 0.4)
                : brand.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_camera_outlined, size: 12, color: accent),
            const SizedBox(width: 3),
            Text(
              '$count',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: accent,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 16:9 route preview map thumbnail displayed inside `FeedActivityCard`.
class FeedMapThumbnailPreview extends StatelessWidget {
  const FeedMapThumbnailPreview({
    super.key,
    required this.url,
    required this.hairline,
  });

  final String url;
  final Color hairline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.35,
          ),
          border: Border.all(color: hairline),
          borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        ),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) {
              if (progress == null) {
                return child;
              }
              return Center(
                child: Icon(
                  Icons.map_outlined,
                  size: 28,
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.5,
                  ),
                ),
              );
            },
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

/// Compact horizontal strip merging uploaded activity media and live Immich
/// preview thumbnails, capped at 3 visible tiles with a `+N` overflow badge
/// and subtle `Immich` corner pills on Immich thumbnails.
class FeedPhotoStrip extends StatelessWidget {
  const FeedPhotoStrip({
    super.key,
    required this.media,
    required this.hairline,
    this.immichSummary,
  });

  final List<ActivityMediaItem> media;
  final ImmichActivityPhotoSummary? immichSummary;
  final Color hairline;

  static const int _maxVisible = 3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final items = <({String url, bool isImmich})>[
      for (final item in media) (url: item.url, isImmich: false),
      if (immichSummary != null)
        for (final thumb in immichSummary!.thumbnails)
          (url: thumb, isImmich: true),
    ];
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    final totalCount =
        media.length +
        math.max(
          immichSummary?.count ?? 0,
          immichSummary?.thumbnails.length ?? 0,
        );
    final visibleCount = math.min(items.length, _maxVisible);
    final extraCount = math.max(0, totalCount - visibleCount);

    return SizedBox(
      key: const ValueKey<String>('feed-card-photo-strip'),
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: visibleCount,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final item = items[index];
          final isOverflowTile = extraCount > 0 && index == visibleCount - 1;
          return ClipRRect(
            borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.35,
                ),
                border: Border.all(
                  color: item.isImmich
                      ? brand.info.withValues(alpha: 0.45)
                      : hairline,
                ),
                borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    item.url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.photo_outlined,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (item.isImmich && !isOverflowTile)
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Immich',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if (isOverflowTile)
                    ColoredBox(
                      color: Colors.black54,
                      child: Center(
                        child: Text(
                          '+$extraCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/features/feed/widgets/activity_photo_lightbox.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Displays uploaded Endurain activity photos alongside live zero-duplication
/// Immich photos matched to the activity's time window, with owner upload,
/// save-copy, and delete controls.
class ActivityPhotosSection extends StatelessWidget {
  const ActivityPhotosSection({
    super.key,
    required this.media,
    required this.immichPhotos,
    required this.isOwner,
    this.isUploading = false,
    this.errorMessage,
    this.onAddPhotos,
    this.onDeleteMedia,
    this.onImportImmichPhoto,
  });

  final List<ActivityMediaItem> media;
  final ImmichActivityPhotosResponse immichPhotos;
  final bool isOwner;
  final bool isUploading;
  final String? errorMessage;
  final VoidCallback? onAddPhotos;
  final Future<bool> Function(String mediaId)? onDeleteMedia;
  final Future<ActivityMediaItem?> Function(String assetId)?
  onImportImmichPhoto;

  @override
  Widget build(BuildContext context) {
    final hasUploaded = media.isNotEmpty;
    final hasImmich = immichPhotos.items.isNotEmpty;
    if (!isOwner && !hasUploaded && !hasImmich) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final totalCount = media.length + immichPhotos.items.length;

    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingStandard),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        border: Border.all(color: brand.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.photo_library_outlined, size: 18, color: brand.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  totalCount > 0
                      ? 'Activity Photos ($totalCount)'
                      : 'Activity Photos',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isOwner && onAddPhotos != null)
                TextButton.icon(
                  key: const ValueKey<String>('activity-add-photos-button'),
                  onPressed: isUploading ? null : onAddPhotos,
                  icon: isUploading
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: AdaptiveLoadingIndicator(),
                        )
                      : const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 18,
                        ),
                  label: Text(isUploading ? 'Uploading…' : '+ Add Photos'),
                ),
            ],
          ),
          if (errorMessage != null && errorMessage!.isNotEmpty) ...[
            const SizedBox(height: UIConstants.paddingSmall),
            Text(
              errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          if (!hasUploaded && !hasImmich) ...[
            const SizedBox(height: UIConstants.paddingSmall),
            Text(
              'No photos yet. Tap + Add Photos to attach moments from this '
              'activity.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (hasUploaded) ...[
            const SizedBox(height: UIConstants.paddingMedium),
            _PhotoGrid(
              itemCount: media.length,
              itemBuilder: (context, index) {
                final item = media[index];
                return _PhotoTile(
                  key: ValueKey<String>('uploaded-photo-${item.id}'),
                  url: item.url,
                  badge: null,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => ActivityPhotoLightbox.uploaded(
                        item: item,
                        canMutate: isOwner,
                        onDeletePhoto: onDeleteMedia == null
                            ? null
                            : () => onDeleteMedia!(item.id),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
          if (hasImmich) ...[
            const SizedBox(height: UIConstants.paddingStandard),
            Row(
              children: [
                Text(
                  'From Immich',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Live gallery · zero duplication',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            _PhotoGrid(
              itemCount: immichPhotos.items.length,
              itemBuilder: (context, index) {
                final photo = immichPhotos.items[index];
                return _PhotoTile(
                  key: ValueKey<String>('immich-photo-${photo.assetId}'),
                  url: photo.thumbnailUrl,
                  badge: 'Immich',
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => ActivityPhotoLightbox.immich(
                        photo: photo,
                        canMutate: isOwner,
                        onSaveCopyToActivity: onImportImmichPhoto == null
                            ? null
                            : () => onImportImmichPhoto!(photo.assetId),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
          if (immichPhotos.error != null && immichPhotos.error!.isNotEmpty) ...[
            const SizedBox(height: UIConstants.paddingCompact),
            Text(
              'Immich: ${immichPhotos.error}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else if (isOwner &&
              immichPhotos.configured &&
              immichPhotos.enabled &&
              !hasImmich) ...[
            const SizedBox(height: UIConstants.paddingCompact),
            Text(
              'No Immich photos matched this activity\'s time window.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhotoGrid extends StatelessWidget {
  const _PhotoGrid({required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: itemCount,
      itemBuilder: itemBuilder,
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    super.key,
    required this.url,
    required this.badge,
    required this.onTap,
  });

  final String url;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Center(
                  child: Icon(
                    Icons.image_not_supported_outlined,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (badge != null)
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: brand.hairline.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      badge!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

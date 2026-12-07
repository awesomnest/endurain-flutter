import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Header card for `ServerActivityDetailScreen` displaying athlete avatar,
/// date/location, title, sport badge, and visibility badge.
class ActivityDetailHeaderCard extends StatelessWidget {
  const ActivityDetailHeaderCard({
    super.key,
    required this.summary,
    required this.owner,
    required this.isSyncing,
  });

  final ServerActivitySummary summary;
  final FeedUserProfile? owner;
  final bool isSyncing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sport = presentFeedSport(summary.activityType);
    final visibility = presentFeedVisibility(summary.visibility);
    final dateText = formatFeedDateTime(
      context,
      summary.startTime,
      hideTime: summary.hideStartTime,
    );
    final location = summary.locationLabel;
    final meta = <String>[
      if (dateText.isNotEmpty) dateText,
      ?location,
    ].join(' · ');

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
              FeedUserAvatar(owner: owner, radius: 20),
              const SizedBox(width: UIConstants.paddingMedium),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      owner?.name ?? 'Athlete',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (meta.isNotEmpty)
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (isSyncing)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: AdaptiveLoadingIndicator(),
                ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Text(
            summary.name,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Wrap(
            spacing: UIConstants.paddingCompact,
            runSpacing: UIConstants.paddingCompact,
            children: [
              _HeaderBadge(
                icon: sport.icon,
                label: sport.label,
                background: isDark
                    ? AppThemeTokens.brandDarkSurface
                    : AppThemeTokens.brandLight,
                foreground: isDark
                    ? AppThemeTokens.brandYellow
                    : AppThemeTokens.brand,
              ),
              if (visibility != null)
                _HeaderBadge(
                  icon: visibility.icon,
                  label: visibility.label,
                  background: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  foreground: theme.colorScheme.onSurfaceVariant,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderBadge extends StatelessWidget {
  const _HeaderBadge({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Card for activity description or private notes.
class ActivityDetailNotesCard extends StatelessWidget {
  const ActivityDetailNotesCard({
    super.key,
    required this.title,
    required this.body,
    this.icon,
  });

  final String title;
  final String body;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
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
              if (icon != null) ...[
                Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
              ],
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Text(body, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Metadata footer showing the tracker manufacturer/model when available.
class ActivityDetailDeviceCard extends StatelessWidget {
  const ActivityDetailDeviceCard({super.key, required this.deviceLabel});

  final String deviceLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: UIConstants.paddingStandard,
        vertical: UIConstants.paddingMedium,
      ),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        border: Border.all(color: brand.hairline),
      ),
      child: Row(
        children: [
          Icon(
            Icons.watch_outlined,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Recorded with $deviceLabel',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fallback static map preview when no GPS stream/polyline is available yet.
class ActivityFallbackMapThumbnail extends StatelessWidget {
  const ActivityFallbackMapThumbnail({
    super.key,
    required this.url,
    required this.hairline,
  });

  final String url;
  final Color hairline;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: hairline),
          borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        ),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

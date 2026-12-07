import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:material_ui/material_ui.dart';

/// Feed card mirroring the Endurain web `HomeActivityCard` with `tadej`
/// Light & Dark theme styling.
class FeedActivityCard extends StatelessWidget {
  const FeedActivityCard({
    super.key,
    required this.activity,
    required this.onTap,
    this.measurementSystem,
  });

  final ServerActivitySummary activity;
  final VoidCallback onTap;

  /// Optional override used in tests; defaults to [feedMeasurementSystemOf].
  final MeasurementSystem? measurementSystem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final system = measurementSystem ?? feedMeasurementSystemOf(context);
    final sport = presentFeedSport(activity.activityType);
    final visibility = presentFeedVisibility(activity.visibility);
    final dateText = formatFeedDateTime(
      context,
      activity.startTime,
      hideTime: activity.hideStartTime,
    );
    final location = activity.locationLabel;
    final subtitleParts = <String>[
      if (dateText.isNotEmpty) dateText,
      ?location,
    ];
    final stats = _buildStats(system, sport, brand);
    final showThumbnail =
        !activity.hideMap &&
        activity.mapThumbnailUrl != null &&
        activity.mapThumbnailUrl!.isNotEmpty;

    return Material(
      color: theme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        side: BorderSide(
          color: activity.isHidden
              ? brand.effort.withValues(alpha: 0.7)
              : brand.hairline,
          width: AppThemeTokens.hairlineWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(UIConstants.paddingStandard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAthleteHeader(
                context,
                theme: theme,
                brand: brand,
                isDark: isDark,
                sport: sport,
                visibility: visibility,
                subtitle: subtitleParts.join(' · '),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              Text(
                activity.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              if (activity.description != null &&
                  activity.description!.isNotEmpty) ...[
                const SizedBox(height: UIConstants.paddingSmall),
                Text(
                  activity.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (stats.isNotEmpty) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                _StatsStrip(stats: stats),
              ],
              if (showThumbnail) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                _MapThumbnailPreview(
                  url: activity.mapThumbnailUrl!,
                  hairline: brand.hairline,
                ),
              ],
              if (activity.media.isNotEmpty) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                _FeedPhotoStrip(
                  media: activity.media,
                  hairline: brand.hairline,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAthleteHeader(
    BuildContext context, {
    required ThemeData theme,
    required BrandColors brand,
    required bool isDark,
    required FeedSportPresentation sport,
    required FeedVisibilityPresentation? visibility,
    required String subtitle,
  }) {
    final owner = activity.owner;
    final badgeBg = isDark
        ? AppThemeTokens.brandDarkSurface
        : AppThemeTokens.brandLight;
    final badgeFg = isDark ? AppThemeTokens.brandYellow : AppThemeTokens.brand;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FeedUserAvatar(owner: owner, radius: 20),
        const SizedBox(width: UIConstants.paddingMedium),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      owner?.name ?? 'Athlete',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (owner != null && owner.username.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '@${owner.username}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: AppThemeTokens.fontSizeCaption + 1,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: UIConstants.paddingCompact),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(sport.icon, size: 14, color: badgeFg),
                  const SizedBox(width: 4),
                  Text(
                    sport.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: badgeFg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (sport.isVirtual || visibility != null) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (sport.isVirtual) ...[
                    Text(
                      'Virtual',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (visibility != null) const SizedBox(width: 4),
                  ],
                  if (visibility != null)
                    Tooltip(
                      message: visibility.label,
                      child: Icon(
                        visibility.icon,
                        size: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ],
    );
  }

  List<_CardStatItem> _buildStats(
    MeasurementSystem system,
    FeedSportPresentation sport,
    BrandColors brand,
  ) {
    final items = <_CardStatItem>[];

    if (activity.distance > 0) {
      items.add(
        _CardStatItem(
          label: 'Distance',
          value: formatFeedDistance(activity.distance, system),
        ),
      );
    }

    final duration = activity.activeDurationSeconds;
    if (duration != null && duration > 0) {
      items.add(
        _CardStatItem(
          label: 'Time',
          value: formatFeedDuration(duration, compact: true),
        ),
      );
    }

    if (!activity.hideElevation &&
        activity.elevationGain != null &&
        activity.elevationGain! > 0) {
      items.add(
        _CardStatItem(
          label: 'Elev',
          value: formatFeedElevation(activity.elevationGain!, system),
        ),
      );
    }

    final speedOrPace = formatPrimarySpeedOrPace(activity, system);
    if (speedOrPace != null) {
      items.add(
        _CardStatItem(
          label: sport.isPacePrimary && !activity.hidePace ? 'Pace' : 'Speed',
          value: speedOrPace,
        ),
      );
    }

    if (!activity.hideHr &&
        activity.averageHr != null &&
        activity.averageHr! > 0) {
      items.add(
        _CardStatItem(
          label: 'Avg HR',
          value: '${activity.averageHr} bpm',
          accent: brand.hr,
        ),
      );
    }

    if (!activity.hidePower &&
        activity.averagePower != null &&
        activity.averagePower! > 0) {
      items.add(
        _CardStatItem(
          label: 'Avg Power',
          value: '${activity.averagePower} W',
          accent: brand.effort,
        ),
      );
    }

    return items;
  }
}

class _CardStatItem {
  const _CardStatItem({required this.label, required this.value, this.accent});

  final String label;
  final String value;
  final Color? accent;
}

class _StatsStrip extends StatelessWidget {
  const _StatsStrip({required this.stats});

  final List<_CardStatItem> stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: UIConstants.paddingStandard,
      runSpacing: UIConstants.paddingCompact,
      children: [
        for (final stat in stats)
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 72),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  stat.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  stat.value,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: stat.accent ?? theme.colorScheme.onSurface,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MapThumbnailPreview extends StatelessWidget {
  const _MapThumbnailPreview({required this.url, required this.hairline});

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

class _FeedPhotoStrip extends StatelessWidget {
  const _FeedPhotoStrip({required this.media, required this.hairline});

  final List<ActivityMediaItem> media;
  final Color hairline;

  static const int _maxVisible = 5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visibleCount = media.length > _maxVisible
        ? _maxVisible
        : media.length;
    final extraCount = media.length - visibleCount;

    return SizedBox(
      key: const ValueKey<String>('feed-card-photo-strip'),
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: visibleCount,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final item = media[index];
          final isOverflowTile = extraCount > 0 && index == visibleCount - 1;
          return ClipRRect(
            borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.35,
                ),
                border: Border.all(color: hairline),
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

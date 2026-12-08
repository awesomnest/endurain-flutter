import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/polyline_decoder.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Displays private GPS segments with expandable matched efforts, server-side
/// Rematch, and Delete actions per segment.
class SegmentsPanelWidget extends StatelessWidget {
  const SegmentsPanelWidget({
    super.key,
    required this.segments,
    required this.expandedSegmentId,
    required this.loadingEffortsSegmentId,
    required this.rematchingSegmentId,
    required this.effortsForSegment,
    required this.onToggleExpand,
    required this.onRematch,
    this.deletingSegmentId,
    this.onDeleteSegment,
  });

  final List<PrivateSegmentItem> segments;
  final String? expandedSegmentId;
  final String? loadingEffortsSegmentId;
  final String? rematchingSegmentId;
  final String? deletingSegmentId;
  final List<SegmentEffortItem>? Function(String segmentId) effortsForSegment;
  final ValueChanged<String> onToggleExpand;
  final ValueChanged<String> onRematch;
  final ValueChanged<String>? onDeleteSegment;

  @override
  Widget build(BuildContext context) {
    final header = Row(
      children: [
        Text(
          'Private Segments',
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeItem,
            fontWeight: FontWeight.w700,
            color: analyticsTextColor(context),
          ),
        ),
        const SizedBox(width: 4),
        const TrainingMetricInfoButton(topic: TrainingMetricInfoTopic.segments),
      ],
    );

    if (segments.isEmpty) {
      return AnalyticsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: UIConstants.paddingSmall),
            const AdaptiveEmptyStateText(
              message:
                  'No private segments yet. Create segments from activities.',
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: UIConstants.paddingCompact),
        for (var i = 0; i < segments.length; i++) ...[
          _SegmentCard(
            segment: segments[i],
            isExpanded: expandedSegmentId == segments[i].id,
            isLoadingEfforts: loadingEffortsSegmentId == segments[i].id,
            isRematching: rematchingSegmentId == segments[i].id,
            rematchDisabled: rematchingSegmentId != null,
            isDeleting: deletingSegmentId == segments[i].id,
            deleteDisabled: deletingSegmentId != null,
            efforts: effortsForSegment(segments[i].id),
            onToggleExpand: () => onToggleExpand(segments[i].id),
            onRematch: () => onRematch(segments[i].id),
            onDelete: onDeleteSegment == null
                ? null
                : () => onDeleteSegment!(segments[i].id),
          ),
          if (i < segments.length - 1)
            const SizedBox(height: UIConstants.paddingMedium),
        ],
      ],
    );
  }
}

class _SegmentCard extends StatelessWidget {
  const _SegmentCard({
    required this.segment,
    required this.isExpanded,
    required this.isLoadingEfforts,
    required this.isRematching,
    required this.rematchDisabled,
    required this.isDeleting,
    required this.deleteDisabled,
    required this.efforts,
    required this.onToggleExpand,
    required this.onRematch,
    this.onDelete,
  });

  final PrivateSegmentItem segment;
  final bool isExpanded;
  final bool isLoadingEfforts;
  final bool isRematching;
  final bool rematchDisabled;
  final bool isDeleting;
  final bool deleteDisabled;
  final List<SegmentEffortItem>? efforts;
  final VoidCallback onToggleExpand;
  final VoidCallback onRematch;
  final VoidCallback? onDelete;

  Future<void> _confirmDelete(BuildContext context) async {
    final bool? confirmed;
    if (PlatformUtils.isApplePlatform) {
      confirmed = await showCupertinoDialog<bool>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: const Text('Delete Segment'),
          content: Text(
            'Delete "${segment.name}" and its matched efforts? '
            'This cannot be undone.',
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
    } else {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete Segment'),
          content: Text(
            'Delete "${segment.name}" and its matched efforts? '
            'This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
    }
    if (confirmed == true) {
      onDelete?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final textColor = analyticsTextColor(context);
    final muted = analyticsMutedColor(context);
    final decodedCount = decodePolyline(segment.polyline).length;

    return AnalyticsCard(
      key: ValueKey<String>('segment-card-${segment.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggleExpand,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        segment.name,
                        style: TextStyle(
                          fontSize: AppThemeTokens.fontSizeItem,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${formatSportLabel(segment.sportCategory)} · '
                        '${formatAnalyticsDistance(segment.distanceM)} · '
                        '+${formatAnalyticsElevation(segment.elevationGainM)} · '
                        'v${segment.version}',
                        style: TextStyle(
                          fontSize: AppThemeTokens.fontSizeCaption,
                          color: muted,
                        ),
                      ),
                      if (segment.description != null &&
                          segment.description!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          segment.description!,
                          style: TextStyle(
                            fontSize: AppThemeTokens.fontSizeHint,
                            color: muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  isExpanded ? Icons.expand_less : Icons.expand_more,
                  color: muted,
                ),
              ],
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Created ${formatAnalyticsDate(segment.createdAt)} · '
                  '$decodedCount pts',
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeCaption,
                    color: muted,
                  ),
                ),
              ),
              if (onDelete != null) ...[
                IconButton(
                  key: ValueKey<String>('segment-delete-${segment.id}'),
                  tooltip: 'Delete segment',
                  icon: isDeleting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: AdaptiveLoadingIndicator(),
                        )
                      : Icon(Icons.delete_outline, color: brand.hr, size: 20),
                  onPressed: deleteDisabled
                      ? null
                      : () => unawaited(_confirmDelete(context)),
                ),
                const SizedBox(width: 4),
              ],
              AdaptiveButton(
                label: isRematching ? 'Matching...' : 'Rematch',
                variant: AdaptiveButtonVariant.secondary,
                onPressed: rematchDisabled ? null : onRematch,
              ),
            ],
          ),
          if (isExpanded) ...[
            const SizedBox(height: UIConstants.paddingCompact),
            DecoratedBox(
              decoration: BoxDecoration(color: brand.hairline),
              child: const SizedBox(height: 1, width: double.infinity),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            _buildEffortsBody(context, brand),
          ],
        ],
      ),
    );
  }

  Widget _buildEffortsBody(BuildContext context, BrandColors brand) {
    if (isLoadingEfforts) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: UIConstants.paddingMedium),
        child: Center(child: AdaptiveLoadingIndicator()),
      );
    }

    final items = efforts;
    if (items == null || items.isEmpty) {
      return const AdaptiveEmptyStateText(
        message: 'No matched efforts yet. Tap Rematch to scan activities.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          _SegmentEffortRow(rank: i + 1, effort: items[i], brand: brand),
          if (i < items.length - 1)
            const SizedBox(height: UIConstants.paddingCompact),
        ],
      ],
    );
  }
}

class _SegmentEffortRow extends StatelessWidget {
  const _SegmentEffortRow({
    required this.rank,
    required this.effort,
    required this.brand,
  });

  final int rank;
  final SegmentEffortItem effort;
  final BrandColors brand;

  @override
  Widget build(BuildContext context) {
    final stats = <String>[
      'Moving ${formatAnalyticsDuration(effort.movingSeconds)}',
      if (effort.averageHr != null) '${effort.averageHr!.round()} bpm',
      if (effort.averagePower != null) '${effort.averagePower!.round()} W',
      if (effort.averageSpeed != null)
        '${(effort.averageSpeed! * 3.6).toStringAsFixed(1)} km/h',
    ].join(' · ');

    return Semantics(
      label: '${effort.segmentId} ${effort.activityId}',
      child: Row(
        key: ValueKey<String>('segment-effort-${effort.id}'),
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '#$rank',
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeBody,
                fontWeight: FontWeight.w700,
                color: rank == 1 ? brand.goal : analyticsMutedColor(context),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatAnalyticsDate(effort.achievedAt),
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeBody,
                    fontWeight: FontWeight.w600,
                    color: analyticsTextColor(context),
                  ),
                ),
                Text(
                  stats,
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeCaption,
                    color: analyticsMutedColor(context),
                  ),
                ),
              ],
            ),
          ),
          Text(
            formatAnalyticsDuration(effort.elapsedSeconds),
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeItem,
              fontWeight: FontWeight.w700,
              color: brand.brand,
            ),
          ),
        ],
      ),
    );
  }
}

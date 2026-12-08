import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/goals/models/goal_models.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Card displaying progress towards an active [UserGoalProgress].
class GoalProgressCard extends StatelessWidget {
  const GoalProgressCard({
    super.key,
    required this.progress,
    this.isImperial = false,
    this.onTap,
  });

  final UserGoalProgress progress;
  final bool isImperial;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brand = BrandColors.of(context);
    final pct = progress.effectivePercentage;
    final completed = progress.isCompleted;
    final barColor = completed ? brand.goal : colors.primary;
    final dateFmt = DateFormat('MMM d');
    final rangeLabel =
        '${dateFmt.format(progress.startDate)} – ${dateFmt.format(progress.endDate)}';

    final currentText = formatGoalValue(
      progress.goalType,
      progress.currentValue,
      isImperial: isImperial,
    );
    final targetText = formatGoalValue(
      progress.goalType,
      progress.targetValue,
      isImperial: isImperial,
    );

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(UIConstants.paddingStandard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: barColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      progress.activityType.icon,
                      size: 20,
                      color: barColor,
                    ),
                  ),
                  const SizedBox(width: UIConstants.paddingMedium),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${progress.activityType.label} · '
                              '${progress.goalType.label}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: UIConstants.paddingCompact),
                            _PillBadge(
                              label: progress.interval.label,
                              background: colors.secondaryContainer,
                              foreground: colors.onSecondaryContainer,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          rangeLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _PillBadge(
                    label: '$pct%',
                    background: barColor.withValues(alpha: 0.16),
                    foreground: barColor,
                  ),
                ],
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (pct / 100).clamp(0.0, 1.0),
                  minHeight: 8,
                  color: barColor,
                  backgroundColor: colors.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(height: UIConstants.paddingCompact),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$currentText / $targetText',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (completed)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: brand.goal,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Completed',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: brand.goal,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

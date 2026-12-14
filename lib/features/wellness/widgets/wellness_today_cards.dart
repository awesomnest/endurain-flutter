import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/wellness/models/wellness_models.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Compact summary cards for Steps, Sleep, Resting HR, Weight, and Water.
class WellnessTodayCards extends StatelessWidget {
  const WellnessTodayCards({
    super.key,
    required this.latestSteps,
    required this.latestSleep,
    required this.latestWeight,
    required this.latestWater,
    required this.targets,
    required this.isImperial,
    required this.isSaving,
    required this.onTapSleep,
    required this.onLogWeight,
    required this.onQuickAddWater,
    required this.onLogWater,
  });

  final WellnessStepsRecord? latestSteps;
  final WellnessSleepRecord? latestSleep;
  final WellnessWeightRecord? latestWeight;
  final WellnessWaterRecord? latestWater;
  final WellnessTargets? targets;
  final bool isImperial;
  final bool isSaving;
  final VoidCallback? onTapSleep;
  final VoidCallback onLogWeight;
  final VoidCallback onQuickAddWater;
  final VoidCallback onLogWater;

  @override
  Widget build(BuildContext context) {
    final stepsCount = latestSteps?.steps ?? 0;
    final stepsTarget = targets?.steps ?? 10000;
    final stepsProgress = stepsTarget > 0
        ? (stepsCount / stepsTarget).clamp(0.0, 1.0)
        : 0.0;

    final sleepSec = latestSleep?.totalSleepSeconds;
    final sleepTargetSec = targets?.sleepSeconds ?? 8 * 3600;
    final sleepProgress = sleepSec != null && sleepTargetSec > 0
        ? (sleepSec / sleepTargetSec).clamp(0.0, 1.0)
        : 0.0;

    final waterMl = latestWater?.amountMl ?? 0;
    final waterTargetMl = targets?.waterMl ?? 2500;
    final waterProgress = waterTargetMl > 0
        ? (waterMl / waterTargetMl).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                icon: Icons.directions_walk,
                title: 'Steps',
                value: latestSteps != null ? _formatInt(stepsCount) : '--',
                subtitle: latestSteps != null
                    ? '${latestSteps!.date} · goal ${_formatInt(stepsTarget)}'
                    : 'No steps synced yet',
                source: latestSteps?.source,
                progress: latestSteps != null ? stepsProgress : null,
              ),
            ),
            const SizedBox(width: UIConstants.paddingSmall),
            Expanded(
              child: _MetricCard(
                icon: Icons.bedtime_outlined,
                title: 'Sleep',
                value: sleepSec != null ? formatSleepHours(sleepSec) : '--',
                subtitle: _sleepSubtitle(latestSleep),
                source: latestSleep?.source,
                progress: sleepSec != null ? sleepProgress : null,
                onTap: latestSleep != null ? onTapSleep : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: UIConstants.paddingSmall),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                icon: Icons.favorite_outline,
                title: 'Resting HR',
                value: latestSleep?.restingHeartRate != null
                    ? '${latestSleep!.restingHeartRate} bpm'
                    : '--',
                subtitle: latestSleep != null
                    ? 'Overnight · ${latestSleep!.date}'
                    : 'Wear watch to sleep',
                source: latestSleep?.source,
              ),
            ),
            const SizedBox(width: UIConstants.paddingSmall),
            Expanded(
              child: _MetricCard(
                icon: Icons.monitor_weight_outlined,
                title: 'Weight',
                value: latestWeight != null
                    ? _formatWeight(latestWeight!.weightKg, isImperial)
                    : '--',
                subtitle: latestWeight?.bmi != null
                    ? 'BMI ${latestWeight!.bmi!.toStringAsFixed(1)} · ${latestWeight!.date}'
                    : (latestWeight?.date ?? 'Tap to log'),
                source: latestWeight?.source,
                onTap: isSaving ? null : onLogWeight,
                actionLabel: '+ Log',
                onAction: isSaving ? null : onLogWeight,
              ),
            ),
          ],
        ),
        const SizedBox(height: UIConstants.paddingSmall),
        _MetricCard(
          icon: Icons.water_drop_outlined,
          title: 'Water',
          value: latestWater != null
              ? '${(waterMl / 1000).toStringAsFixed(2)} L'
              : '0.00 L',
          subtitle:
              'Goal ${(waterTargetMl / 1000).toStringAsFixed(1)} L${latestWater != null ? ' · ${latestWater!.date}' : ''}',
          source: latestWater?.source,
          progress: waterProgress,
          actionLabel: '+250 ml',
          onAction: isSaving ? null : onQuickAddWater,
          secondaryActionLabel: 'Custom',
          onSecondaryAction: isSaving ? null : onLogWater,
        ),
      ],
    );
  }

  String _sleepSubtitle(WellnessSleepRecord? record) {
    if (record == null) return 'No sleep synced yet';
    final parts = <String>[record.date];
    if (record.sleepScoreOverall != null) {
      parts.add('Score ${record.sleepScoreOverall}');
    }
    return parts.join(' · ');
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    this.source,
    this.progress,
    this.onTap,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final String? source;
  final double? progress;
  final VoidCallback? onTap;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = Padding(
      padding: const EdgeInsets.all(UIConstants.paddingMedium),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (source == 'wear_os')
                Tooltip(
                  message: 'Synced from Wear OS watch',
                  child: Icon(Icons.watch, size: 16, color: scheme.primary),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ],
          if (actionLabel != null || secondaryActionLabel != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (actionLabel != null)
                  AdaptiveButton(
                    label: actionLabel!,
                    variant: AdaptiveButtonVariant.secondary,
                    onPressed: onAction,
                  ),
                if (secondaryActionLabel != null)
                  AdaptiveButton(
                    label: secondaryActionLabel!,
                    variant: AdaptiveButtonVariant.secondary,
                    onPressed: onSecondaryAction,
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: content,
            )
          : content,
    );
  }
}

String formatSleepHours(int totalSeconds) {
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  return '${h}h ${m}m';
}

String _formatWeight(double kg, bool isImperial) {
  if (isImperial) {
    return '${(kg * 2.20462).toStringAsFixed(1)} lb';
  }
  return '${kg.toStringAsFixed(1)} kg';
}

String _formatInt(int value) {
  final str = value.toString();
  final buf = StringBuffer();
  for (var i = 0; i < str.length; i++) {
    final remaining = str.length - i;
    if (i > 0 && remaining % 3 == 0) buf.write(',');
    buf.write(str[i]);
  }
  return buf.toString();
}

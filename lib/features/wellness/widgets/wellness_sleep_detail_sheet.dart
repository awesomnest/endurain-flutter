import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/wellness/models/wellness_models.dart';
import 'package:endurain/features/wellness/widgets/wellness_today_cards.dart';
import 'package:material_ui/material_ui.dart';

/// Displays one night's sleep summary, stage durations, HR stats, and a
/// color-coded hypnogram timeline bar in a modal bottom sheet.
Future<void> showWellnessSleepDetailSheet(
  BuildContext context,
  WellnessSleepRecord sleep,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _SleepDetailContent(sleep: sleep),
  );
}

class _SleepDetailContent extends StatelessWidget {
  const _SleepDetailContent({required this.sleep});

  final WellnessSleepRecord sleep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          UIConstants.paddingStandard,
          0,
          UIConstants.paddingStandard,
          UIConstants.paddingLarge,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sleep · ${sleep.date}',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (sleep.sleepStartLocal != null &&
                            sleep.sleepEndLocal != null)
                          Text(
                            '${_hhmm(sleep.sleepStartLocal!)} → ${_hhmm(sleep.sleepEndLocal!)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (sleep.sleepScoreOverall != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        'Score ${sleep.sleepScoreOverall}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: UIConstants.paddingStandard),
              if (sleep.stages.isNotEmpty) ...[
                Text(
                  'Hypnogram',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                _HypnogramBar(stages: sleep.stages),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (sleep.totalSleepSeconds != null)
                    _StatPill(
                      label: 'Total',
                      value: formatSleepHours(sleep.totalSleepSeconds!),
                    ),
                  if (sleep.deepSleepSeconds != null)
                    _StatPill(
                      label: 'Deep',
                      value: formatSleepHours(sleep.deepSleepSeconds!),
                      color: const Color(0xFF1D4ED8),
                    ),
                  if (sleep.lightSleepSeconds != null)
                    _StatPill(
                      label: 'Light',
                      value: formatSleepHours(sleep.lightSleepSeconds!),
                      color: const Color(0xFF38BDF8),
                    ),
                  if (sleep.remSleepSeconds != null)
                    _StatPill(
                      label: 'REM',
                      value: formatSleepHours(sleep.remSleepSeconds!),
                      color: const Color(0xFF8B5CF6),
                    ),
                  if (sleep.awakeSleepSeconds != null &&
                      sleep.awakeSleepSeconds! > 0)
                    _StatPill(
                      label: 'Awake',
                      value: formatSleepHours(sleep.awakeSleepSeconds!),
                      color: const Color(0xFFF59E0B),
                    ),
                  if (sleep.napTimeSeconds != null && sleep.napTimeSeconds! > 0)
                    _StatPill(
                      label: 'Naps',
                      value: formatSleepHours(sleep.napTimeSeconds!),
                    ),
                ],
              ),
              const SizedBox(height: UIConstants.paddingStandard),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (sleep.restingHeartRate != null)
                    _StatPill(
                      label: 'Resting HR',
                      value: '${sleep.restingHeartRate} bpm',
                    ),
                  if (sleep.avgHeartRate != null)
                    _StatPill(
                      label: 'Avg HR',
                      value: '${sleep.avgHeartRate} bpm',
                    ),
                  if (sleep.minHeartRate != null)
                    _StatPill(
                      label: 'Min HR',
                      value: '${sleep.minHeartRate} bpm',
                    ),
                  if (sleep.maxHeartRate != null)
                    _StatPill(
                      label: 'Max HR',
                      value: '${sleep.maxHeartRate} bpm',
                    ),
                  if (sleep.awakeCount != null)
                    _StatPill(label: 'Awakenings', value: '${sleep.awakeCount}'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _hhmm(String iso) {
    final tIndex = iso.indexOf('T');
    if (tIndex >= 0 && iso.length >= tIndex + 6) {
      return iso.substring(tIndex + 1, tIndex + 6);
    }
    return iso;
  }
}

class _HypnogramBar extends StatelessWidget {
  const _HypnogramBar({required this.stages});

  final List<WellnessSleepStage> stages;

  @override
  Widget build(BuildContext context) {
    final total = stages.fold<int>(0, (sum, s) => sum + s.durationSeconds);
    if (total <= 0) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            for (final stage in stages)
              if (stage.durationSeconds > 0)
                Expanded(
                  flex: stage.durationSeconds,
                  child: Container(color: _colorFor(stage.stageType)),
                ),
          ],
        ),
      ),
    );
  }

  Color _colorFor(String type) {
    return switch (type.toLowerCase()) {
      'deep' => const Color(0xFF1D4ED8),
      'rem' => const Color(0xFF8B5CF6),
      'awake' => const Color(0xFFF59E0B),
      _ => const Color(0xFF38BDF8),
    };
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (color != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            '$label: ',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Topics explained by [TrainingMetricInfoButton].
enum TrainingMetricInfoTopic {
  paceZones,
  hrZones,
  powerZones,
  trainingLoad,
  fitnessPmc,
  progressions,
  bestEfforts,
  heatmap,
  segments,
  eddingtonRewind,
}

/// Compact info (`i`) icon button that opens an adaptive explanation dialog
/// for training zones, Elevate training load, PMC, progressions, PRs, heatmap,
/// private segments, and Eddington/Rewind metrics.
class TrainingMetricInfoButton extends StatelessWidget {
  const TrainingMetricInfoButton({
    super.key,
    required this.topic,
    this.iconSize = 17,
  });

  final TrainingMetricInfoTopic topic;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final content = _contentFor(topic);
    final theme = Theme.of(context);
    return IconButton(
      tooltip: 'About ${content.title}',
      icon: Icon(
        Icons.info_outline,
        size: iconSize,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      visualDensity: VisualDensity.compact,
      splashRadius: 18,
      onPressed: () => unawaited(_showInfoDialog(context, content)),
    );
  }

  Future<void> _showInfoDialog(
    BuildContext context,
    _TopicContent content,
  ) async {
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(content.summary),
        const SizedBox(height: 12),
        for (final bullet in content.bullets) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• '),
                Expanded(child: Text(bullet)),
              ],
            ),
          ),
        ],
        if (content.tip != null) ...[
          const SizedBox(height: 8),
          Text(
            content.tip!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    if (PlatformUtils.isApplePlatform) {
      await showCupertinoDialog<void>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(content.title),
          content: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: DefaultTextStyle.merge(
              textAlign: TextAlign.start,
              child: body,
            ),
          ),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Got it'),
            ),
          ],
        ),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(content.title),
        content: SingleChildScrollView(child: body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  static _TopicContent _contentFor(TrainingMetricInfoTopic topic) {
    return switch (topic) {
      TrainingMetricInfoTopic.paceZones => const _TopicContent(
        title: 'Pace Zones',
        summary:
            'Pace zones break running and walking speed into 5 training bands '
            'anchored to your Running Threshold Pace — the fastest steady pace '
            'you can sustain for about 60 minutes.',
        bullets: <String>[
          'Z1 Recovery: Very easy jogging or warm-up/cool-down pace.',
          'Z2 Easy / Endurance: Conversational aerobic base building.',
          'Z3 Tempo: Comfortably hard sustained aerobic cruise.',
          'Z4 Threshold: Around your 60-minute lactate threshold pace.',
          'Z5 VO2 Max / Anaerobic: Fast intervals and race-pace surges.',
        ],
        tip:
            'You can set or update your Running Threshold Pace in '
            'Analytics → Zones & FTP (Athlete Settings).',
      ),
      TrainingMetricInfoTopic.hrZones => const _TopicContent(
        title: 'Heart Rate Zones',
        summary:
            'Heart Rate Zones divide effort into 5 cardiovascular bands '
            '(Z1–Z5) calculated from your Maximum Heart Rate and Resting '
            'Heart Rate.',
        bullets: <String>[
          'Z1 Recovery: Light circulation and active recovery.',
          'Z2 Endurance: Aerobic efficiency and fat metabolism.',
          'Z3 Tempo: Sustained aerobic conditioning.',
          'Z4 Threshold: High-intensity lactate clearance work.',
          'Z5 Peak / VO2 Max: Maximum aerobic and anaerobic efforts.',
        ],
        tip:
            'Configure your Max HR, Resting HR, or custom HR zones in '
            'Analytics → Zones & FTP (Athlete Settings).',
      ),
      TrainingMetricInfoTopic.powerZones => const _TopicContent(
        title: 'Power Zones',
        summary:
            'Power Zones split cycling wattage into 7 Coggan intensity bands '
            '(Z1–Z7) relative to your Functional Threshold Power (FTP).',
        bullets: <String>[
          'Z1 Active Recovery & Z2 Endurance: Long steady aerobic rides.',
          'Z3 Tempo & Z4 Lactate Threshold: Sustained efforts near FTP.',
          'Z5 VO2 Max: Hard 3–8 minute climbs and intervals.',
          'Z6 Anaerobic & Z7 Neuromuscular: Short maximal sprints.',
        ],
        tip:
            'Set your FTP or custom power zones in Analytics → Zones & FTP '
            '(Athlete Settings) so Stress Score (PSS) matches your fitness.',
      ),
      TrainingMetricInfoTopic.trainingLoad => const _TopicContent(
        title: 'Elevate Training Load',
        summary:
            'Training Load quantifies how hard a single workout stressed your '
            'body and feeds your long-term Performance Management Chart.',
        bullets: <String>[
          'Stress Score (PSS / HRSS / rTSS / TRIMP): Overall session load computed from power, heart rate, or pace (100 ≈ 1 hour at threshold).',
          'Intensity Factor (IF): Ratio of session effort to your threshold (1.00 equals an all-out threshold effort).',
          'Fitness (CTL): Long-term rolling training load average (~42 days).',
          'Fatigue (ATL): Short-term rolling load (~7 days) and Form (TSB = CTL − ATL).',
        ],
      ),
      TrainingMetricInfoTopic.fitnessPmc => const _TopicContent(
        title: 'Fitness, Fatigue & Form (PMC)',
        summary:
            'The Performance Management Chart tracks how daily training stress '
            'builds long-term fitness and short-term fatigue over time.',
        bullets: <String>[
          'Fitness (CTL): 42-day exponentially weighted rolling average of daily stress.',
          'Fatigue (ATL): 7-day rolling average reflecting recent acute load.',
          'Form (TSB = CTL − ATL): Positive values indicate freshness; negative values indicate accumulated fatigue.',
          'Form Zones: Transition (> +25), Fresh (+5 to +25), Neutral (−10 to +5), Optimal (−30 to −10), Overload (< −30).',
        ],
        tip:
            'Touch or drag anywhere on the chart to inspect exact daily CTL, '
            'ATL, TSB, and Form Zone values.',
      ),
      TrainingMetricInfoTopic.progressions => const _TopicContent(
        title: 'Year Progressions',
        summary:
            'Year Progressions overlay cumulative totals from January 1 to '
            'December 31 so you can compare your current year against previous '
            'seasons on the exact same calendar day.',
        bullets: <String>[
          'Steeper slopes show higher weekly training volume or intensity.',
          'Switch between Distance, Time, Climb, Activity Count, and Stress (TSS).',
          'Filter by sport category above to isolate running, cycling, or swimming trends.',
        ],
      ),
      TrainingMetricInfoTopic.bestEfforts => const _TopicContent(
        title: 'Personal Records & Best Efforts',
        summary:
            'Best Efforts automatically scan every recorded activity to find '
            'your all-time fastest standard distances and highest peak power '
            'durations.',
        bullets: <String>[
          'Running PRs track standard distances such as 1K, 5K, 10K, Half Marathon, and Marathon.',
          'Cycling PRs track peak average power windows (5s, 1m, 5m, 20m, 60m).',
          'Run Recompute in the toolbar after uploading historical files to refresh records.',
        ],
      ),
      TrainingMetricInfoTopic.heatmap => const _TopicContent(
        title: 'Activity Heatmap',
        summary:
            'The Activity Heatmap overlays simplified GPS routes from all your '
            'recorded workouts on a single interactive map.',
        bullets: <String>[
          'Roads and trails you frequent accumulate overlapping tracks and glow brighter.',
          'Routes are color-coded by sport (Ride, Run, Swim, Walk, Other).',
          'Use the sport filter chips above to focus on a single discipline.',
        ],
      ),
      TrainingMetricInfoTopic.segments => const _TopicContent(
        title: 'Private Segments',
        summary:
            'Private Segments let you benchmark your own climbs, sprints, and '
            'time-trial stretches locally without sharing routes publicly.',
        bullets: <String>[
          'Every matching pass is automatically timed and ranked from fastest to slowest.',
          'Expand any segment card to inspect elapsed time, moving time, HR, power, and speed.',
          'Tap Rematch to scan older activities whenever you upload new history.',
        ],
      ),
      TrainingMetricInfoTopic.eddingtonRewind => const _TopicContent(
        title: 'Eddington Number & Rewind',
        summary:
            'Rewind summarizes your yearly volume, highlights, streaks, and '
            'Eddington Number milestones.',
        bullets: <String>[
          'Eddington Number (E): The largest integer E where you completed at least E km in a single day on at least E separate days.',
          'Next Milestone (E+1): Shows how many more days of ≥ (E+1) km you need to advance your Eddington number.',
          'Streaks & Highlights: Track consecutive active days alongside your longest ride/run, biggest climb, and hardest effort.',
        ],
      ),
    };
  }
}

class _TopicContent {
  const _TopicContent({
    required this.title,
    required this.summary,
    required this.bullets,
    this.tip,
  });

  final String title;
  final String summary;
  final List<String> bullets;
  final String? tip;
}

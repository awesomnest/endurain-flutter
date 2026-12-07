import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:endurain/shared/widgets/training_metric_info_button.dart';
import 'package:material_ui/material_ui.dart';

/// Card displaying Elevate Training Load scores (Stress Score, IF, TRIMP,
/// HRSS, PSS, rTSS) and HR / Power / Pace zone distribution bars.
class ActivityElevateCard extends StatelessWidget {
  const ActivityElevateCard({super.key, required this.analytics});

  final ServerActivityAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final loadChips = <({String label, String value, Color accent})>[
      if (analytics.stressScore != null)
        (
          label: _stressSourceLabel(analytics.stressSource),
          value: analytics.stressScore!.toStringAsFixed(0),
          accent: brand.brand,
        ),
      if (analytics.intensityFactor != null)
        (
          label: 'Intensity (IF)',
          value: analytics.intensityFactor!.toStringAsFixed(2),
          accent: brand.accent,
        ),
      if (analytics.trimp != null)
        (
          label: 'TRIMP',
          value: analytics.trimp!.toStringAsFixed(0),
          accent: brand.hr,
        ),
      if (analytics.hrss != null)
        (
          label: 'HRSS',
          value: analytics.hrss!.toStringAsFixed(0),
          accent: brand.hr,
        ),
      if (analytics.pss != null)
        (
          label: 'PSS / TSS',
          value: analytics.pss!.toStringAsFixed(0),
          accent: brand.effort,
        ),
      if (analytics.rtss != null)
        (
          label: 'rTSS',
          value: analytics.rtss!.toStringAsFixed(0),
          accent: brand.info,
        ),
    ];

    if (loadChips.isEmpty && !analytics.hasZones) {
      return const SizedBox.shrink();
    }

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
              Icon(Icons.insights_rounded, size: 18, color: brand.brand),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Elevate Training Load',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const TrainingMetricInfoButton(
                topic: TrainingMetricInfoTopic.trainingLoad,
              ),
            ],
          ),
          if (loadChips.isNotEmpty) ...[
            const SizedBox(height: UIConstants.paddingMedium),
            Wrap(
              spacing: UIConstants.paddingCompact,
              runSpacing: UIConstants.paddingCompact,
              children: [
                for (final chip in loadChips)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppThemeTokens.brandDarkSurface
                          : chip.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(
                        AppThemeTokens.radiusInput,
                      ),
                      border: Border.all(color: brand.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          chip.label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          chip.value,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: chip.accent,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          if (analytics.hasHrZones) ...[
            const SizedBox(height: UIConstants.paddingStandard),
            _ZoneBarsBlock(
              title: 'Heart Rate Zones',
              infoTopic: TrainingMetricInfoTopic.hrZones,
              zonesSeconds: analytics.hrZonesSeconds,
              palette: <Color>[
                brand.info,
                brand.goal,
                brand.brand,
                brand.effort,
                brand.hr,
              ],
            ),
          ],
          if (analytics.hasPowerZones) ...[
            const SizedBox(height: UIConstants.paddingStandard),
            _ZoneBarsBlock(
              title: 'Power Zones',
              infoTopic: TrainingMetricInfoTopic.powerZones,
              zonesSeconds: analytics.powerZonesSeconds,
              palette: <Color>[
                brand.info,
                brand.goal,
                brand.brand,
                brand.effort,
                brand.hr,
                brand.accent,
                AppThemeTokens.brandPink,
              ],
            ),
          ],
          if (analytics.hasPaceZones) ...[
            const SizedBox(height: UIConstants.paddingStandard),
            _ZoneBarsBlock(
              title: 'Pace Zones',
              infoTopic: TrainingMetricInfoTopic.paceZones,
              zonesSeconds: analytics.paceZonesSeconds,
              palette: <Color>[
                brand.info,
                brand.goal,
                brand.brand,
                brand.effort,
                brand.hr,
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _stressSourceLabel(String? source) {
    return switch (source?.trim().toLowerCase()) {
      'power' || 'pss' => 'Stress (PSS)',
      'hr' || 'hrss' => 'Stress (HRSS)',
      'pace' || 'rtss' => 'Stress (rTSS)',
      'trimp' => 'Stress (TRIMP)',
      _ => 'Training Load',
    };
  }
}

class _ZoneBarsBlock extends StatelessWidget {
  const _ZoneBarsBlock({
    required this.title,
    required this.infoTopic,
    required this.zonesSeconds,
    required this.palette,
  });

  final String title;
  final TrainingMetricInfoTopic infoTopic;
  final List<double> zonesSeconds;
  final List<Color> palette;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = zonesSeconds.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 4),
            TrainingMetricInfoButton(topic: infoTopic),
          ],
        ),
        const SizedBox(height: UIConstants.paddingCompact),
        for (var i = 0; i < zonesSeconds.length; i++) ...[
          _ZoneBarRow(
            label: 'Z${i + 1}',
            seconds: zonesSeconds[i],
            fraction: (zonesSeconds[i] / total).clamp(0.0, 1.0),
            color: palette[i % palette.length],
          ),
          if (i < zonesSeconds.length - 1) const SizedBox(height: 6),
        ],
      ],
    );
  }
}

class _ZoneBarRow extends StatelessWidget {
  const _ZoneBarRow({
    required this.label,
    required this.seconds,
    required this.fraction,
    required this.color,
  });

  final String label;
  final double seconds;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (fraction * 100).round();
    return Row(
      children: [
        SizedBox(
          width: 28,
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 10,
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction,
                child: Container(color: color),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 82,
          child: Text(
            '${formatFeedDuration(seconds, compact: true)} ($percent%)',
            textAlign: TextAlign.end,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:material_ui/material_ui.dart';

/// Formats a duration in seconds as `Xh Ym`, `Xm Ys`, or `Xs`.
String formatAnalyticsDuration(double seconds) {
  final totalSeconds = seconds.round().clamp(0, 1 << 30);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final remainingSeconds = totalSeconds % 60;

  if (hours > 0) {
    return '${hours}h ${minutes}m';
  }
  if (minutes > 0) {
    return '${minutes}m ${remainingSeconds.toString().padLeft(2, '0')}s';
  }
  return '${remainingSeconds}s';
}

/// Formats meters as kilometers (`12.4 km`) or meters (`850 m`) for short
/// efforts.
String formatAnalyticsDistance(double meters) {
  if (meters >= 1000) {
    final km = meters / 1000.0;
    return km >= 100
        ? '${km.toStringAsFixed(0)} km'
        : '${km.toStringAsFixed(1)} km';
  }
  return '${meters.round()} m';
}

/// Formats elevation gain in meters.
String formatAnalyticsElevation(double meters) => '${meters.round()} m';

/// Formats running pace in seconds per kilometer as `M:SS /km`.
String formatAnalyticsPace(double secondsPerKm) {
  final total = secondsPerKm.round().clamp(0, 1 << 20);
  final minutes = total ~/ 60;
  final seconds = total % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')} /km';
}

/// Formats a UTC [DateTime] as `YYYY-MM-DD`.
String formatAnalyticsDate(DateTime dt) {
  final utc = dt.toUtc();
  final y = utc.year.toString().padLeft(4, '0');
  final m = utc.month.toString().padLeft(2, '0');
  final d = utc.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Formats a backend sport category identifier for display.
String formatSportLabel(String sportCategory) {
  return switch (sportCategory) {
    'all' => 'All',
    'run' => 'Run',
    'ride' => 'Ride',
    'swim' => 'Swim',
    'walk' => 'Walk',
    'other' => 'Other',
    _ => sportCategory,
  };
}

/// Formats a best-effort key (`5k`, `half_marathon`, `power_20m`, …).
String formatEffortKey(String key) {
  return switch (key) {
    '400m' => '400m',
    '1k' => '1K',
    '5k' => '5K',
    '10k' => '10K',
    'half_marathon' => 'Half Marathon',
    'marathon' => 'Marathon',
    'ride_10k' => '10K Ride',
    'ride_20k' => '20K Ride',
    'ride_40k' => '40K Ride',
    'ride_100k' => '100K Ride',
    'power_1m' => '1m Power',
    'power_5m' => '5m Power',
    'power_20m' => '20m Power',
    'power_60m' => '60m Power',
    _ => key.replaceAll('_', ' '),
  };
}

/// Formats a 1-based calendar month number (`1..12`) as a three-letter label.
String formatMonthShort(int month) {
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  if (month < 1 || month > 12) return '$month';
  return months[month - 1];
}

/// Formats a 1-based day-of-year (`1..366`) into a short calendar date such as
/// `Aug 14`.
String formatDayOfYearLabel(int dayOfYear) {
  final clamped = dayOfYear.clamp(1, 366);
  if (clamped == 366) {
    return 'Dec 31';
  }
  final date = DateTime.utc(2025, 1, 1).add(Duration(days: clamped - 1));
  return '${formatMonthShort(date.month)} ${date.day}';
}

/// Clean display label for each of the 8 Year Progression metrics.
String formatProgressionMetricLabel(AnalyticsProgressionMetric metric) {
  return switch (metric) {
    AnalyticsProgressionMetric.distance => 'Distance',
    AnalyticsProgressionMetric.time => 'Time Rode',
    AnalyticsProgressionMetric.elapsedTime => 'Total Time',
    AnalyticsProgressionMetric.elevation => 'Climb',
    AnalyticsProgressionMetric.elevationLoss => 'Descent',
    AnalyticsProgressionMetric.count => 'Activities',
    AnalyticsProgressionMetric.stress => 'Load',
    AnalyticsProgressionMetric.calories => 'Calories',
  };
}

/// Full human-readable cumulative readout for a progression [metric] [value].
String formatProgressionMetricValue(
  AnalyticsProgressionMetric metric,
  double value,
) {
  return switch (metric) {
    AnalyticsProgressionMetric.distance => formatAnalyticsDistance(value),
    AnalyticsProgressionMetric.time ||
    AnalyticsProgressionMetric.elapsedTime => formatAnalyticsDuration(value),
    AnalyticsProgressionMetric.elevation ||
    AnalyticsProgressionMetric.elevationLoss => formatAnalyticsElevation(value),
    AnalyticsProgressionMetric.count => '${value.round()}',
    AnalyticsProgressionMetric.stress => '${value.round()} TSS',
    AnalyticsProgressionMetric.calories => '${value.round()} kcal',
  };
}

/// Compact left Y-axis tick label for a progression [metric] [value].
String formatProgressionAxisTick(
  AnalyticsProgressionMetric metric,
  double value,
) {
  if (value <= 0) return '0';
  return switch (metric) {
    AnalyticsProgressionMetric.distance => () {
      final km = value / 1000.0;
      if (km >= 1000) return '${(km / 1000.0).toStringAsFixed(1)}k km';
      if (km >= 10) return '${km.round()} km';
      return '${km.toStringAsFixed(1)} km';
    }(),
    AnalyticsProgressionMetric.time ||
    AnalyticsProgressionMetric.elapsedTime => () {
      final hours = value / 3600.0;
      if (hours >= 10) return '${hours.round()}h';
      if (hours >= 1) return '${hours.toStringAsFixed(1)}h';
      return '${(value / 60.0).round()}m';
    }(),
    AnalyticsProgressionMetric.elevation ||
    AnalyticsProgressionMetric.elevationLoss =>
      value >= 1000
          ? '${(value / 1000.0).toStringAsFixed(1)}k m'
          : '${value.round()} m',
    AnalyticsProgressionMetric.count => '${value.round()}',
    AnalyticsProgressionMetric.stress =>
      value >= 1000
          ? '${(value / 1000.0).toStringAsFixed(1)}k'
          : '${value.round()}',
    AnalyticsProgressionMetric.calories =>
      value >= 1000
          ? '${(value / 1000.0).toStringAsFixed(1)}k'
          : '${value.round()}',
  };
}

/// Formats a signed year-over-year [delta] for [metric] (e.g. `+412 km`).
String formatProgressionDelta(AnalyticsProgressionMetric metric, double delta) {
  final sign = delta > 0 ? '+' : (delta < 0 ? '−' : '');
  return '$sign${formatProgressionMetricValue(metric, delta.abs())}';
}

/// Resolves platform-adaptive primary text color.
Color analyticsTextColor(BuildContext context) {
  if (PlatformUtils.isApplePlatform) {
    return CupertinoColors.label.resolveFrom(context);
  }
  return Theme.of(context).colorScheme.onSurface;
}

/// Resolves platform-adaptive secondary/muted text color.
Color analyticsMutedColor(BuildContext context) {
  if (PlatformUtils.isApplePlatform) {
    return CupertinoColors.secondaryLabel.resolveFrom(context);
  }
  return Theme.of(context).colorScheme.onSurfaceVariant;
}

/// Resolves platform-adaptive card surface color.
Color analyticsCardColor(BuildContext context) {
  if (PlatformUtils.isApplePlatform) {
    return CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    );
  }
  return Theme.of(context).colorScheme.surfaceContainerLow;
}

/// Hairline-bordered card surface matching Endurain's flat design tokens.
class AnalyticsCard extends StatelessWidget {
  const AnalyticsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(UIConstants.paddingStandard),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: analyticsCardColor(context),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        border: Border.all(
          color: brand.hairline,
          width: AppThemeTokens.hairlineWidth,
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Compact KPI value/label tile used across analytics panels.
class AnalyticsKpiTile extends StatelessWidget {
  const AnalyticsKpiTile({
    super.key,
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final primaryText = accentColor ?? analyticsTextColor(context);
    final mutedText = analyticsMutedColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            color: mutedText,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: UIConstants.paddingSmall),
        Text(
          value,
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeSection,
            color: primaryText,
            fontWeight: FontWeight.w700,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

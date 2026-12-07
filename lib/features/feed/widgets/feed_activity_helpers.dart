import 'package:endurain/app/measurement_system_scope.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Visual presentation metadata for a backend `activity_type` string.
@immutable
class FeedSportPresentation {
  const FeedSportPresentation({
    required this.label,
    required this.icon,
    this.isPacePrimary = false,
    this.isVirtual = false,
    this.isRunning = false,
  });

  final String label;
  final IconData icon;

  /// True for sports where pace (`/km` or `/mi`) is the primary speed metric.
  final bool isPacePrimary;

  /// True for virtual platforms (Zwift, etc.).
  final bool isVirtual;

  /// True for running activities (cadence in spm).
  final bool isRunning;
}

/// Visual metadata for an activity visibility value.
@immutable
class FeedVisibilityPresentation {
  const FeedVisibilityPresentation({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// Resolves the active [MeasurementSystem] for [context], subscribing to
/// [MeasurementSystemScope] changes when present.
MeasurementSystem feedMeasurementSystemOf(BuildContext context) {
  final deviceLocale = View.of(context).platformDispatcher.locale;
  return MeasurementSystemScope.of(context, deviceLocale);
}

/// Maps a backend `activity_type` string (or stored integer string) to an icon,
/// label, and primary speed/pace preference.
FeedSportPresentation presentFeedSport(String activityType) {
  final key = activityType.trim().toLowerCase();
  return switch (key) {
    'run' || '1' => const FeedSportPresentation(
      label: 'Run',
      icon: Icons.directions_run_rounded,
      isPacePrimary: true,
      isRunning: true,
    ),
    'trail_run' || '2' => const FeedSportPresentation(
      label: 'Trail Run',
      icon: Icons.terrain_rounded,
      isPacePrimary: true,
      isRunning: true,
    ),
    'virtual_run' || '3' => const FeedSportPresentation(
      label: 'Virtual Run',
      icon: Icons.directions_run_rounded,
      isPacePrimary: true,
      isVirtual: true,
      isRunning: true,
    ),
    'track_run' || '34' => const FeedSportPresentation(
      label: 'Track Run',
      icon: Icons.directions_run_rounded,
      isPacePrimary: true,
      isRunning: true,
    ),
    'treadmill_run' || '40' => const FeedSportPresentation(
      label: 'Treadmill',
      icon: Icons.directions_run_rounded,
      isPacePrimary: true,
      isRunning: true,
    ),
    'ride' || '4' => const FeedSportPresentation(
      label: 'Ride',
      icon: Icons.directions_bike_rounded,
    ),
    'gravel_ride' || '5' => const FeedSportPresentation(
      label: 'Gravel Ride',
      icon: Icons.directions_bike_rounded,
    ),
    'mtb_ride' || '6' => const FeedSportPresentation(
      label: 'MTB Ride',
      icon: Icons.pedal_bike_rounded,
    ),
    'virtual_ride' || '7' => const FeedSportPresentation(
      label: 'Virtual Ride',
      icon: Icons.directions_bike_rounded,
      isVirtual: true,
    ),
    'commuting_ride' || '27' => const FeedSportPresentation(
      label: 'Commute',
      icon: Icons.directions_bike_rounded,
    ),
    'indoor_ride' || '28' => const FeedSportPresentation(
      label: 'Indoor Ride',
      icon: Icons.directions_bike_rounded,
    ),
    'mixed_surface_ride' || '29' => const FeedSportPresentation(
      label: 'Mixed Surface',
      icon: Icons.directions_bike_rounded,
    ),
    'ebike_ride' || '35' => const FeedSportPresentation(
      label: 'E-Bike Ride',
      icon: Icons.electric_bike_rounded,
    ),
    'ebike_mountain_ride' || '36' => const FeedSportPresentation(
      label: 'E-MTB Ride',
      icon: Icons.electric_bike_rounded,
    ),
    'lap_swimming' || '8' => const FeedSportPresentation(
      label: 'Pool Swim',
      icon: Icons.pool_rounded,
      isPacePrimary: true,
    ),
    'open_water_swimming' || '9' => const FeedSportPresentation(
      label: 'Open Water',
      icon: Icons.water_rounded,
      isPacePrimary: true,
    ),
    'walk' || '11' => const FeedSportPresentation(
      label: 'Walk',
      icon: Icons.directions_walk_rounded,
      isPacePrimary: true,
    ),
    'indoor_walk' || '31' => const FeedSportPresentation(
      label: 'Indoor Walk',
      icon: Icons.directions_walk_rounded,
      isPacePrimary: true,
    ),
    'hike' || '12' => const FeedSportPresentation(
      label: 'Hike',
      icon: Icons.hiking_rounded,
      isPacePrimary: true,
    ),
    'rowing' || '13' => const FeedSportPresentation(
      label: 'Rowing',
      icon: Icons.rowing_rounded,
    ),
    'yoga' || '14' => const FeedSportPresentation(
      label: 'Yoga',
      icon: Icons.self_improvement_rounded,
    ),
    'alpine_ski' || '15' => const FeedSportPresentation(
      label: 'Alpine Ski',
      icon: Icons.downhill_skiing_rounded,
    ),
    'nordic_ski' || '16' => const FeedSportPresentation(
      label: 'Nordic Ski',
      icon: Icons.nordic_walking_rounded,
      isPacePrimary: true,
    ),
    'snowboard' || '17' => const FeedSportPresentation(
      label: 'Snowboard',
      icon: Icons.snowboarding_rounded,
    ),
    'strength_training' || '19' => const FeedSportPresentation(
      label: 'Strength',
      icon: Icons.fitness_center_rounded,
    ),
    'crossfit' || '20' => const FeedSportPresentation(
      label: 'CrossFit',
      icon: Icons.fitness_center_rounded,
    ),
    'hiit' || '46' => const FeedSportPresentation(
      label: 'HIIT',
      icon: Icons.bolt_rounded,
    ),
    'tennis' || '21' => const FeedSportPresentation(
      label: 'Tennis',
      icon: Icons.sports_tennis_rounded,
    ),
    'padel' || '39' => const FeedSportPresentation(
      label: 'Padel',
      icon: Icons.sports_tennis_rounded,
    ),
    'soccer' || '38' => const FeedSportPresentation(
      label: 'Soccer',
      icon: Icons.sports_soccer_rounded,
    ),
    'kayaking' || '42' => const FeedSportPresentation(
      label: 'Kayaking',
      icon: Icons.kayaking_rounded,
    ),
    'stand_up_paddling' || '32' => const FeedSportPresentation(
      label: 'SUP',
      icon: Icons.surfing_rounded,
    ),
    'surf' || '33' => const FeedSportPresentation(
      label: 'Surf',
      icon: Icons.surfing_rounded,
    ),
    'sailing' || '43' => const FeedSportPresentation(
      label: 'Sailing',
      icon: Icons.sailing_rounded,
    ),
    'inline_skating' || '45' => const FeedSportPresentation(
      label: 'Skating',
      icon: Icons.roller_skating_rounded,
    ),
    'ice_skate' || '37' => const FeedSportPresentation(
      label: 'Ice Skate',
      icon: Icons.ice_skating_rounded,
    ),
    'cardio_training' || '41' => const FeedSportPresentation(
      label: 'Cardio',
      icon: Icons.monitor_heart_rounded,
    ),
    _ => FeedSportPresentation(
      label: _humanizeActivityType(key),
      icon: Icons.sports_rounded,
    ),
  };
}

String _humanizeActivityType(String raw) {
  if (raw.isEmpty || int.tryParse(raw) != null) {
    return 'Workout';
  }
  return raw
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}

/// Maps backend `visibility` (`public`, `followers`, `private`) to icon+label.
FeedVisibilityPresentation? presentFeedVisibility(String? visibility) {
  return switch (visibility?.trim().toLowerCase()) {
    'public' => const FeedVisibilityPresentation(
      label: 'Public',
      icon: Icons.public_rounded,
    ),
    'followers' => const FeedVisibilityPresentation(
      label: 'Followers',
      icon: Icons.group_rounded,
    ),
    'private' => const FeedVisibilityPresentation(
      label: 'Private',
      icon: Icons.lock_outline_rounded,
    ),
    _ => null,
  };
}

/// Formats distance from meters into km or mi.
String formatFeedDistance(num meters, MeasurementSystem system) {
  final value = meters.toDouble();
  if (!value.isFinite || value <= 0) {
    return system == MeasurementSystem.imperial ? '0 mi' : '0 km';
  }
  if (system == MeasurementSystem.imperial) {
    final miles = UnitConversions.metersToMiles(value);
    return miles >= 100
        ? '${miles.toStringAsFixed(1)} mi'
        : '${miles.toStringAsFixed(2)} mi';
  }
  if (value < 1000) {
    return '${value.round()} m';
  }
  final km = UnitConversions.metersToKilometers(value);
  return km >= 100
      ? '${km.toStringAsFixed(1)} km'
      : '${km.toStringAsFixed(2)} km';
}

/// Formats elevation gain/loss from meters into m or ft.
String formatFeedElevation(num meters, MeasurementSystem system) {
  final value = meters.toDouble();
  if (!value.isFinite) {
    return '—';
  }
  if (system == MeasurementSystem.imperial) {
    final feet = UnitConversions.metersToFeet(value).round();
    return '$feet ft';
  }
  return '${value.round()} m';
}

/// Formats duration in seconds into `1h 24m` or `42:18`.
String formatFeedDuration(double seconds, {bool compact = false}) {
  if (!seconds.isFinite || seconds < 0) {
    return '—';
  }
  final total = seconds.round();
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final secs = total % 60;

  if (compact) {
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    if (minutes > 0) {
      return '${minutes}m ${secs}s';
    }
    return '${secs}s';
  }

  final mm = minutes.toString().padLeft(2, '0');
  final ss = secs.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss';
  }
  return '$minutes:$ss';
}

/// Formats speed from meters per second into `km/h` or `mph`.
String formatFeedSpeed(double metersPerSecond, MeasurementSystem system) {
  if (!metersPerSecond.isFinite || metersPerSecond <= 0) {
    return '—';
  }
  if (system == MeasurementSystem.imperial) {
    final mph = metersPerSecond * 3600.0 / UnitConversions.metersPerMile;
    return '${mph.toStringAsFixed(1)} mph';
  }
  final kmh = metersPerSecond * 3.6;
  return '${kmh.toStringAsFixed(1)} km/h';
}

/// Formats pace from seconds per meter into `m:ss /km` or `m:ss /mi`.
String formatFeedPace(double secondsPerMeter, MeasurementSystem system) {
  if (!secondsPerMeter.isFinite || secondsPerMeter <= 0) {
    return '—';
  }
  final unitMeters = system == MeasurementSystem.imperial
      ? UnitConversions.metersPerMile
      : UnitConversions.metersPerKilometer;
  final totalSeconds = (secondsPerMeter * unitMeters).round();
  if (totalSeconds <= 0 || totalSeconds > 36000) {
    return '—';
  }
  final minutes = totalSeconds ~/ 60;
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  final unit = system == MeasurementSystem.imperial ? '/mi' : '/km';
  return '$minutes:$seconds $unit';
}

/// Formats pace/speed using the sport's preferred metric when available.
String? formatPrimarySpeedOrPace(
  ServerActivitySummary activity,
  MeasurementSystem system,
) {
  final sport = presentFeedSport(activity.activityType);
  if (sport.isPacePrimary) {
    if (!activity.hidePace) {
      final pace =
          activity.pace ??
          (activity.averageSpeed != null && activity.averageSpeed! > 0
              ? 1.0 / activity.averageSpeed!
              : null);
      if (pace != null && pace > 0) {
        return formatFeedPace(pace, system);
      }
    }
    if (!activity.hideSpeed &&
        activity.averageSpeed != null &&
        activity.averageSpeed! > 0) {
      return formatFeedSpeed(activity.averageSpeed!, system);
    }
    return null;
  }

  if (!activity.hideSpeed &&
      activity.averageSpeed != null &&
      activity.averageSpeed! > 0) {
    return formatFeedSpeed(activity.averageSpeed!, system);
  }
  if (!activity.hidePace && activity.pace != null && activity.pace! > 0) {
    return formatFeedPace(activity.pace!, system);
  }
  return null;
}

/// Formats an activity start timestamp cleanly with relative day awareness.
String formatFeedDateTime(
  BuildContext context,
  DateTime? value, {
  bool hideTime = false,
}) {
  if (value == null) {
    return '';
  }
  final local = value.toLocal();
  final locale = Localizations.maybeLocaleOf(context)?.toLanguageTag();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final diffDays = today.difference(day).inDays;

  final timePart = hideTime ? '' : ' · ${DateFormat.jm(locale).format(local)}';
  if (diffDays == 0) {
    return 'Today$timePart';
  }
  if (diffDays == 1) {
    return 'Yesterday$timePart';
  }
  final datePart = local.year == now.year
      ? DateFormat.MMMd(locale).format(local)
      : DateFormat.yMMMd(locale).format(local);
  return '$datePart$timePart';
}

/// Circular athlete avatar with graceful initials fallback.
class FeedUserAvatar extends StatelessWidget {
  const FeedUserAvatar({super.key, required this.owner, this.radius = 20});

  final FeedUserProfile? owner;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark
        ? AppThemeTokens.brandDarkSurface
        : AppThemeTokens.brandLight;
    final fgColor = isDark ? AppThemeTokens.brandYellow : AppThemeTokens.ink;
    final initials = owner?.initials ?? 'A';
    final url = owner?.avatarUrl;

    Widget fallback() => Center(
      child: Text(
        initials,
        style: TextStyle(
          fontSize: radius * 0.72,
          fontWeight: FontWeight.w700,
          color: fgColor,
        ),
      ),
    );

    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: Border.all(color: brand.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: url != null && url.isNotEmpty
          ? Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback(),
            )
          : fallback(),
    );
  }
}

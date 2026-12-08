import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/utils/json_parsing.dart';
import 'package:material_ui/material_ui.dart';

/// Recurrence intervals supported by `/api/v1/profile/goals`.
enum GoalInterval {
  daily,
  weekly,
  monthly,
  yearly;

  String get apiValue => switch (this) {
    GoalInterval.daily => 'daily',
    GoalInterval.weekly => 'weekly',
    GoalInterval.monthly => 'monthly',
    GoalInterval.yearly => 'yearly',
  };

  String get label => switch (this) {
    GoalInterval.daily => 'Daily',
    GoalInterval.weekly => 'Weekly',
    GoalInterval.monthly => 'Monthly',
    GoalInterval.yearly => 'Yearly',
  };

  static GoalInterval fromApi(Object? raw) {
    final value = raw?.toString().toLowerCase();
    return GoalInterval.values.firstWhere(
      (item) => item.apiValue == value,
      orElse: () => GoalInterval.weekly,
    );
  }
}

/// Activity categories supported by `/api/v1/profile/goals`.
enum GoalActivityType {
  run,
  bike,
  swim,
  walk,
  strength,
  cardio;

  String get apiValue => switch (this) {
    GoalActivityType.run => 'run',
    GoalActivityType.bike => 'bike',
    GoalActivityType.swim => 'swim',
    GoalActivityType.walk => 'walk',
    GoalActivityType.strength => 'strength',
    GoalActivityType.cardio => 'cardio',
  };

  String get label => switch (this) {
    GoalActivityType.run => 'Run',
    GoalActivityType.bike => 'Bike',
    GoalActivityType.swim => 'Swim',
    GoalActivityType.walk => 'Walk',
    GoalActivityType.strength => 'Strength',
    GoalActivityType.cardio => 'Cardio',
  };

  IconData get icon => switch (this) {
    GoalActivityType.run => Icons.directions_run_rounded,
    GoalActivityType.bike => Icons.directions_bike_rounded,
    GoalActivityType.swim => Icons.pool_rounded,
    GoalActivityType.walk => Icons.directions_walk_rounded,
    GoalActivityType.strength => Icons.fitness_center_rounded,
    GoalActivityType.cardio => Icons.favorite_outline_rounded,
  };

  static GoalActivityType fromApi(Object? raw) {
    final value = raw?.toString().toLowerCase();
    return GoalActivityType.values.firstWhere(
      (item) => item.apiValue == value,
      orElse: () => GoalActivityType.run,
    );
  }
}

/// Measurable goal metrics supported by `/api/v1/profile/goals`.
enum GoalType {
  distance('distance', 'Distance'),
  duration('duration', 'Duration'),
  elevation('elevation', 'Elevation'),
  calories('calories', 'Calories'),
  activities('activities', 'Activities');

  const GoalType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static GoalType fromApi(Object? raw) {
    final value = raw?.toString().toLowerCase();
    return GoalType.values.firstWhere(
      (item) => item.apiValue == value,
      orElse: () => GoalType.distance,
    );
  }
}

/// A configured goal returned by `GET /api/v1/profile/goals`.
@immutable
class UserGoal {
  const UserGoal({
    required this.id,
    required this.version,
    required this.interval,
    required this.activityType,
    required this.goalType,
    this.goalCalories,
    this.goalActivitiesNumber,
    this.goalDistance,
    this.goalElevation,
    this.goalDuration,
  });

  final String id;
  final int version;
  final GoalInterval interval;
  final GoalActivityType activityType;
  final GoalType goalType;
  final int? goalCalories;
  final int? goalActivitiesNumber;
  final int? goalDistance;
  final int? goalElevation;
  final int? goalDuration;

  int get targetValue => switch (goalType) {
    GoalType.distance => goalDistance ?? 0,
    GoalType.duration => goalDuration ?? 0,
    GoalType.elevation => goalElevation ?? 0,
    GoalType.calories => goalCalories ?? 0,
    GoalType.activities => goalActivitiesNumber ?? 0,
  };

  factory UserGoal.fromJson(Map<String, dynamic> json) {
    return UserGoal(
      id: jsonRequiredString(json['id'], 'id'),
      version: jsonInt(json['version']) ?? 1,
      interval: GoalInterval.fromApi(json['interval']),
      activityType: GoalActivityType.fromApi(json['activity_type']),
      goalType: GoalType.fromApi(json['goal_type']),
      goalCalories: jsonInt(json['goal_calories']),
      goalActivitiesNumber: jsonInt(json['goal_activities_number']),
      goalDistance: jsonInt(json['goal_distance']),
      goalElevation: jsonInt(json['goal_elevation']),
      goalDuration: jsonInt(json['goal_duration']),
    );
  }
}

/// Calculated progress for one goal from `GET /api/v1/profile/goals/results`.
@immutable
class UserGoalProgress {
  const UserGoalProgress({
    required this.goalId,
    required this.interval,
    required this.activityType,
    required this.goalType,
    required this.startDate,
    required this.endDate,
    this.percentageCompleted,
    this.totalCalories,
    this.totalActivitiesNumber,
    this.totalDistance,
    this.totalElevation,
    this.totalDuration,
    this.goalCalories,
    this.goalActivitiesNumber,
    this.goalDistance,
    this.goalElevation,
    this.goalDuration,
  });

  final String goalId;
  final GoalInterval interval;
  final GoalActivityType activityType;
  final GoalType goalType;
  final DateTime startDate;
  final DateTime endDate;
  final int? percentageCompleted;
  final int? totalCalories;
  final int? totalActivitiesNumber;
  final int? totalDistance;
  final int? totalElevation;
  final int? totalDuration;
  final int? goalCalories;
  final int? goalActivitiesNumber;
  final int? goalDistance;
  final int? goalElevation;
  final int? goalDuration;

  int get currentValue => switch (goalType) {
    GoalType.distance => totalDistance ?? 0,
    GoalType.duration => totalDuration ?? 0,
    GoalType.elevation => totalElevation ?? 0,
    GoalType.calories => totalCalories ?? 0,
    GoalType.activities => totalActivitiesNumber ?? 0,
  };

  int get targetValue => switch (goalType) {
    GoalType.distance => goalDistance ?? 0,
    GoalType.duration => goalDuration ?? 0,
    GoalType.elevation => goalElevation ?? 0,
    GoalType.calories => goalCalories ?? 0,
    GoalType.activities => goalActivitiesNumber ?? 0,
  };

  int get effectivePercentage {
    if (percentageCompleted != null) return percentageCompleted!;
    if (targetValue <= 0) return 0;
    return ((currentValue / targetValue) * 100).round().clamp(0, 100);
  }

  bool get isCompleted =>
      effectivePercentage >= 100 ||
      (targetValue > 0 && currentValue >= targetValue);

  factory UserGoalProgress.fromJson(Map<String, dynamic> json) {
    return UserGoalProgress(
      goalId: jsonRequiredString(json['goal_id'], 'goal_id'),
      interval: GoalInterval.fromApi(json['interval']),
      activityType: GoalActivityType.fromApi(json['activity_type']),
      goalType: GoalType.fromApi(json['goal_type']),
      startDate:
          DateTime.tryParse(jsonString(json['start_date']) ?? '') ??
          DateTime.now(),
      endDate:
          DateTime.tryParse(jsonString(json['end_date']) ?? '') ??
          DateTime.now(),
      percentageCompleted: jsonInt(json['percentage_completed']),
      totalCalories: jsonInt(json['total_calories']),
      totalActivitiesNumber: jsonInt(json['total_activities_number']),
      totalDistance: jsonInt(json['total_distance']),
      totalElevation: jsonInt(json['total_elevation']),
      totalDuration: jsonInt(json['total_duration']),
      goalCalories: jsonInt(json['goal_calories']),
      goalActivitiesNumber: jsonInt(json['goal_activities_number']),
      goalDistance: jsonInt(json['goal_distance']),
      goalElevation: jsonInt(json['goal_elevation']),
      goalDuration: jsonInt(json['goal_duration']),
    );
  }
}

/// Validated create/update payload for `/api/v1/profile/goals`.
@immutable
class UserGoalDraft {
  const UserGoalDraft({
    required this.interval,
    required this.activityType,
    required this.goalType,
    this.goalCalories,
    this.goalActivitiesNumber,
    this.goalDistance,
    this.goalElevation,
    this.goalDuration,
  });

  final GoalInterval interval;
  final GoalActivityType activityType;
  final GoalType goalType;
  final int? goalCalories;
  final int? goalActivitiesNumber;
  final int? goalDistance;
  final int? goalElevation;
  final int? goalDuration;

  /// Ensures exactly one target field is set > 0 and matches [goalType].
  void validate() {
    final fields = <GoalType, int?>{
      GoalType.distance: goalDistance,
      GoalType.duration: goalDuration,
      GoalType.elevation: goalElevation,
      GoalType.calories: goalCalories,
      GoalType.activities: goalActivitiesNumber,
    };
    final active = fields[goalType];
    if (active == null || active <= 0) {
      throw ArgumentError(
        'Target for ${goalType.apiValue} must be greater than zero.',
      );
    }
    for (final entry in fields.entries) {
      if (entry.key != goalType && entry.value != null) {
        throw ArgumentError(
          'Only ${goalType.apiValue} target may be set for this goal.',
        );
      }
    }
  }

  Map<String, dynamic> toJson() {
    validate();
    return <String, dynamic>{
      'interval': interval.apiValue,
      'activity_type': activityType.apiValue,
      'goal_type': goalType.apiValue,
      if (goalDistance != null) 'goal_distance': goalDistance,
      if (goalDuration != null) 'goal_duration': goalDuration,
      if (goalElevation != null) 'goal_elevation': goalElevation,
      if (goalCalories != null) 'goal_calories': goalCalories,
      if (goalActivitiesNumber != null)
        'goal_activities_number': goalActivitiesNumber,
    };
  }
}

/// Formats a raw goal value (SI base units) for display.
String formatGoalValue(
  GoalType goalType,
  int value, {
  bool isImperial = false,
}) {
  switch (goalType) {
    case GoalType.distance:
      if (isImperial) {
        final miles = UnitConversions.metersToMiles(value.toDouble());
        return '${miles.toStringAsFixed(miles >= 100 ? 0 : 1)} mi';
      }
      final km = UnitConversions.metersToKilometers(value.toDouble());
      return '${km.toStringAsFixed(km >= 100 ? 0 : 1)} km';
    case GoalType.duration:
      final hours = value ~/ 3600;
      final minutes = (value % 3600) ~/ 60;
      if (hours > 0 && minutes > 0) return '${hours}h ${minutes}m';
      if (hours > 0) return '${hours}h';
      return '${minutes}m';
    case GoalType.elevation:
      if (isImperial) {
        final feet = UnitConversions.metersToFeet(value.toDouble()).round();
        return '$feet ft';
      }
      return '$value m';
    case GoalType.calories:
      return '$value kcal';
    case GoalType.activities:
      return '$value ${value == 1 ? 'activity' : 'activities'}';
  }
}

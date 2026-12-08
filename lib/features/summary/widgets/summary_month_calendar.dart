import 'dart:math' as math;

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/summary/models/summary_models.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// 7-column monthly training calendar honoring [firstDayOfWeek] (`monday`..
/// `sunday`) with volume-shaded day cells and tap-to-inspect daily activities.
class SummaryMonthCalendar extends StatelessWidget {
  const SummaryMonthCalendar({
    super.key,
    required this.month,
    required this.activities,
    required this.selectedDay,
    required this.onSelectDay,
    this.firstDayOfWeek = 'monday',
    this.isImperial = false,
    this.onOpenActivity,
  });

  final DateTime month;
  final List<CalendarDayActivity> activities;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onSelectDay;
  final String firstDayOfWeek;
  final bool isImperial;
  final ValueChanged<String>? onOpenActivity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brand = BrandColors.of(context);

    final startWeekday = _weekdayFromName(firstDayOfWeek);
    final byDay = <int, List<CalendarDayActivity>>{};
    for (final act in activities) {
      if (act.startTime.year == month.year &&
          act.startTime.month == month.month) {
        byDay.putIfAbsent(act.startTime.day, () => <CalendarDayActivity>[]).add(
          act,
        );
      }
    }

    var maxDayVolume = 0.0;
    for (final dayList in byDay.values) {
      final vol = dayList.fold<double>(
        0,
        (sum, item) => sum + (item.distanceMeters > 0 ? item.distanceMeters : 1000),
      );
      maxDayVolume = math.max(maxDayVolume, vol);
    }

    final firstOfMonth = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = (firstOfMonth.weekday - startWeekday + 7) % 7;
    final totalCells = leadingBlanks + daysInMonth;
    final rows = (totalCells / 7).ceil();
    final weekdayLabels = _orderedWeekdayLabels(startWeekday);

    final activeDay =
        selectedDay != null &&
            selectedDay!.year == month.year &&
            selectedDay!.month == month.month
        ? selectedDay!.day
        : null;
    final selectedActivities = activeDay != null
        ? (byDay[activeDay] ?? const <CalendarDayActivity>[])
        : const <CalendarDayActivity>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(UIConstants.paddingMedium),
            child: Column(
              children: [
                Row(
                  children: [
                    for (final label in weekdayLabels)
                      Expanded(
                        child: Center(
                          child: Text(
                            label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: UIConstants.paddingCompact),
                for (var r = 0; r < rows; r++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(
                            child: _buildCell(
                              context: context,
                              dayNumber: r * 7 + c - leadingBlanks + 1,
                              daysInMonth: daysInMonth,
                              byDay: byDay,
                              maxVolume: maxDayVolume,
                              isSelected:
                                  activeDay == (r * 7 + c - leadingBlanks + 1),
                              accent: brand.goal,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        _buildSelectedDayList(context, activeDay, selectedActivities),
      ],
    );
  }

  Widget _buildCell({
    required BuildContext context,
    required int dayNumber,
    required int daysInMonth,
    required Map<int, List<CalendarDayActivity>> byDay,
    required double maxVolume,
    required bool isSelected,
    required Color accent,
  }) {
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: 40);
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dayActs = byDay[dayNumber] ?? const <CalendarDayActivity>[];
    final volume = dayActs.fold<double>(
      0,
      (sum, item) => sum + (item.distanceMeters > 0 ? item.distanceMeters : 1000),
    );
    final intensity = maxVolume > 0 && volume > 0
        ? (0.18 + 0.52 * (volume / maxVolume)).clamp(0.18, 0.7)
        : 0.0;

    return GestureDetector(
      onTap: () => onSelectDay(DateTime(month.year, month.month, dayNumber)),
      child: Container(
        height: 40,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: intensity > 0 ? accent.withValues(alpha: intensity) : null,
          borderRadius: BorderRadius.circular(8),
          border: isSelected
              ? Border.all(color: colors.primary, width: 2)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$dayNumber',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: dayActs.isNotEmpty || isSelected
                    ? FontWeight.w700
                    : FontWeight.w400,
              ),
            ),
            if (dayActs.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 2),
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedDayList(
    BuildContext context,
    int? activeDay,
    List<CalendarDayActivity> items,
  ) {
    final theme = Theme.of(context);
    final title = activeDay == null
        ? 'Tap a day to inspect activities'
        : DateFormat('EEEE, MMM d').format(
            DateTime(month.year, month.month, activeDay),
          );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingMedium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            if (items.isEmpty)
              Text(
                'No activities recorded on this day.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(items[i].name),
                  subtitle: Text(
                    [
                      formatSummaryActivityType(items[i].activityType),
                      formatSummaryDistance(
                        items[i].distanceMeters,
                        isImperial: isImperial,
                      ),
                      formatSummaryDuration(items[i].durationSeconds),
                      if (items[i].elevationGainMeters > 0)
                        formatSummaryElevation(
                          items[i].elevationGainMeters,
                          isImperial: isImperial,
                        ),
                      if (items[i].calories > 0)
                        '${items[i].calories.round()} kcal',
                    ].join(' · '),
                  ),
                  trailing: onOpenActivity != null
                      ? const Icon(Icons.chevron_right_rounded)
                      : null,
                  onTap: onOpenActivity == null
                      ? null
                      : () => onOpenActivity!(items[i].id),
                ),
              ],
          ],
        ),
      ),
    );
  }

  static int _weekdayFromName(String name) {
    return switch (name.toLowerCase()) {
      'sunday' => DateTime.sunday,
      'tuesday' => DateTime.tuesday,
      'wednesday' => DateTime.wednesday,
      'thursday' => DateTime.thursday,
      'friday' => DateTime.friday,
      'saturday' => DateTime.saturday,
      _ => DateTime.monday,
    };
  }

  static List<String> _orderedWeekdayLabels(int startWeekday) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final startIdx = (startWeekday - 1).clamp(0, 6);
    return [for (var i = 0; i < 7; i++) names[(startIdx + i) % 7]];
  }
}

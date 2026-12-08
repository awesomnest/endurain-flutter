import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/summary/controllers/summary_controller.dart';
import 'package:endurain/features/summary/models/summary_models.dart';
import 'package:endurain/features/summary/widgets/summary_bar_chart.dart';
import 'package:endurain/features/summary/widgets/summary_month_calendar.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Weekly/Monthly/Yearly/Lifetime activity summary dashboard with KPI totals,
/// interactive bar breakdown, monthly training calendar, and sport breakdown.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({
    super.key,
    this.controller,
    this.createController,
    this.isImperial = false,
    this.firstDayOfWeek = 'monday',
    this.onOpenActivity,
    this.onOpenGoals,
    this.goalsSummarySlot,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final SummaryController? controller;
  final SummaryController Function()? createController;
  final bool isImperial;
  final String firstDayOfWeek;
  final ValueChanged<String>? onOpenActivity;
  final VoidCallback? onOpenGoals;
  final Widget? goalsSummarySlot;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> with OwnedControllers {
  late final SummaryController _controller;

  static const _commonSports = <String>[
    'run',
    'ride',
    'lap_swimming',
    'walk',
    'hike',
    'strength_training',
  ];

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.load());
  }

  Future<void> _pickAnchorDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _controller.anchorDate,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked != null && mounted) {
      await _controller.setAnchorDate(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Summary',
      actions: [
        if (widget.onOpenGoals != null)
          IconButton(
            tooltip: 'Goals',
            onPressed: widget.onOpenGoals,
            icon: const Icon(Icons.flag_outlined),
          ),
      ],
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          return RefreshIndicator(
            onRefresh: _controller.load,
            child: ListView(
              padding: readableContentPadding(context),
              children: [
                _buildPeriodTabs(),
                const SizedBox(height: UIConstants.paddingMedium),
                if (_controller.period != SummaryPeriod.lifetime) ...[
                  _buildDateNavigation(context),
                  const SizedBox(height: UIConstants.paddingMedium),
                ],
                _buildSportFilters(),
                const SizedBox(height: UIConstants.paddingStandard),
                if (_controller.isLoading && _controller.summary == null)
                  const Padding(
                    padding: EdgeInsets.all(UIConstants.paddingLarge),
                    child: Center(child: AdaptiveLoadingIndicator()),
                  )
                else if (_controller.error != null &&
                    _controller.summary == null)
                  _buildErrorCard(context)
                else ...[
                  _buildKpiGrid(context),
                  const SizedBox(height: UIConstants.paddingStandard),
                  if (_controller.period == SummaryPeriod.month) ...[
                    _buildMonthViewToggle(),
                    const SizedBox(height: UIConstants.paddingMedium),
                  ],
                  if (_controller.period == SummaryPeriod.month &&
                      _controller.showCalendar)
                    SummaryMonthCalendar(
                      month: _controller.anchorDate,
                      activities: _controller.monthActivities,
                      selectedDay: _controller.selectedCalendarDay,
                      onSelectDay: _controller.selectCalendarDay,
                      firstDayOfWeek: widget.firstDayOfWeek,
                      isImperial: widget.isImperial,
                      onOpenActivity: widget.onOpenActivity,
                    )
                  else
                    SummaryBarChart(
                      rows: _controller.summary?.breakdown ?? const [],
                      metric: _controller.selectedMetric,
                      onMetricChanged: _controller.setSelectedMetric,
                      isImperial: widget.isImperial,
                    ),
                  const SizedBox(height: UIConstants.paddingStandard),
                  _buildTypeBreakdownCard(context),
                  if (widget.goalsSummarySlot != null) ...[
                    const SizedBox(height: UIConstants.paddingStandard),
                    widget.goalsSummarySlot!,
                  ] else if (widget.onOpenGoals != null) ...[
                    const SizedBox(height: UIConstants.paddingStandard),
                    Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: const Icon(Icons.flag_outlined),
                        title: const Text('Training Goals'),
                        subtitle: const Text(
                          'Track weekly, monthly, and yearly targets',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: widget.onOpenGoals,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPeriodTabs() {
    return SegmentedButton<SummaryPeriod>(
      segments: [
        for (final period in SummaryPeriod.values)
          ButtonSegment<SummaryPeriod>(
            value: period,
            label: Text(period.label),
          ),
      ],
      selected: <SummaryPeriod>{_controller.period},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          unawaited(_controller.setPeriod(selection.first));
        }
      },
    );
  }

  Widget _buildDateNavigation(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous',
            onPressed: _controller.goPrevious,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: InkWell(
              onTap: _pickAnchorDate,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _controller.periodLabel,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.calendar_today_outlined, size: 16),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next',
            onPressed: _controller.canGoNext ? _controller.goNext : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildSportFilters() {
    final available = <String>{
      ..._commonSports,
      if (_controller.summary != null)
        for (final row in _controller.summary!.typeBreakdown) row.activityType,
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          FilterChip(
            label: const Text('All'),
            selected: _controller.activityTypeFilter == null,
            onSelected: (_) => unawaited(_controller.setActivityTypeFilter(null)),
          ),
          const SizedBox(width: 6),
          for (final sport in available) ...[
            FilterChip(
              label: Text(formatSummaryActivityType(sport)),
              selected: _controller.activityTypeFilter == sport,
              onSelected: (selected) => unawaited(
                _controller.setActivityTypeFilter(selected ? sport : null),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _buildKpiGrid(BuildContext context) {
    final totals = _controller.summary?.totals ?? const SummaryMetrics();
    final tiles = <(String, String)>[
      (
        'Distance',
        formatSummaryDistance(
          totals.totalDistance,
          isImperial: widget.isImperial,
        ),
      ),
      ('Time', formatSummaryDuration(totals.totalDuration)),
      (
        'Elevation',
        formatSummaryElevation(
          totals.totalElevationGain,
          isImperial: widget.isImperial,
        ),
      ),
      ('Calories', '${totals.totalCalories.round()} kcal'),
      ('Activities', '${totals.activityCount}'),
    ];
    return Wrap(
      spacing: UIConstants.paddingCompact,
      runSpacing: UIConstants.paddingCompact,
      children: [
        for (final (label, value) in tiles)
          SizedBox(
            width: 116,
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(UIConstants.paddingMedium),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      value,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMonthViewToggle() {
    return SegmentedButton<bool>(
      segments: const [
        ButtonSegment<bool>(
          value: false,
          icon: Icon(Icons.bar_chart_rounded, size: 18),
          label: Text('Breakdown'),
        ),
        ButtonSegment<bool>(
          value: true,
          icon: Icon(Icons.calendar_month_rounded, size: 18),
          label: Text('Calendar'),
        ),
      ],
      selected: <bool>{_controller.showCalendar},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          _controller.setShowCalendar(selection.first);
        }
      },
    );
  }

  Widget _buildTypeBreakdownCard(BuildContext context) {
    final rows = _controller.summary?.typeBreakdown ?? const <SummaryTypeRow>[];
    if (rows.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'By Sport',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(formatSummaryActivityType(rows[i].activityType)),
                subtitle: Text(
                  '${rows[i].metrics.activityCount} '
                  '${rows[i].metrics.activityCount == 1 ? 'activity' : 'activities'} · '
                  '${formatSummaryDuration(rows[i].metrics.totalDuration)}',
                ),
                trailing: Text(
                  formatSummaryDistance(
                    rows[i].metrics.totalDistance,
                    isImperial: widget.isImperial,
                  ),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          children: [
            const Text('Could not load activity summary.'),
            const SizedBox(height: UIConstants.paddingCompact),
            FilledButton(
              onPressed: _controller.load,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

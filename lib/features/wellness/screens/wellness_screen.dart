import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/wellness/controllers/wellness_controller.dart';
import 'package:endurain/features/wellness/models/wellness_models.dart';
import 'package:endurain/features/wellness/widgets/wellness_manual_entry_sheets.dart';
import 'package:endurain/features/wellness/widgets/wellness_sleep_detail_sheet.dart';
import 'package:endurain/features/wellness/widgets/wellness_today_cards.dart';
import 'package:endurain/features/wellness/widgets/wellness_trend_chart.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Mobile Health & Wellness dashboard showing daily Steps, Sleep (+ Hypnogram),
/// Resting HR, Weight, Water, interactive trend charts, and Watch sync.
class WellnessScreen extends StatefulWidget {
  const WellnessScreen({
    super.key,
    required this.isImperial,
    this.controller,
    this.createController,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final bool isImperial;
  final WellnessController? controller;
  final WellnessController Function()? createController;

  @override
  State<WellnessScreen> createState() => _WellnessScreenState();
}

class _WellnessScreenState extends State<WellnessScreen> with OwnedControllers {
  late final WellnessController _controller;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    unawaited(_controller.load());
  }

  Future<void> _openSleepDetail(WellnessSleepRecord item) async {
    final full = await _controller.loadSleepDetail(item.id) ?? item;
    if (!mounted) return;
    await showWellnessSleepDetailSheet(context, full);
  }

  Future<void> _logWeight() async {
    final draft = await showLogWeightSheet(
      context,
      isImperial: widget.isImperial,
      current: _controller.latestWeight,
    );
    if (draft == null || !mounted) return;
    await _controller.logWeight(
      weightKg: draft.weightKg,
      bodyFatPercent: draft.bodyFatPercent,
    );
  }

  Future<void> _logWater() async {
    final amount = await showLogWaterSheet(
      context,
      current: _controller.latestWater,
    );
    if (amount == null || !mounted) return;
    await _controller.logWater(amountMl: amount);
  }

  Future<void> _editTargets() async {
    final draft = await showHealthTargetsSheet(
      context,
      isImperial: widget.isImperial,
      current: _controller.targets,
    );
    if (draft == null || !mounted) return;
    await _controller.saveTargets(
      steps: draft.steps,
      sleepSeconds: draft.sleepSeconds,
      weightKg: draft.weightKg,
      waterMl: draft.waterMl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AdaptiveScaffold(
      title: 'Health & Wellness',
      actions: [
        if (_controller.canSyncWatch)
          IconButton(
            tooltip: 'Sync Watch',
            onPressed: _controller.isSyncingWatch
                ? null
                : () => unawaited(_controller.syncWatchNow()),
            icon: _controller.isSyncingWatch
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.watch),
          ),
        IconButton(
          tooltip: 'Health targets',
          onPressed: _controller.targets == null ? null : _editTargets,
          icon: const Icon(Icons.flag_outlined),
        ),
      ],
      body: _controller.isLoading && _controller.steps.isEmpty
          ? const Center(child: AdaptiveLoadingIndicator())
          : RefreshIndicator(
              onRefresh: _controller.load,
              child: ListView(
                padding: readableContentPadding(context),
                children: [
                  if (_controller.errorMessage case final err?) ...[
                    _Banner(text: err, isError: true),
                    const SizedBox(height: UIConstants.paddingSmall),
                  ],
                  if (_controller.statusMessage case final msg?) ...[
                    _Banner(text: msg, isError: false),
                    const SizedBox(height: UIConstants.paddingSmall),
                  ],
                  WellnessTodayCards(
                    latestSteps: _controller.latestSteps,
                    latestSleep: _controller.latestSleep,
                    latestWeight: _controller.latestWeight,
                    latestWater: _controller.latestWater,
                    targets: _controller.targets,
                    isImperial: widget.isImperial,
                    isSaving: _controller.isSaving,
                    onTapSleep: _controller.latestSleep == null
                        ? null
                        : () => unawaited(
                            _openSleepDetail(_controller.latestSleep!),
                          ),
                    onLogWeight: _logWeight,
                    onQuickAddWater: () => unawaited(
                      _controller.logWater(amountMl: 250, addToToday: true),
                    ),
                    onLogWater: _logWater,
                  ),
                  const SizedBox(height: UIConstants.paddingStandard),
                  WellnessTrendChart(
                    metric: _controller.selectedMetric,
                    interval: _controller.selectedInterval,
                    points: _controller.chartPoints,
                    targets: _controller.targets,
                    isImperial: widget.isImperial,
                    isLoading: _controller.isChartLoading,
                    onMetricChanged: (m) =>
                        unawaited(_controller.selectMetric(m)),
                    onIntervalChanged: (iv) =>
                        unawaited(_controller.selectInterval(iv)),
                  ),
                  if (_controller.sleep.isNotEmpty) ...[
                    const SizedBox(height: UIConstants.paddingStandard),
                    Text(
                      'Recent Sleep',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final night in _controller.sleep.take(7))
                            ListTile(
                              leading: Icon(
                                night.source == 'wear_os'
                                    ? Icons.watch
                                    : Icons.bedtime_outlined,
                                color: scheme.primary,
                              ),
                              title: Text(
                                night.totalSleepSeconds != null
                                    ? formatSleepHours(night.totalSleepSeconds!)
                                    : 'Sleep session',
                              ),
                              subtitle: Text(
                                '${night.date}'
                                '${night.restingHeartRate != null ? ' · RHR ${night.restingHeartRate} bpm' : ''}',
                              ),
                              trailing: night.sleepScoreOverall != null
                                  ? Text(
                                      '${night.sleepScoreOverall}',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: scheme.primary,
                                          ),
                                    )
                                  : const Icon(Icons.chevron_right),
                              onTap: () => unawaited(_openSleepDetail(night)),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (_controller.steps.isNotEmpty) ...[
                    const SizedBox(height: UIConstants.paddingStandard),
                    Text(
                      'Recent Steps',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final day in _controller.steps.take(7))
                            ListTile(
                              leading: Icon(
                                day.source == 'wear_os'
                                    ? Icons.watch
                                    : Icons.directions_walk,
                                color: scheme.primary,
                              ),
                              title: Text('${day.steps} steps'),
                              subtitle: Text(day.date),
                              trailing: day.source == 'wear_os'
                                  ? Text(
                                      'Watch',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(color: scheme.primary),
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: UIConstants.paddingLarge),
                ],
              ),
            ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.isError});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingSmall),
      decoration: BoxDecoration(
        color: isError ? scheme.errorContainer : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: isError ? scheme.onErrorContainer : scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

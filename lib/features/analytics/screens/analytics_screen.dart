import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/map_settings_repository.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/error_localizations.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/controllers/analytics_controller.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/screens/athlete_settings_editor_screen.dart';
import 'package:endurain/features/analytics/widgets/analytics_chrome_widgets.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/athlete_settings_card.dart';
import 'package:endurain/features/analytics/widgets/heatmap_panel_widget.dart';
import 'package:endurain/features/analytics/widgets/pmc_chart_widget.dart';
import 'package:endurain/features/analytics/widgets/progressions_panel_widget.dart';
import 'package:endurain/features/analytics/widgets/rewind_panel_widget.dart';
import 'package:endurain/features/analytics/widgets/segments_panel_widget.dart';
import 'package:endurain/features/analytics/widgets/zones_panel_widget.dart';
import 'package:endurain/l10n/app_localizations.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/map/map_style.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Adaptive Mobile Analytics dashboard switching across Fitness (PMC), Zones,
/// Progressions & PRs, Heatmap, Private Segments, and Rewind / Eddington.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({
    super.key,
    this.controller,
    this.createController,
    this.tileServerUrl = MapConstants.defaultTileServerUrl,
    this.tileAttribution,
    this.mapSettingsRepository,
    this.urlLauncher = const UrlLauncherService(),
    this.onOpenSummary,
    this.onOpenGoals,
    this.onOpenWellness,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  /// Injected controller (tests); otherwise one is built with
  /// [createController] and owned by the screen.
  final AnalyticsController? controller;
  final AnalyticsController Function()? createController;

  /// Tile server URL passed to the Heatmap panel.
  final String tileServerUrl;

  /// Optional tile attribution passed to the Heatmap panel.
  final String? tileAttribution;

  /// Optional map settings repository used to persist heatmap basemap style.
  final MapSettingsRepository? mapSettingsRepository;

  /// URL launcher used for map attribution links.
  final UrlLauncherService urlLauncher;

  /// Optional callback opening the Weekly/Monthly/Yearly Summary & Calendar screen.
  final VoidCallback? onOpenSummary;

  /// Optional callback opening the Goals management & progress screen.
  final VoidCallback? onOpenGoals;

  /// Optional callback opening the Health & Wellness dashboard.
  final VoidCallback? onOpenWellness;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen>
    with OwnedControllers {
  late final AnalyticsController _controller;
  late MapStylePreference _mapStyle;

  static const Map<AnalyticsSection, ({String label, IconData icon})>
  _sectionMeta = <AnalyticsSection, ({String label, IconData icon})>{
    AnalyticsSection.fitness: (
      label: 'Fitness',
      icon: Icons.show_chart_rounded,
    ),
    AnalyticsSection.zones: (
      label: 'Zones',
      icon: Icons.stacked_bar_chart_rounded,
    ),
    AnalyticsSection.progressions: (
      label: 'Progressions',
      icon: Icons.trending_up_rounded,
    ),
    AnalyticsSection.heatmap: (label: 'Heatmap', icon: Icons.map_outlined),
    AnalyticsSection.segments: (label: 'Segments', icon: Icons.flag_outlined),
    AnalyticsSection.rewind: (
      label: 'Rewind',
      icon: Icons.auto_awesome_outlined,
    ),
  };

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    _mapStyle =
        widget.mapSettingsRepository?.cachedMapStyle ?? MapStylePreference.auto;
    if (widget.mapSettingsRepository != null) {
      unawaited(_loadMapStyle());
    }
    unawaited(_controller.refresh());
  }

  Future<void> _loadMapStyle() async {
    final repo = widget.mapSettingsRepository;
    if (repo == null) return;
    try {
      final style = await repo.getMapStyle();
      if (mounted) setState(() => _mapStyle = style);
    } catch (_) {
      // Keep cached map style on storage read error.
    }
  }

  void _handleMapStyleChanged(MapStylePreference style) {
    setState(() => _mapStyle = style);
    final repo = widget.mapSettingsRepository;
    if (repo != null) {
      unawaited(repo.setMapStyle(style));
    }
  }

  Future<void> _openQuickZonesEditor() async {
    final existing = _controller.athleteSettings.isNotEmpty
        ? _controller.athleteSettings.first
        : null;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AthleteSettingsEditorScreen(
          existing: existing,
          onSave: (draft) async {
            if (existing == null) {
              return _controller.createAthleteSettings(
                effectiveFrom: draft.effectiveFrom,
                maxHr: draft.maxHr,
                restingHr: draft.restingHr,
                lthr: draft.lthr,
                ftpWatts: draft.ftpWatts,
                runningThresholdPaceSecKm: draft.runningThresholdPaceSecKm,
                weightKg: draft.weightKg,
                hrZones: draft.hrZones,
                powerZones: draft.powerZones,
                paceZones: draft.paceZones,
              );
            }
            return _controller.updateAthleteSettings(
              existing.id,
              effectiveFrom: draft.effectiveFrom,
              maxHr: draft.maxHr,
              restingHr: draft.restingHr,
              lthr: draft.lthr,
              ftpWatts: draft.ftpWatts,
              runningThresholdPaceSecKm: draft.runningThresholdPaceSecKm,
              weightKg: draft.weightKg,
              hrZones: draft.hrZones,
              powerZones: draft.powerZones,
              paceZones: draft.paceZones,
              version: existing.version,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Analytics',
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => _buildScrollableBody(context),
      ),
    );
  }

  Widget _buildScrollableBody(BuildContext context) {
    final brand = BrandColors.of(context);
    final padding = readableContentPadding(context);
    final content = <Widget>[
      _buildSectionSelector(context, brand),
      const SizedBox(height: UIConstants.paddingCompact),
      _buildSportFilterRow(context, brand),
      const SizedBox(height: UIConstants.paddingMedium),
      _buildToolbarRow(context),
      if (_controller.statusMessage != null) ...[
        const SizedBox(height: UIConstants.paddingCompact),
        AnalyticsStatusBanner(
          message: _controller.statusMessage!,
          color: brand.brand,
        ),
      ],
      if (_controller.error != null) ...[
        const SizedBox(height: UIConstants.paddingCompact),
        AnalyticsErrorBanner(
          message: _formatError(context, _controller.error!),
          color: brand.hr,
          retryKey: const ValueKey<String>('analytics-retry-button'),
          onRetry: () => unawaited(_controller.refresh()),
        ),
      ],
      const SizedBox(height: UIConstants.paddingMedium),
      _buildActivePanel(context),
    ];

    if (PlatformUtils.isApplePlatform) {
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: _controller.refresh),
          SliverPadding(
            padding: padding,
            sliver: SliverList(delegate: SliverChildListDelegate(content)),
          ),
        ],
      );
    }

    return RefreshIndicator.adaptive(
      onRefresh: _controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: content,
      ),
    );
  }

  Widget _buildSectionSelector(BuildContext context, BrandColors brand) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in _sectionMeta.entries) ...[
            Padding(
              padding: const EdgeInsets.only(right: UIConstants.paddingCompact),
              child: AnalyticsPillChip(
                key: ValueKey<String>('analytics-section-${entry.key.name}'),
                label: entry.value.label,
                icon: entry.value.icon,
                selected: _controller.selectedSection == entry.key,
                accentColor: brand.brand,
                onTap: () => unawaited(_controller.selectSection(entry.key)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSportFilterRow(BuildContext context, BrandColors brand) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filter in AnalyticsSportFilter.values) ...[
            Padding(
              padding: const EdgeInsets.only(right: UIConstants.paddingCompact),
              child: AnalyticsPillChip(
                key: ValueKey<String>('analytics-sport-${filter.apiValue}'),
                label: formatSportLabel(filter.apiValue),
                selected: _controller.sportFilter == filter,
                accentColor: brand.accent,
                onTap: () => unawaited(_controller.setSportFilter(filter)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildToolbarRow(BuildContext context) {
    return Wrap(
      spacing: UIConstants.paddingCompact,
      runSpacing: UIConstants.paddingCompact,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _sectionMeta[_controller.selectedSection]?.label ?? 'Analytics',
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeSection,
                fontWeight: FontWeight.w700,
                color: analyticsTextColor(context),
              ),
            ),
            if (_controller.isLoading && _hasCurrentSectionData()) ...[
              const SizedBox(width: UIConstants.paddingCompact),
              const SizedBox(
                width: 16,
                height: 16,
                child: AdaptiveLoadingIndicator(),
              ),
            ],
          ],
        ),
        Wrap(
          spacing: UIConstants.paddingCompact,
          runSpacing: UIConstants.paddingSmall,
          children: [
            if (widget.onOpenWellness != null)
              AdaptiveButton(
                key: const ValueKey<String>('analytics-wellness-button'),
                label: 'Health',
                variant: AdaptiveButtonVariant.secondary,
                icon: const AdaptiveIcon(
                  materialIcon: Icons.favorite_outline,
                  cupertinoIcon: CupertinoIcons.heart,
                  size: 16,
                ),
                onPressed: widget.onOpenWellness,
              ),
            if (widget.onOpenSummary != null)
              AdaptiveButton(
                key: const ValueKey<String>('analytics-summary-button'),
                label: 'Summary',
                variant: AdaptiveButtonVariant.secondary,
                icon: const AdaptiveIcon(
                  materialIcon: Icons.calendar_month_outlined,
                  cupertinoIcon: CupertinoIcons.calendar,
                  size: 16,
                ),
                onPressed: widget.onOpenSummary,
              ),
            if (widget.onOpenGoals != null)
              AdaptiveButton(
                key: const ValueKey<String>('analytics-goals-button'),
                label: 'Goals',
                variant: AdaptiveButtonVariant.secondary,
                icon: const AdaptiveIcon(
                  materialIcon: Icons.flag_outlined,
                  cupertinoIcon: CupertinoIcons.flag,
                  size: 16,
                ),
                onPressed: widget.onOpenGoals,
              ),
            AdaptiveButton(
              key: const ValueKey<String>('analytics-athlete-zones-button'),
              label: 'Zones & FTP',
              variant: AdaptiveButtonVariant.secondary,
              icon: const AdaptiveIcon(
                materialIcon: Icons.tune_rounded,
                cupertinoIcon: CupertinoIcons.slider_horizontal_3,
                size: 16,
              ),
              onPressed: _controller.isSavingAthleteSettings
                  ? null
                  : () => unawaited(_openQuickZonesEditor()),
            ),
            AdaptiveButton(
              key: const ValueKey<String>('analytics-recompute-button'),
              label: _controller.isRecomputing ? 'Recomputing...' : 'Recompute',
              variant: AdaptiveButtonVariant.secondary,
              icon: const AdaptiveIcon(
                materialIcon: Icons.sync,
                cupertinoIcon: CupertinoIcons.arrow_2_circlepath,
                size: 16,
              ),
              onPressed: _controller.isRecomputing
                  ? null
                  : () => unawaited(_controller.recompute()),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActivePanel(BuildContext context) {
    if (_controller.isLoading && !_hasCurrentSectionData()) {
      return const AnalyticsCard(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: UIConstants.paddingLarge),
          child: Center(child: AdaptiveLoadingIndicator()),
        ),
      );
    }

    return switch (_controller.selectedSection) {
      AnalyticsSection.fitness => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PmcChartWidget(
            data: _controller.fitnessTrend,
            selectedDays: _controller.timeframeDays,
            onDaysChanged: (days) =>
                unawaited(_controller.setTimeframeDays(days)),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          AthleteSettingsCard(
            records: _controller.athleteSettings,
            isBusy: _controller.isSavingAthleteSettings,
            onCreate: _controller.createAthleteSettings,
            onUpdate: _controller.updateAthleteSettings,
            onDelete: _controller.deleteAthleteSettings,
          ),
        ],
      ),
      AnalyticsSection.zones => ZonesPanelWidget(
        data: _controller.zoneDistribution,
        selectedMetric: _controller.zoneMetric,
        onMetricChanged: (metric) =>
            unawaited(_controller.setZoneMetric(metric)),
      ),
      AnalyticsSection.progressions => ProgressionsPanelWidget(
        progressions: _controller.yearProgressions,
        bestEfforts: _controller.bestEfforts,
        selectedMetric: _controller.progressionMetric,
        onMetricChanged: (metric) =>
            unawaited(_controller.setProgressionMetric(metric)),
      ),
      AnalyticsSection.heatmap => HeatmapPanelWidget(
        data: _controller.heatmap,
        tileServerUrl: widget.tileServerUrl,
        tileAttribution: widget.tileAttribution,
        urlLauncher: widget.urlLauncher,
        mapStyle: _mapStyle,
        onMapStyleChanged: _handleMapStyleChanged,
        selectedDatePreset: _controller.heatmapDatePreset,
        customStartDate: _controller.heatmapStartDate,
        customEndDate: _controller.heatmapEndDate,
        onDatePresetChanged: (preset) =>
            unawaited(_controller.setHeatmapDatePreset(preset)),
        onCustomDateRangeChanged: (start, end) =>
            unawaited(_controller.setHeatmapCustomDateRange(start, end)),
      ),
      AnalyticsSection.segments => SegmentsPanelWidget(
        segments: _controller.segments,
        expandedSegmentId: _controller.expandedSegmentId,
        loadingEffortsSegmentId: _controller.loadingEffortsSegmentId,
        rematchingSegmentId: _controller.rematchingSegmentId,
        deletingSegmentId: _controller.deletingSegmentId,
        effortsForSegment: _controller.effortsForSegment,
        onToggleExpand: (id) =>
            unawaited(_controller.toggleSegmentExpanded(id)),
        onRematch: (id) => unawaited(_controller.rematchSegment(id)),
        onDeleteSegment: (id) => unawaited(_controller.deleteSegment(id)),
      ),
      AnalyticsSection.rewind => RewindPanelWidget(
        selectedYear: _controller.selectedYear,
        onYearChanged: (year) => unawaited(_controller.setSelectedYear(year)),
        eddington: _controller.eddington,
        calendar: _controller.calendar,
        rewind: _controller.rewind,
      ),
    };
  }

  bool _hasCurrentSectionData() {
    return switch (_controller.selectedSection) {
      AnalyticsSection.fitness => _controller.fitnessTrend != null,
      AnalyticsSection.zones => _controller.zoneDistribution != null,
      AnalyticsSection.progressions =>
        _controller.yearProgressions != null || _controller.bestEfforts != null,
      AnalyticsSection.heatmap => _controller.heatmap != null,
      AnalyticsSection.segments => _controller.segments.isNotEmpty,
      AnalyticsSection.rewind =>
        _controller.eddington != null ||
            _controller.calendar != null ||
            _controller.rewind != null,
    };
  }

  String _formatError(BuildContext context, Object error) {
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      return localizedErrorMessage(error, l10n);
    }
    return error.toString();
  }
}

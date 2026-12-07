import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/error_localizations.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/features/analytics/controllers/analytics_controller.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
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
    this.urlLauncher = const UrlLauncherService(),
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

  /// URL launcher used for map attribution links.
  final UrlLauncherService urlLauncher;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen>
    with OwnedControllers {
  late final AnalyticsController _controller;

  static const Map<AnalyticsSection, String> _sectionLabels =
      <AnalyticsSection, String>{
        AnalyticsSection.fitness: 'Fitness',
        AnalyticsSection.zones: 'Zones',
        AnalyticsSection.progressions: 'Progressions',
        AnalyticsSection.heatmap: 'Heatmap',
        AnalyticsSection.segments: 'Segments',
        AnalyticsSection.rewind: 'Rewind',
      };

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.refresh());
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
        _StatusBanner(message: _controller.statusMessage!, color: brand.brand),
      ],
      if (_controller.error != null) ...[
        const SizedBox(height: UIConstants.paddingCompact),
        _ErrorBanner(
          message: _formatError(context, _controller.error!),
          color: brand.hr,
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
          for (final entry in _sectionLabels.entries) ...[
            Padding(
              padding: const EdgeInsets.only(right: UIConstants.paddingCompact),
              child: _PillChip(
                key: ValueKey<String>('analytics-section-${entry.key.name}'),
                label: entry.value,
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
              child: _PillChip(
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
    return Row(
      children: [
        Expanded(
          child: Text(
            _sectionLabels[_controller.selectedSection] ?? 'Analytics',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeSection,
              fontWeight: FontWeight.w700,
              color: analyticsTextColor(context),
            ),
          ),
        ),
        if (_controller.isLoading && _hasCurrentSectionData()) ...[
          const SizedBox(
            width: 18,
            height: 18,
            child: AdaptiveLoadingIndicator(),
          ),
          const SizedBox(width: UIConstants.paddingCompact),
        ],
        AdaptiveButton(
          key: const ValueKey<String>('analytics-recompute-button'),
          label: _controller.isRecomputing ? 'Recomputing...' : 'Recompute',
          variant: AdaptiveButtonVariant.secondary,
          icon: const AdaptiveIcon(
            materialIcon: Icons.sync,
            cupertinoIcon: CupertinoIcons.arrow_2_circlepath,
            size: 18,
          ),
          onPressed: _controller.isRecomputing
              ? null
              : () => unawaited(_controller.recompute()),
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
      ),
      AnalyticsSection.segments => SegmentsPanelWidget(
        segments: _controller.segments,
        expandedSegmentId: _controller.expandedSegmentId,
        loadingEffortsSegmentId: _controller.loadingEffortsSegmentId,
        rematchingSegmentId: _controller.rematchingSegmentId,
        effortsForSegment: _controller.effortsForSegment,
        onToggleExpand: (id) =>
            unawaited(_controller.toggleSegmentExpanded(id)),
        onRematch: (id) => unawaited(_controller.rematchSegment(id)),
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

class _PillChip extends StatelessWidget {
  const _PillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final backgroundColor = selected
        ? accentColor.withValues(alpha: 0.16)
        : analyticsCardColor(context);
    final borderColor = selected ? accentColor : brand.hairline;
    final foregroundColor = selected
        ? accentColor
        : analyticsTextColor(context);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
            border: Border.all(
              color: borderColor,
              width: AppThemeTokens.hairlineWidth,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: UIConstants.paddingMedium,
              vertical: UIConstants.paddingCompact,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: AppThemeTokens.fontSizeCaption,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: foregroundColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, required this.color});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingMedium),
        child: Text(
          message,
          style: TextStyle(
            fontSize: AppThemeTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.color,
    required this.onRetry,
  });

  final String message;
  final Color color;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: UIConstants.paddingMedium,
          vertical: UIConstants.paddingCompact,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
            AdaptiveButton(
              key: const ValueKey<String>('analytics-retry-button'),
              label: 'Retry',
              variant: AdaptiveButtonVariant.secondary,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/models/measurement_system.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/features/feed/widgets/feed_activity_helpers.dart';
import 'package:material_ui/material_ui.dart';

/// Compact scrollable Laps / Splits table rendered when an activity carries
/// lap records.
class ActivityLapsSection extends StatelessWidget {
  const ActivityLapsSection({
    super.key,
    required this.activity,
    required this.laps,
    this.measurementSystem,
  });

  final ServerActivitySummary activity;
  final List<ServerActivityLap> laps;
  final MeasurementSystem? measurementSystem;

  @override
  Widget build(BuildContext context) {
    if (laps.isEmpty || activity.hideLaps) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final system = measurementSystem ?? feedMeasurementSystemOf(context);
    final sport = presentFeedSport(activity.activityType);
    final showPace = sport.isPacePrimary && !activity.hidePace;
    final showSpeed = !showPace && !activity.hideSpeed;
    final showHr =
        !activity.hideHr && laps.any((lap) => (lap.avgHeartRate ?? 0) > 0);
    final showPower =
        !activity.hidePower && laps.any((lap) => (lap.avgPower ?? 0) > 0);
    final showAscent =
        !activity.hideElevation &&
        laps.any((lap) => (lap.totalAscent ?? 0) > 0);
    final showCadence =
        !activity.hideCadence && laps.any((lap) => (lap.avgCadence ?? 0) > 0);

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
              Expanded(
                child: Text(
                  'Laps & Splits',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${laps.length} ${laps.length == 1 ? 'lap' : 'laps'}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 36,
              dataRowMaxHeight: 40,
              columnSpacing: 18,
              horizontalMargin: 4,
              dividerThickness: AppThemeTokens.hairlineWidth,
              columns: <DataColumn>[
                const DataColumn(label: Text('#')),
                const DataColumn(label: Text('Distance'), numeric: true),
                const DataColumn(label: Text('Time'), numeric: true),
                if (showPace)
                  const DataColumn(label: Text('Pace'), numeric: true),
                if (showSpeed)
                  const DataColumn(label: Text('Speed'), numeric: true),
                if (showHr)
                  const DataColumn(label: Text('Avg HR'), numeric: true),
                if (showPower)
                  const DataColumn(label: Text('Power'), numeric: true),
                if (showAscent)
                  const DataColumn(label: Text('Elev +'), numeric: true),
                if (showCadence)
                  const DataColumn(label: Text('Cadence'), numeric: true),
              ],
              rows: <DataRow>[
                for (var i = 0; i < laps.length; i++)
                  _buildRow(
                    index: i,
                    lap: laps[i],
                    system: system,
                    showPace: showPace,
                    showSpeed: showSpeed,
                    showHr: showHr,
                    showPower: showPower,
                    showAscent: showAscent,
                    showCadence: showCadence,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  DataRow _buildRow({
    required int index,
    required ServerActivityLap lap,
    required MeasurementSystem system,
    required bool showPace,
    required bool showSpeed,
    required bool showHr,
    required bool showPower,
    required bool showAscent,
    required bool showCadence,
  }) {
    const tabular = TextStyle(
      fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
    );

    String paceText() {
      final pace =
          lap.enhancedAvgPace ??
          (lap.enhancedAvgSpeed != null && lap.enhancedAvgSpeed! > 0
              ? 1.0 / lap.enhancedAvgSpeed!
              : null);
      return pace != null && pace > 0 ? formatFeedPace(pace, system) : '—';
    }

    String speedText() {
      final speed = lap.enhancedAvgSpeed;
      return speed != null && speed > 0 ? formatFeedSpeed(speed, system) : '—';
    }

    return DataRow(
      cells: <DataCell>[
        DataCell(Text('${index + 1}', style: tabular)),
        DataCell(
          Text(
            lap.totalDistance != null && lap.totalDistance! > 0
                ? formatFeedDistance(lap.totalDistance!, system)
                : '—',
            style: tabular,
          ),
        ),
        DataCell(
          Text(
            lap.activeTimeSeconds != null && lap.activeTimeSeconds! > 0
                ? formatFeedDuration(lap.activeTimeSeconds!)
                : '—',
            style: tabular,
          ),
        ),
        if (showPace) DataCell(Text(paceText(), style: tabular)),
        if (showSpeed) DataCell(Text(speedText(), style: tabular)),
        if (showHr)
          DataCell(
            Text(
              lap.avgHeartRate != null ? '${lap.avgHeartRate} bpm' : '—',
              style: tabular,
            ),
          ),
        if (showPower)
          DataCell(
            Text(
              lap.avgPower != null ? '${lap.avgPower} W' : '—',
              style: tabular,
            ),
          ),
        if (showAscent)
          DataCell(
            Text(
              lap.totalAscent != null
                  ? formatFeedElevation(lap.totalAscent!, system)
                  : '—',
              style: tabular,
            ),
          ),
        if (showCadence)
          DataCell(
            Text(
              lap.avgCadence != null ? '${lap.avgCadence}' : '—',
              style: tabular,
            ),
          ),
      ],
    );
  }
}

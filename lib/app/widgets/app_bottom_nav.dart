import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/app/navigation/app_routes.dart';
import 'package:endurain/core/diagnostics/diagnostics_scope.dart';
import 'package:endurain/core/diagnostics/diagnostics_service.dart';
import 'package:endurain/l10n/app_localizations.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.feedTab,
    required this.analyticsTab,
    required this.historyTab,
    required this.settingsTab,
    required this.onStartRecording,
    this.isRecordingActive = false,
  });

  /// Builds the landing Activities & Followers feed tab.
  final WidgetBuilder feedTab;

  /// Builds the Elevate analytics tab.
  final WidgetBuilder analyticsTab;

  /// Builds the local recorded / watch / offline upload history tab.
  final WidgetBuilder historyTab;

  /// Builds the settings tab.
  final WidgetBuilder settingsTab;

  /// Opens the live GPS recording map screen.
  final VoidCallback onStartRecording;

  /// Whether a live activity recording is currently active.
  final bool isRecordingActive;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AdaptiveBottomNavigation(
      onTabChanged: (tab) => DiagnosticsScope.of(context).recordBreadcrumbSync(
        DiagnosticsEvents.navigationTabChanged,
        details: {'tab': tab},
      ),
      centerAction: AdaptiveCenterAction(
        tooltip: isRecordingActive ? 'Resume Ride Map' : 'Start Ride',
        materialIcon: isRecordingActive
            ? Icons.radio_button_checked
            : Icons.play_arrow_rounded,
        cupertinoIcon: isRecordingActive
            ? CupertinoIcons.largecircle_fill_circle
            : CupertinoIcons.play_fill,
        onPressed: onStartRecording,
        isActive: isRecordingActive,
      ),
      tabs: [
        AdaptiveTab(
          routeName: AppRoutes.feed,
          label: 'Activities',
          materialIcon: Icons.directions_bike,
          cupertinoIcon: CupertinoIcons.list_bullet,
          builder: feedTab,
        ),
        AdaptiveTab(
          routeName: AppRoutes.analytics,
          label: 'Analytics',
          materialIcon: Icons.insights,
          cupertinoIcon: CupertinoIcons.chart_bar_alt_fill,
          builder: analyticsTab,
        ),
        AdaptiveTab(
          routeName: AppRoutes.history,
          label: 'Uploads',
          materialIcon: Icons.cloud_upload_outlined,
          cupertinoIcon: CupertinoIcons.tray_arrow_up,
          builder: historyTab,
        ),
        AdaptiveTab(
          routeName: AppRoutes.settings,
          label: l10n.settingsTab,
          materialIcon: Icons.settings,
          cupertinoIcon: CupertinoIcons.settings,
          builder: settingsTab,
        ),
      ],
    );
  }
}

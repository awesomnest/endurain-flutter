import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/core/utils/error_localizations.dart';
import 'package:endurain/features/analytics/controllers/analytics_controller.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/athlete_settings_card.dart';
import 'package:endurain/l10n/app_localizations.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Standalone Athlete Zones & FTP management screen opened from Settings so
/// users can manage Max HR, FTP, threshold pace, and custom zones without
/// navigating into Analytics first.
class AthleteZonesScreen extends StatefulWidget {
  const AthleteZonesScreen({super.key, this.controller, this.createController})
    : assert(
        controller != null || createController != null,
        'Pass a controller or a factory for one.',
      );

  final AnalyticsController? controller;
  final AnalyticsController Function()? createController;

  @override
  State<AthleteZonesScreen> createState() => _AthleteZonesScreenState();
}

class _AthleteZonesScreenState extends State<AthleteZonesScreen>
    with OwnedControllers {
  late final AnalyticsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.loadAthleteSettings());
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Athlete Zones & FTP',
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final brand = BrandColors.of(context);
    final padding = readableContentPadding(context);

    if (_controller.isLoading && _controller.athleteSettings.isEmpty) {
      return const Center(child: AdaptiveLoadingIndicator());
    }

    return ListView(
      padding: padding,
      children: [
        if (_controller.statusMessage != null) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: brand.brand.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
              border: Border.all(color: brand.brand.withValues(alpha: 0.4)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(UIConstants.paddingMedium),
              child: Text(
                _controller.statusMessage!,
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                  color: brand.brand,
                ),
              ),
            ),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
        ],
        if (_controller.error != null) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: brand.hr.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
              border: Border.all(color: brand.hr.withValues(alpha: 0.4)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(UIConstants.paddingMedium),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _formatError(context, _controller.error!),
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeCaption,
                        fontWeight: FontWeight.w600,
                        color: brand.hr,
                      ),
                    ),
                  ),
                  AdaptiveButton(
                    label: 'Retry',
                    variant: AdaptiveButtonVariant.secondary,
                    onPressed: () =>
                        unawaited(_controller.loadAthleteSettings()),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
        ],
        AthleteSettingsCard(
          records: _controller.athleteSettings,
          isBusy: _controller.isSavingAthleteSettings,
          onCreate: _controller.createAthleteSettings,
          onUpdate: _controller.updateAthleteSettings,
          onDelete: _controller.deleteAthleteSettings,
        ),
        const SizedBox(height: UIConstants.paddingMedium),
        AnalyticsCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recalculate Historical Zones',
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeBody,
                        fontWeight: FontWeight.w700,
                        color: analyticsTextColor(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'After updating FTP, HR, or zone bounds, recompute to '
                      'refresh training stress and zone splits.',
                      style: TextStyle(
                        fontSize: AppThemeTokens.fontSizeCaption,
                        color: analyticsMutedColor(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: UIConstants.paddingCompact),
              AdaptiveButton(
                label: _controller.isRecomputing ? 'Working...' : 'Recompute',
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
          ),
        ),
      ],
    );
  }

  String _formatError(BuildContext context, Object error) {
    final l10n = AppLocalizations.of(context);
    if (l10n != null) {
      return localizedErrorMessage(error, l10n);
    }
    return error.toString();
  }
}

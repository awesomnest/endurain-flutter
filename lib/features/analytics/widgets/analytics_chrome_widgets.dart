import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Selectable pill chip used for Analytics section tabs and sport filters.
class AnalyticsPillChip extends StatelessWidget {
  const AnalyticsPillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: foregroundColor),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: AppThemeTokens.fontSizeCaption,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: foregroundColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Inline status banner shown on Analytics screens after mutations or recompute.
class AnalyticsStatusBanner extends StatelessWidget {
  const AnalyticsStatusBanner({
    super.key,
    required this.message,
    required this.color,
  });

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

/// Inline error banner with a Retry action for Analytics screens.
class AnalyticsErrorBanner extends StatelessWidget {
  const AnalyticsErrorBanner({
    super.key,
    required this.message,
    required this.color,
    required this.onRetry,
    this.retryKey,
  });

  final String message;
  final Color color;
  final VoidCallback onRetry;
  final Key? retryKey;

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
              key: retryKey,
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

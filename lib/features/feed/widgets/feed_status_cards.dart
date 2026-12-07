import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Compact inline error banner with a retry button, shared across feed and
/// activity detail screens.
class FeedErrorBanner extends StatelessWidget {
  const FeedErrorBanner({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = BrandColors.of(context).hr;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: UIConstants.paddingMedium,
        vertical: UIConstants.paddingCompact,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// Centered empty/error state card with a primary call-to-action button.
class FeedStateCard extends StatelessWidget {
  const FeedStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingLarge),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        border: Border.all(color: brand.hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: UIConstants.paddingMedium),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: UIConstants.paddingStandard),
          AdaptiveButton(label: actionLabel, onPressed: onAction),
        ],
      ),
    );
  }
}

/// Guest-mode prompt shown on `FeedScreen` when no Endurain server is signed
/// in yet.
class FeedGuestCard extends StatelessWidget {
  const FeedGuestCard({super.key, this.onSignIn, this.onOpenLocalHistory});

  final VoidCallback? onSignIn;
  final VoidCallback? onOpenLocalHistory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingLarge),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusCard),
        border: Border.all(color: brand.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.route_rounded, size: 36, color: brand.brand),
          const SizedBox(height: UIConstants.paddingMedium),
          Text(
            'Connect to your Endurain server',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Text(
            'Sign in to browse your synced activities, inspect interactive '
            'maps and Elevate training load, and follow fellow athletes.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: UIConstants.paddingStandard),
          Wrap(
            spacing: UIConstants.paddingMedium,
            runSpacing: UIConstants.paddingCompact,
            children: [
              if (onSignIn != null)
                AdaptiveButton(label: 'Sign In', onPressed: onSignIn),
              if (onOpenLocalHistory != null)
                OutlinedButton.icon(
                  onPressed: onOpenLocalHistory,
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: const Text('Local Recordings'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

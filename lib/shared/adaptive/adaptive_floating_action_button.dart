import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class AdaptiveFloatingActionButton extends StatelessWidget {
  const AdaptiveFloatingActionButton({
    super.key,
    required this.onPressed,
    required this.materialIcon,
    required this.cupertinoIcon,
    this.tooltip,
  });

  final VoidCallback onPressed;
  final IconData materialIcon;
  final IconData cupertinoIcon;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isApplePlatform) {
      final isDark = CupertinoTheme.of(context).brightness == Brightness.dark;
      return SizedBox.square(
        dimension: LocationMarkerConstants.buttonSize,
        child: CupertinoButton.filled(
          padding: EdgeInsets.zero,
          onPressed: onPressed,
          child: Icon(
            cupertinoIcon,
            color: isDark ? AppThemeTokens.brandMid : CupertinoColors.white,
            size: 28,
          ),
        ),
      );
    }

    return FloatingActionButton(
      onPressed: onPressed,
      tooltip: tooltip,
      child: Icon(materialIcon),
    );
  }
}

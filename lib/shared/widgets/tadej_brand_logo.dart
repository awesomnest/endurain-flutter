import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Displays the `tadej` brand mark and optional horizontal wordmark, adapting
/// cleanly to both Light and Dark themes.
class TadejBrandLogo extends StatelessWidget {
  const TadejBrandLogo({
    super.key,
    this.iconSize = 64,
    this.showWordmark = true,
  });

  /// Square dimension of the rounded Midnight Navy `T.` icon mark.
  final double iconSize;

  /// Whether to render the bold `tadej` wordmark alongside the icon mark.
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final assetPath = isDark
        ? 'assets/logo/brand_logo_dark_theme.png'
        : 'assets/logo/brand_logo_light_theme.png';
    final mark = Image.asset(
      assetPath,
      width: iconSize,
      height: iconSize,
      semanticLabel: 'tadej logo',
    );
    if (!showWordmark) {
      return mark;
    }

    final wordmarkColor = isDark
        ? AppThemeTokens.darkForeground
        : AppThemeTokens.ink;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        mark,
        SizedBox(width: iconSize * 0.25),
        Text(
          'tadej',
          style: TextStyle(
            fontSize: iconSize * 0.65,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            height: 1.0,
            color: wordmarkColor,
          ),
        ),
      ],
    );
  }
}

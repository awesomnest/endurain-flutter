import 'package:material_ui/material_ui.dart';

/// Raw design tokens for the tadej brand & UX guidelines.
///
/// This is the single source of truth for brand colors, radii and border
/// widths. Never hardcode hex values in widgets — reference these tokens or,
/// preferably, the resolved `Theme.of(context)` roles and the `BrandColors`
/// theme extension.
class AppThemeTokens {
  const AppThemeTokens._();

  // --- Brand: tadej (Midnight Navy + Maillot Jaune + Maglia Rosa) --------
  static const brandYellow = Color(0xFFFACC15);
  static const brandPink = Color(0xFFEC4899);
  static const brandPinkLightSurface = Color(0xFFFCE7F3);
  static const brandPinkLightForeground = Color(0xFFDB2777);
  static const brandPinkDarkSurface = Color(0xFF4A1533);
  static const brandPinkDarkForeground = Color(0xFFF9A8D4);

  /// Soft Maillot Jaune container tint for Light Mode highlights.
  static const brandLight = Color(0xFFFEF9C3);

  /// Accessible Maillot Jaune gold for text, icons, and chart accents on
  /// Light Mode cards (~4.9:1 WCAG AA contrast on `#FFFFFF`).
  static const brand = Color(0xFFA16207);

  /// Midnight Navy primary for Light Mode chrome, buttons, and focus rings.
  static const brandMid = Color(0xFF111827);

  /// Deep Midnight Navy anchor shade.
  static const brandDark = Color(0xFF0B1120);

  /// Maillot Jaune Yellow primary & foreground on Dark Mode surfaces
  /// (12.4:1 contrast on `#111827`).
  static const brandDarkForeground = brandYellow;

  /// Elevated Midnight Navy surface container in Dark Mode.
  static const brandDarkSurface = Color(0xFF1F2937);

  /// Seed used to derive the harmonious Material color scheme.
  static const primarySeed = brandYellow;

  // --- Semantic accents (identical in light & dark) ----------------------
  static const effort = Color(0xFFF59E0B);
  static const hr = Color(0xFFE24B4A);
  static const info = Color(0xFF378ADD);
  static const goal = Color(0xFF22C55E);

  // --- Neutrals (light) --------------------------------------------------
  static const lightBackground = Color(0xFFF8FAFC);
  static const lightCard = Color(0xFFFFFFFF);
  static const ink = Color(0xFF111827);

  // --- Neutrals (dark) ---------------------------------------------------
  static const darkBackground = Color(0xFF0B1120);
  static const darkCard = Color(0xFF111827);
  static const darkElevatedSurface = Color(0xFF1F2937);
  static const darkOutline = Color(0xFF374151);
  static const darkForeground = Color(0xFFF9FAFB);
  static const darkMutedForeground = Color(0xFF9CA3AF);

  // --- Destructive -------------------------------------------------------
  static const destructive = Color(0xFFEF4444);

  // --- Hairline borders (no shadows on cards) ----------------------------
  static const hairlineLight = Color(0x1A111827); // rgba(17,24,39,0.10)
  static const hairlineDark = darkOutline; // #374151

  // --- Activity-tinted text (reused as the error / muted-variant colors) ---
  static const activityRunningText = Color(0xFFB42318);
  static const activityOtherText = Color(0xFF4B5563);

  // --- Radii -------------------------------------------------------------
  static const double radiusCard = 12.0;
  static const double radiusInput = 8.0;

  // --- Borders -----------------------------------------------------------
  static const double focusedBorderWidth = 2.0;
  static const double hairlineWidth = 1.0;

  // --- Typography roles (shared by Material & Cupertino) -----------------
  static const double fontSizeDisplay = 44.0;
  static const double fontSizePageTitle = 26.0;
  static const double fontSizeCardHeading = 22.0;
  static const double fontSizeSection = 18.0;
  static const double fontSizeItem = 15.0;
  static const double fontSizeBody = 14.0;
  static const double fontSizeHint = 13.0;
  static const double fontSizeCaption = 11.0;
}

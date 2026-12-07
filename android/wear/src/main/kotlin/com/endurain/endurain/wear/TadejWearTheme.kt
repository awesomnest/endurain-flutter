package com.endurain.endurain.wear

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.wear.compose.material3.ColorScheme
import androidx.wear.compose.material3.MaterialTheme

/**
 * Brand OLED dark theme for the tadej Wear OS companion app:
 * - Pure black `#000000` OLED canvas
 * - Midnight Navy `#111827` card/surface containers (`#1F2937` elevated)
 * - Maillot Jaune `#FACC15` primary accent with Midnight Navy `#111827` text
 * - Maglia Rosa `#EC4899` secondary/tertiary accent
 * - Crisp `#FFFFFF` primary text and `#9CA3AF` secondary labels
 *
 * Heart rate zones Z1–Z5 keep their own distinct colors in [HrZone].
 */
internal object TadejWearColors {
    val Background = Color(0xFF000000)
    val MidnightNavy = Color(0xFF111827)
    val DeepNavy = Color(0xFF0B1120)
    val ElevatedNavy = Color(0xFF1F2937)
    val Outline = Color(0xFF374151)
    val MaillotJaune = Color(0xFFFACC15)
    val MaillotJauneDim = Color(0xFFEAB308)
    val MagliaRosa = Color(0xFFEC4899)
    val MagliaRosaDim = Color(0xFFDB2777)
    val MagliaRosaContainer = Color(0xFF4A1533)
    val MagliaRosaOnContainer = Color(0xFFF9A8D4)
    val PrimaryText = Color(0xFFFFFFFF)
    val SecondaryText = Color(0xFF9CA3AF)
    val Error = Color(0xFFEF4444)
    val ErrorContainer = Color(0xFF7F1D1D)
    val OnErrorContainer = Color(0xFFFECACA)
}

internal val TadejWearColorScheme =
    ColorScheme(
        primary = TadejWearColors.MaillotJaune,
        primaryDim = TadejWearColors.MaillotJauneDim,
        primaryContainer = TadejWearColors.ElevatedNavy,
        onPrimary = TadejWearColors.MidnightNavy,
        onPrimaryContainer = TadejWearColors.MaillotJaune,
        secondary = TadejWearColors.MagliaRosa,
        secondaryDim = TadejWearColors.MagliaRosaDim,
        secondaryContainer = TadejWearColors.MagliaRosaContainer,
        onSecondary = TadejWearColors.PrimaryText,
        onSecondaryContainer = TadejWearColors.MagliaRosaOnContainer,
        tertiary = TadejWearColors.MagliaRosa,
        tertiaryDim = TadejWearColors.MagliaRosaDim,
        tertiaryContainer = TadejWearColors.ElevatedNavy,
        onTertiary = TadejWearColors.PrimaryText,
        onTertiaryContainer = TadejWearColors.MagliaRosaOnContainer,
        surfaceContainerLow = TadejWearColors.DeepNavy,
        surfaceContainer = TadejWearColors.MidnightNavy,
        surfaceContainerHigh = TadejWearColors.ElevatedNavy,
        onSurface = TadejWearColors.PrimaryText,
        onSurfaceVariant = TadejWearColors.SecondaryText,
        outline = TadejWearColors.Outline,
        outlineVariant = TadejWearColors.ElevatedNavy,
        background = TadejWearColors.Background,
        onBackground = TadejWearColors.PrimaryText,
        error = TadejWearColors.Error,
        errorDim = TadejWearColors.Error,
        errorContainer = TadejWearColors.ErrorContainer,
        onError = TadejWearColors.PrimaryText,
        onErrorContainer = TadejWearColors.OnErrorContainer,
    )

@Composable
internal fun TadejWearTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = TadejWearColorScheme,
        content = content,
    )
}

package com.calarmapp.calarm.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver

/**
 * The iOS `CalarmAccent` palette, in picker order. Amber is the default. [color] is for dark
 * surfaces, the widget and notifications; on the light board it was close to unreadable (amber
 * 1.7:1), so [onLight] is the same hue dark enough for small text.
 */
enum class CalarmAccent(val key: String, val title: String, val color: Color, val onLight: Color) {
    AMBER("amber", "Amber", Color(0xFFFFB000), Color(0xFF835C00)),
    ORANGE("orange", "Orange", Color(0xFFFF9400), Color(0xFF994C00)),
    CORAL("coral", "Coral", Color(0xFFFF736B), Color(0xFFB03824)),
    ROSE("rose", "Rose", Color(0xFFFF618C), Color(0xFFBB1758)),
    VIOLET("violet", "Violet", Color(0xFF9E73FF), Color(0xFF6D3FE0)),
    SKY("sky", "Sky", Color(0xFF59B8FF), Color(0xFF0965A8)),
    MINT("mint", "Mint", Color(0xFF59E0BF), Color(0xFF0E705C)),
    LIME("lime", "Lime", Color(0xFFB8EB59), Color(0xFF4B6D00));

    fun color(isDark: Boolean): Color = if (isDark) color else onLight

    companion object {
        fun from(key: String) = entries.firstOrNull { it.key == key } ?: AMBER
    }
}

enum class CalarmAppearance(val key: String, val title: String) {
    SYSTEM("system", "System"),
    LIGHT("light", "Light"),
    DARK("dark", "Dark");

    companion object {
        fun from(key: String) = entries.firstOrNull { it.key == key } ?: DARK
    }
}

/** Mirrors iOS `CalarmTheme`: one resolved set of colours, read through [LocalCalarm]. */
@Immutable
data class CalarmPalette(
    val isDark: Boolean,
    val accent: Color,
    val background: Color,
    val surface: Color,
    val surfaceStroke: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val onAccent: Color,
    val toolbarIcon: Color,
    val toolbarIconBackground: Color,
    val destructive: Color,
    val warning: Color,
) {
    val accentMuted get() = if (isDark) accent.copy(alpha = 0.85f) else accent
    /** Dark disc behind the sheet's close and back buttons (iOS glass over the tinted sheet). */
    val sheetButtonFill get() = if (isDark) Color.Black.copy(alpha = 0.28f) else Color.White.copy(alpha = 0.55f)
    val separator get() = surfaceStroke.copy(alpha = surfaceStroke.alpha * 0.6f)

    /** `surface` flattened onto the background, for places that must be opaque. */
    val surfaceOpaque get() = surface.compositeOver(background)

    companion object {
        fun of(accent: Color, dark: Boolean) = if (dark) {
            CalarmPalette(
                isDark = true,
                accent = accent,
                background = Color(0xFF0F0F12),
                surface = Color.White.copy(alpha = 0.06f),
                surfaceStroke = Color.White.copy(alpha = 0.10f),
                textPrimary = Color.White,
                textSecondary = Color.White.copy(alpha = 0.55f),
                onAccent = Color(0xFF0F0F12),
                toolbarIcon = Color.White.copy(alpha = 0.92f),
                toolbarIconBackground = Color.White.copy(alpha = 0.10f),
                destructive = Color(0xFFFF5959),
                warning = Color(0xFFFFA633),
            )
        } else {
            CalarmPalette(
                isDark = false,
                accent = accent,
                background = Color(0xFFF7F7FA),
                surface = Color.Black.copy(alpha = 0.05f),
                surfaceStroke = Color.Black.copy(alpha = 0.10f),
                textPrimary = Color(0xFF1A1A1F),
                textSecondary = Color.Black.copy(alpha = 0.50f),
                onAccent = Color.White,
                toolbarIcon = Color(0xFF1F1F24),
                toolbarIconBackground = Color.Black.copy(alpha = 0.06f),
                destructive = Color(0xFFDB2626),
                warning = Color(0xFFEB730D),
            )
        }
    }
}

val LocalCalarm = staticCompositionLocalOf { CalarmPalette.of(CalarmAccent.AMBER.color, dark = true) }

@Composable
fun CalarmTheme(accent: CalarmAccent = CalarmAccent.AMBER, appearance: CalarmAppearance = CalarmAppearance.DARK, content: @Composable () -> Unit) {
    val dark = when (appearance) {
        CalarmAppearance.SYSTEM -> isSystemInDarkTheme()
        CalarmAppearance.LIGHT -> false
        CalarmAppearance.DARK -> true
    }
    val palette = CalarmPalette.of(accent.color(dark), dark)
    val scheme = if (dark) {
        darkColorScheme(primary = palette.accent, onPrimary = palette.onAccent, background = palette.background, surface = palette.background, onBackground = palette.textPrimary, onSurface = palette.textPrimary)
    } else {
        lightColorScheme(primary = palette.accent, onPrimary = palette.onAccent, background = palette.background, surface = palette.background, onBackground = palette.textPrimary, onSurface = palette.textPrimary)
    }
    CompositionLocalProvider(LocalCalarm provides palette) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}

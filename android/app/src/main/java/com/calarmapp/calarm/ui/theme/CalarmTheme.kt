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

/** The iOS `CalarmAccent` palette, in picker order. Amber is the default. */
enum class CalarmAccent(val key: String, val title: String, val color: Color) {
    AMBER("amber", "Amber", Color(0xFFFFB000)),
    ORANGE("orange", "Orange", Color(0xFFFF9400)),
    CORAL("coral", "Coral", Color(0xFFFF736B)),
    ROSE("rose", "Rose", Color(0xFFFF618C)),
    VIOLET("violet", "Violet", Color(0xFF9E73FF)),
    SKY("sky", "Sky", Color(0xFF59B8FF)),
    MINT("mint", "Mint", Color(0xFF59E0BF)),
    LIME("lime", "Lime", Color(0xFFB8EB59));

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
    val accentMuted get() = accent.copy(alpha = 0.85f)
    val accentSubtle get() = accent.copy(alpha = 0.08f)
    val accentSelected get() = accent.copy(alpha = 0.12f)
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
    val palette = CalarmPalette.of(accent.color, dark)
    val scheme = if (dark) {
        darkColorScheme(primary = palette.accent, onPrimary = palette.onAccent, background = palette.background, surface = palette.background, onBackground = palette.textPrimary, onSurface = palette.textPrimary)
    } else {
        lightColorScheme(primary = palette.accent, onPrimary = palette.onAccent, background = palette.background, surface = palette.background, onBackground = palette.textPrimary, onSurface = palette.textPrimary)
    }
    CompositionLocalProvider(LocalCalarm provides palette) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}

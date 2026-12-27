package com.calarmapp.calarm.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import org.junit.Assert.assertTrue
import org.junit.Test

class CalarmPaletteTest {
    private fun contrast(a: Color, b: Color): Float {
        val (dark, light) = listOf(a.luminance(), b.luminance()).sorted()
        return (light + 0.05f) / (dark + 0.05f)
    }

    /** WCAG AA for small text, on every ground the accent is drawn on. */
    @Test fun everyAccentIsReadableInBothAppearances() {
        for (accent in CalarmAccent.entries) for (dark in listOf(false, true)) {
            val p = CalarmPalette.of(accent.color(dark), dark)
            val grounds = listOf(p.background, p.surfaceOpaque, p.accent.copy(alpha = 0.15f).compositeOver(p.background), p.onAccent)
            grounds.forEach { ground ->
                val ratio = contrast(p.accent, ground)
                assertTrue("${accent.key} dark=$dark on $ground is $ratio", ratio >= 4.5f)
            }
        }
    }
}

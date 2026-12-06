package com.calarmapp.calarm.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object CalarmColors {
    val amber = Color(0xFFFFB000)
    val board = Color(0xFF0B0B0C)
    val tile = Color(0xFF1C1C1F)
    val muted = Color(0xFF8E8E93)
}

@Composable
fun CalarmTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = CalarmColors.amber,
            onPrimary = Color.Black,
            background = CalarmColors.board,
            surface = CalarmColors.board,
            surfaceVariant = CalarmColors.tile,
            onBackground = Color.White,
            onSurface = Color.White,
        ),
        content = content,
    )
}

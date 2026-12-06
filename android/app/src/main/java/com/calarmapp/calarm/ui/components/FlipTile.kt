package com.calarmapp.calarm.ui.components

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.calarmapp.calarm.ui.theme.CalarmType
import com.calarmapp.calarm.ui.theme.LocalCalarm

private val easeIn = CubicBezierEasing(0.42f, 0f, 1f, 1f)

private fun Modifier.half(top: Boolean) = drawWithContent {
    val mid = size.height / 2
    clipRect(top = if (top) 0f else mid, bottom = if (top) mid else size.height) { this@drawWithContent.drawContent() }
}

/**
 * One mechanical split-flap character, ported from iOS `FlipTile`: the old top half falls
 * (250 ms ease-in), then the new bottom half lands with a little bounce (250 ms spring).
 * The animation is read only in draw lambdas, so a ticking board never recomposes per frame.
 */
@Composable
fun FlipTile(char: Char, lit: Boolean, width: Dp = 34.dp, height: Dp = 52.dp) {
    val c = LocalCalarm.current
    val context = LocalContext.current
    var shown by remember { mutableStateOf(char) }
    var previous by remember { mutableStateOf(char) }
    val fall = remember { Animatable(0f) }
    val land = remember { Animatable(0f) }

    LaunchedEffect(char) {
        if (char == shown) return@LaunchedEffect
        previous = shown
        shown = char
        val reduceMotion = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        if (reduceMotion) {
            previous = char
            return@LaunchedEffect
        }
        fall.snapTo(0f)
        land.snapTo(90f)
        fall.animateTo(-90f, tween(250, easing = easeIn))
        land.animateTo(0f, spring(dampingRatio = 0.6f, stiffness = 650f))
        previous = char
        fall.snapTo(0f)
    }

    val ink = if (lit) c.accent else c.textSecondary
    val top = c.surface.compositeOver(c.background)
    val bottom = Color.Black.copy(alpha = if (c.isDark) 0.18f else 0.04f).compositeOver(top)
    val shape = RoundedCornerShape(6.dp)

    @Composable
    fun Face(ch: Char, isTop: Boolean, modifier: Modifier) {
        Box(
            modifier.fillMaxSize().half(isTop).background(if (isTop) top else bottom, shape),
            contentAlignment = Alignment.Center,
        ) { Text(ch.toString(), style = CalarmType.countdown, color = ink, textAlign = TextAlign.Center, maxLines = 1) }
    }

    Box(
        Modifier
            .size(width, height)
            .shadow(3.dp, shape, ambientColor = Color.Black.copy(alpha = if (c.isDark) 0.45f else 0.12f), spotColor = Color.Black.copy(alpha = if (c.isDark) 0.45f else 0.12f))
            .clipToBounds(),
    ) {
        Face(shown, isTop = true, Modifier.drawWithContent {
            drawContent()
            val shade = ((fall.value + 90f) / 90f).coerceIn(0f, 1f) * 0.35f
            if (fall.value != 0f && shade > 0f) clipRect(bottom = size.height / 2) { drawRect(Color.Black.copy(alpha = shade)) }
        })
        Face(previous, isTop = false, Modifier)
        Face(previous, isTop = true, Modifier.graphicsLayer {
            rotationX = fall.value
            transformOrigin = TransformOrigin(0.5f, 0.5f)
            cameraDistance = 2.4f * height.toPx()
            alpha = if (fall.value == 0f || fall.value <= -89.5f) 0f else 1f
        }.drawWithContent {
            drawContent()
            clipRect(bottom = size.height / 2) { drawRect(Color.Black.copy(alpha = kotlin.math.abs(fall.value) / 90f * 0.55f)) }
        })
        Face(shown, isTop = false, Modifier.graphicsLayer {
            rotationX = land.value
            transformOrigin = TransformOrigin(0.5f, 0.5f)
            cameraDistance = 2.4f * height.toPx()
            alpha = if (previous == shown || land.value >= 89.5f) 0f else 1f
        }.drawWithContent {
            drawContent()
            clipRect(top = size.height / 2) { drawRect(Color.Black.copy(alpha = kotlin.math.abs(land.value) / 90f * 0.55f)) }
        })
        Box(Modifier.align(Alignment.Center).fillMaxWidth().height(1.dp).background(c.background))
    }
}

/** `DD : HH : MM : SS` on flip tiles with unit labels underneath (iOS `FlapCountdown`). */
@Composable
fun FlapCountdown(groups: List<String>, units: List<String>, lit: Boolean) {
    val c = LocalCalarm.current
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.Top) {
        groups.forEachIndexed { index, group ->
            if (index > 0) {
                Box(Modifier.height(52.dp), contentAlignment = Alignment.Center) {
                    Text(":", style = CalarmType.countdownSeparator, color = c.textSecondary)
                }
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    group.forEach { FlipTile(it, lit) }
                }
                Text(units[index], style = CalarmType.unitLabel, color = c.textSecondary)
            }
        }
    }
}

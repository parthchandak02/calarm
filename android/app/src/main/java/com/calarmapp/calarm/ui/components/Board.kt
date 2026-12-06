package com.calarmapp.calarm.ui.components

import android.graphics.BlurMaskFilter
import androidx.annotation.DrawableRes
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.calarmapp.calarm.R
import com.calarmapp.calarm.ui.theme.CalarmType
import com.calarmapp.calarm.ui.theme.LocalCalarm

/** A soft coloured glow behind a rounded rect, like SwiftUI `.shadow(color:radius:)` with no offset. */
fun Modifier.glow(color: Color, radius: Dp, corner: Dp) = drawBehind {
    if (color.alpha == 0f) return@drawBehind
    drawIntoCanvas { canvas ->
        val paint = android.graphics.Paint().apply {
            this.color = color.toArgb()
            maskFilter = BlurMaskFilter(radius.toPx(), BlurMaskFilter.Blur.NORMAL)
        }
        canvas.nativeCanvas.drawRoundRect(0f, 0f, size.width, size.height, corner.toPx(), corner.toPx(), paint)
    }
}

/** iOS `CalarmGlassIcon`: a 44dp translucent circle with a hairline rim. */
@Composable
fun GlassIconButton(
    @DrawableRes icon: Int,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    tint: Color? = null,
    fill: Color? = null,
) {
    val c = LocalCalarm.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.92f else 1f, spring(stiffness = Spring.StiffnessMediumLow), label = "glass")
    val rim = if (c.isDark) Color.White.copy(alpha = 0.06f) else Color.Black.copy(alpha = 0.05f)
    Box(
        modifier
            .size(44.dp)
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .clip(CircleShape)
            .background(fill ?: c.toolbarIconBackground)
            .border(BorderStroke(1.dp, rim), CircleShape)
            .clickable(interaction, ripple(), enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { this.contentDescription = contentDescription },
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            painterResource(icon),
            contentDescription = null,
            modifier = Modifier.size(20.dp),
            tint = if (enabled) tint ?: c.toolbarIcon else c.textSecondary,
        )
    }
}

/** Uppercase pixel label followed by a hairline rule (iOS `BoardSectionLabel`). */
@Composable
fun BoardSectionLabel(title: String, modifier: Modifier = Modifier) {
    val c = LocalCalarm.current
    Row(
        modifier.fillMaxWidth().padding(top = 18.dp, bottom = 6.dp).semantics { heading() },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(title.uppercase(), style = CalarmType.boardLabel, color = c.textSecondary, maxLines = 1)
        Box(Modifier.weight(1f).height(1.dp).background(c.surfaceStroke))
    }
}

/** One board row: title, optional detail and dot, trailing content, bottom hairline. */
@Composable
fun BoardLine(
    title: String,
    modifier: Modifier = Modifier,
    detail: String? = null,
    dotColor: Color? = null,
    titleColor: Color? = null,
    onClick: (() -> Unit)? = null,
    trailing: @Composable () -> Unit = {},
) {
    val c = LocalCalarm.current
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .drawBehind { drawRect(c.separator, topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - 1.dp.toPx()), size = androidx.compose.ui.geometry.Size(size.width, 1.dp.toPx())) }
            .padding(vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (dotColor != null) Box(Modifier.size(8.dp).clip(CircleShape).background(dotColor))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = CalarmType.boardTitle, color = titleColor ?: c.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (detail != null) Text(detail, style = CalarmType.boardDetail, color = c.textSecondary, maxLines = 2)
        }
        trailing()
    }
}

@Composable
fun BoardValue(text: String, color: Color? = null, chevron: Boolean = false) {
    val c = LocalCalarm.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        if (text.isNotEmpty()) Text(text, style = CalarmType.boardDetail, color = color ?: c.textSecondary, maxLines = 1)
        if (chevron) Chevron()
    }
}

@Composable
fun Chevron() {
    Icon(painterResource(R.drawable.ic_chevron_right), null, Modifier.size(16.dp), tint = LocalCalarm.current.textSecondary)
}

/** The lit square that means "armed". 18dp, radius 4, accent glow when on. */
@Composable
fun ArmSquare(on: Boolean, modifier: Modifier = Modifier) {
    val c = LocalCalarm.current
    val fill by animateColorAsState(if (on) c.accent else Color.Transparent, spring(dampingRatio = 0.85f, stiffness = Spring.StiffnessMediumLow), label = "arm")
    val stroke by animateColorAsState(if (on) c.accent else c.textSecondary, label = "armStroke")
    val shape = RoundedCornerShape(4.dp)
    Box(
        modifier
            .size(18.dp)
            .glow(if (on) c.accent.copy(alpha = 0.6f) else Color.Transparent, 6.dp, 4.dp)
            .clip(shape)
            .background(fill)
            .border(1.5.dp, stroke, shape),
    )
}

/** `ArmSquare` in a 44dp tap box with a selection haptic. */
@Composable
fun ArmSquareToggle(on: Boolean, label: String, onToggle: () -> Unit, modifier: Modifier = Modifier) {
    val haptics = LocalHapticFeedback.current
    Box(
        modifier
            .size(44.dp)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                role = Role.Switch,
            ) {
                haptics.performHapticFeedback(if (on) HapticFeedbackType.ToggleOff else HapticFeedbackType.ToggleOn)
                onToggle()
            }
            .semantics {
                contentDescription = label
                stateDescription = if (on) "On" else "Off"
            },
        contentAlignment = Alignment.Center,
    ) { ArmSquare(on) }
}

@Composable
fun StatusLight(ok: Boolean) {
    val c = LocalCalarm.current
    val color = if (ok) c.accent else c.destructive
    Box(Modifier.size(8.dp).glow(color.copy(alpha = 0.8f), 4.dp, 4.dp).clip(CircleShape).background(color))
}

/** Full-width outlined (or filled) action, uppercase pixel label. */
@Composable
fun BoardButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    @DrawableRes icon: Int? = null,
    prominent: Boolean = false,
    enabled: Boolean = true,
) {
    val c = LocalCalarm.current
    val shape = RoundedCornerShape(12.dp)
    val content = if (prominent) c.onAccent else c.accent
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .alpha(if (enabled) 1f else 0.5f)
            .clip(shape)
            .then(if (prominent) Modifier.background(c.accent) else Modifier.border(1.5.dp, c.accent.copy(alpha = 0.45f), shape))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) Icon(painterResource(icon), null, Modifier.size(14.dp), tint = content)
        Text(text.uppercase(), style = CalarmType.boardLabel, color = content)
    }
}

/** Single choice as split-flap tiles (iOS `FlapPicker`). */
@Composable
fun FlapPicker(options: List<String>, selected: Int, onSelect: (Int) -> Unit, columns: Int = options.size) {
    val c = LocalCalarm.current
    val haptics = LocalHapticFeedback.current
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        options.indices.chunked(columns).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                row.forEach { i ->
                    val on = i == selected
                    val shape = RoundedCornerShape(6.dp)
                    Box(
                        Modifier
                            .weight(1f)
                            .height(40.dp)
                            .glow(if (on) c.accent.copy(alpha = 0.35f) else Color.Transparent, 8.dp, 6.dp)
                            .clip(shape)
                            .background(if (on) c.accent else c.surfaceOpaque)
                            .clickable(role = Role.RadioButton) {
                                if (!on) haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                                onSelect(i)
                            }
                            .semantics { stateDescription = if (on) "Selected" else "" },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(options[i], style = CalarmType.flapTile, color = if (on) c.onAccent else c.textSecondary, textAlign = TextAlign.Center, maxLines = 1)
                        Box(Modifier.fillMaxWidth().height(1.dp).background(if (on) c.onAccent.copy(alpha = 0.2f) else c.background))
                    }
                }
                repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
fun Footnote(text: String, modifier: Modifier = Modifier, color: Color? = null) {
    Text(text, style = CalarmType.boardDetail, color = color ?: LocalCalarm.current.textSecondary, modifier = modifier.padding(top = 10.dp))
}

/** A small filled tile for day headers: `[WED] [2] [DEC]`. */
@Composable
fun DateTile(text: String, lit: Boolean, style: TextStyle = CalarmType.flapTile, shape: Shape = RoundedCornerShape(4.dp)) {
    val c = LocalCalarm.current
    Box(
        Modifier.height(24.dp).clip(shape).background(if (lit) c.accent else c.surfaceOpaque).padding(horizontal = 6.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text, style = style, color = if (lit) c.onAccent else c.textPrimary, maxLines = 1) }
}

@Composable
fun WidthBox(width: Dp, content: @Composable () -> Unit) = Box(Modifier.width(width)) { content() }


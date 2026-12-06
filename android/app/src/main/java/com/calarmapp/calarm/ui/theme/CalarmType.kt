package com.calarmapp.calarm.ui.theme

import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import com.calarmapp.calarm.R

/** Geist Pixel for what ticks; Geist Mono stands in for SF Mono, which cannot ship on Android. */
val GeistPixel = FontFamily(Font(R.font.geist_pixel_square, FontWeight.Normal))
val GeistMono = FontFamily(
    Font(R.font.geist_mono_regular, FontWeight.Normal),
    Font(R.font.geist_mono_medium, FontWeight.Medium),
)

private val tight = PlatformTextStyle(includeFontPadding = false)
private val centred = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)

private fun pixel(size: Int, tracking: Float = 0f) = TextStyle(
    fontFamily = GeistPixel,
    fontSize = size.sp,
    letterSpacing = if (tracking == 0f) TextUnit.Unspecified else tracking.sp,
    fontFeatureSettings = "liga 0, dlig 0",
    platformStyle = tight,
    lineHeightStyle = centred,
)

private fun mono(size: Int, weight: FontWeight = FontWeight.Normal) =
    TextStyle(fontFamily = GeistMono, fontSize = size.sp, fontWeight = weight, platformStyle = tight, lineHeightStyle = centred)

/** The iOS `CalarmFont` scale, same names and sizes. */
object CalarmType {
    val headline = pixel(17, 1f)
    val boardLabel = pixel(11, 2f)
    val unitLabel = pixel(11, 1.5f)
    val countdown = pixel(40)
    val countdownSeparator = pixel(32)
    val flapTile = pixel(15)
    val time = pixel(15)
    val title = pixel(28)
    val title2 = pixel(22)
    val subheadline = pixel(15)
    val body = pixel(17)
    val caption = pixel(12)
    val sectionHeader = pixel(14, 1.1f)
    val boardTitleBar = pixel(13, 2.5f)
    val boardTitle = mono(15, FontWeight.Medium)
    val boardDetail = mono(12)
}

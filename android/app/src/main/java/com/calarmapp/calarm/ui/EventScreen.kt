package com.calarmapp.calarm.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.calarmapp.calarm.R
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.SmartArmingReport
import com.calarmapp.calarm.ui.components.FlapPicker
import com.calarmapp.calarm.ui.components.GlassIconButton
import com.calarmapp.calarm.ui.theme.CalarmType
import com.calarmapp.calarm.ui.theme.LocalCalarm
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Pushed event detail, after iOS `EventDetailView`. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EventScreen(event: ScheduleEvent, now: Instant, viewModel: ScheduleViewModel, onBack: () -> Unit) {
    val c = LocalCalarm.current
    var adding by remember { mutableStateOf(false) }
    val zone = ZoneId.systemDefault()
    val date = event.start.atZone(zone)
    val dateText = "${date.toLocalDate().format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))} at ${date.toLocalTime().format(shortTime)}"
    val available = AlarmOffset.schedulable - event.alarmOffsets.toSet()

    Column(Modifier.fillMaxSize().background(c.background).windowInsetsPadding(WindowInsets.statusBars)) {
        TopBar("Event", onBack)
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).windowInsetsPadding(WindowInsets.navigationBars),
            verticalArrangement = Arrangement.spacedBy(24.dp),
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(event.title, style = CalarmType.title2, color = c.textPrimary)
                IconLine(R.drawable.ic_calendar, dateText)
                event.location?.let { IconLine(R.drawable.ic_location, it) }
                if (event.calendarTitle.isNotEmpty()) {
                    Text(
                        event.calendarTitle,
                        style = CalarmType.caption,
                        color = c.accentMuted,
                        modifier = Modifier.clip(CircleShape).background(c.accent.copy(alpha = 0.15f)).padding(horizontal = 10.dp, vertical = 5.dp),
                    )
                }
                if (event.isDeclined) Text("You declined this meeting.", style = CalarmType.subheadline, color = c.textSecondary)
                event.smartReason?.let {
                    IconLine(R.drawable.ic_sparkles, SmartArmingReport.eventNote(it, event.smartDecidedAt))
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("ALARMS", style = CalarmType.sectionHeader, color = c.textSecondary)
                val offsets = event.alarmOffsets.sortedBy { it.fireTime(event.start) }
                if (offsets.isEmpty()) {
                    Text("No alarms for this event. Add one to get reminded before it starts.", style = CalarmType.subheadline, color = c.textSecondary)
                } else {
                    OptionCard {
                        offsets.forEachIndexed { index, offset ->
                            if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(c.surfaceStroke))
                            val fire = offset.fireTime(event.start)
                            Row(Modifier.fillMaxWidth().background(c.surface).padding(start = 16.dp, end = 4.dp, top = 14.dp, bottom = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(offset.title, style = CalarmType.body, color = c.textPrimary)
                                    if (fire.isAfter(now)) {
                                        Text("Rings at ${fire.shortTimeText()}", style = CalarmType.caption, color = c.textSecondary)
                                    } else {
                                        Text("Passed · was ${fire.shortTimeText()}", style = CalarmType.caption, color = c.destructive.copy(alpha = 0.75f))
                                    }
                                }
                                Box(
                                    Modifier.size(44.dp).clickable { viewModel.removeOffset(event, offset) }.semantics { contentDescription = "Remove ${offset.title}" },
                                    contentAlignment = Alignment.Center,
                                ) { Icon(painterResource(R.drawable.ic_remove_circle), null, Modifier.size(24.dp), tint = c.textSecondary) }
                            }
                        }
                    }
                }
                if (available.isNotEmpty()) {
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable { adding = true }.padding(top = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Icon(painterResource(R.drawable.ic_add_circle), null, Modifier.size(22.dp), tint = c.accent)
                        Text("Add alarm", style = CalarmType.subheadline, color = c.accent)
                    }
                }
            }
            if (event.seriesId != null) RepeatsSection(event, viewModel)
        }
    }

    if (adding) {
        val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ModalBottomSheet(onDismissRequest = { adding = false }, sheetState = sheet, containerColor = c.background, dragHandle = { DragHandle() }) {
            Box(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp)) {
                Text("Add alarm", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = c.textPrimary, textAlign = TextAlign.Center, modifier = Modifier.align(Alignment.Center))
                Text("Cancel", style = CalarmType.body, color = c.accent, modifier = Modifier.align(Alignment.CenterEnd).clickable { adding = false })
            }
            Column(Modifier.padding(20.dp).windowInsetsPadding(WindowInsets.navigationBars)) {
                OptionCard {
                    available.forEachIndexed { index, offset ->
                        if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(c.surfaceStroke))
                        Box(
                            Modifier.fillMaxWidth().heightIn(min = 48.dp).background(c.surface).clickable {
                                viewModel.addOffset(event, offset)
                                adding = false
                            }.padding(horizontal = 16.dp),
                            contentAlignment = Alignment.CenterStart,
                        ) { Text(offset.title, style = CalarmType.body, color = c.textPrimary) }
                    }
                }
            }
        }
    }
}

/** iOS `repeatsSection`: "Every occurrence" arms the series with this event's alarms; "Only this one" disarms it. */
@Composable
private fun RepeatsSection(event: ScheduleEvent, viewModel: ScheduleViewModel) {
    val c = LocalCalarm.current
    val skipped = !event.alarmEnabled && event.skippedInSeries
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("REPEATS", style = CalarmType.sectionHeader, color = c.textSecondary)
        FlapPicker(listOf("ONLY THIS", "EVERY ONE"), if (event.seriesArmed) 1 else 0, { viewModel.setEveryOccurrence(event, it == 1) })
        val detail = when {
            !event.seriesArmed -> "Alarms here apply to this occurrence only. Every occurrence arms the whole series with them."
            skipped -> "Skipped. The rest of the series still rings."
            event.isDeclined && !event.alarmEnabled -> "You declined this one, so it stays silent. Add an alarm to ring anyway."
            else -> "Every occurrence rings. Turn this one off to skip it alone."
        }
        Text(detail, style = CalarmType.subheadline, color = c.textSecondary)
        if (skipped) {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable { viewModel.toggleArmed(event) },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Icon(painterResource(R.drawable.ic_add_circle), null, Modifier.size(22.dp), tint = c.accent)
                Text("Ring for this one again", style = CalarmType.subheadline, color = c.accent)
            }
        }
    }
}

@Composable
fun TopBar(title: String, onBack: () -> Unit) {
    val c = LocalCalarm.current
    Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
        GlassIconButton(R.drawable.ic_back, "Back", onBack, tint = c.textPrimary, modifier = Modifier.align(Alignment.CenterStart))
        Text(title, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = c.textPrimary, modifier = Modifier.align(Alignment.Center))
    }
}

@Composable
fun DragHandle() {
    val c = LocalCalarm.current
    Box(Modifier.padding(top = 8.dp, bottom = 4.dp).size(width = 36.dp, height = 5.dp).clip(RoundedCornerShape(2.5.dp)).background(c.textSecondary.copy(alpha = 0.4f)))
}

@Composable
private fun IconLine(icon: Int, text: String) {
    val c = LocalCalarm.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Icon(painterResource(icon), null, Modifier.size(18.dp), tint = c.textSecondary)
        Text(text, style = CalarmType.subheadline, color = c.textSecondary)
    }
}

@Composable
fun OptionCard(content: @Composable () -> Unit) {
    val c = LocalCalarm.current
    val shape = RoundedCornerShape(16.dp)
    Column(Modifier.fillMaxWidth().clip(shape).border(1.dp, c.surfaceStroke, shape)) { content() }
}

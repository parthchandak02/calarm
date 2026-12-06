package com.calarmapp.calarm.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.DepartureBoard
import com.calarmapp.calarm.core.ScheduleEvent
import kotlinx.coroutines.delay
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ScheduleScreen(
    state: ScheduleUiState,
    setup: List<SetupStep>,
    viewModel: ScheduleViewModel,
    onOpenSettings: () -> Unit,
    onFix: (SetupStep) -> Unit,
) {
    var now by remember { mutableStateOf(Instant.now()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(1_000)
            now = Instant.now()
        }
    }
    var selected by remember { mutableStateOf<String?>(null) }
    val zone = ZoneId.systemDefault()

    Scaffold(containerColor = MaterialTheme.colorScheme.background) { padding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(padding),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 20.dp, vertical = 12.dp),
        ) {
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("CALarm", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Black)
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = onOpenSettings) { Text("Settings") }
                }
            }
            items(setup) { step -> SetupCard(step) { onFix(step) } }
            item { NextAlarmBoard(state.events, now) }
            if (state.loaded && state.events.isEmpty() && SetupStep.CALENDAR !in setup) {
                item {
                    Text(
                        "No timed events in the next ${AlarmOffset.recommendedFetchDays} days.",
                        color = CalarmColors.muted,
                        modifier = Modifier.padding(vertical = 24.dp),
                    )
                }
            }
            val byDay = state.events.groupBy { it.start.atZone(zone).toLocalDate() }
            byDay.forEach { (_, dayEvents) ->
                item { DayHeader(dayEvents.first().start, now, zone) }
                items(dayEvents, key = { it.id }) { event ->
                    EventRow(
                        event = event,
                        now = now,
                        tooSoon = event.id in state.tooSoon,
                        onToggle = { viewModel.toggleArmed(event) },
                        onOpen = { selected = event.id },
                    )
                }
            }
        }
    }

    val event = state.events.firstOrNull { it.id == selected }
    if (event != null) {
        ModalBottomSheet(onDismissRequest = { selected = null }) {
            EventSheet(event) { viewModel.toggleOffset(event, it) }
        }
    }
}

@Composable
private fun SetupCard(step: SetupStep, onClick: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .padding(vertical = 6.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(CalarmColors.tile)
            .clickable(onClick = onClick)
            .padding(16.dp),
    ) {
        Text(step.title, color = CalarmColors.amber, fontWeight = FontWeight.Bold)
        Text(step.detail, color = CalarmColors.muted, style = MaterialTheme.typography.bodySmall)
    }
}

@Composable
fun NextAlarmBoard(events: List<ScheduleEvent>, now: Instant) {
    val rings = events.flatMap { e -> e.scheduledAlarms(now).map { DepartureBoard.Ring(e.id, e.title, it.fireTime) } }
    val next = DepartureBoard.nextRing(rings, now)
    Column(Modifier.fillMaxWidth().padding(vertical = 16.dp)) {
        Text("NEXT ALARM", color = CalarmColors.muted, letterSpacing = 1.5.sp, style = MaterialTheme.typography.labelMedium)
        Spacer(Modifier.height(8.dp))
        if (next == null) {
            Text("Nothing armed", style = MaterialTheme.typography.titleLarge, color = CalarmColors.muted)
            return@Column
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DepartureBoard.countdownGroups(next.fireTime, now).zip(DepartureBoard.countdownUnits).forEach { (value, unit) ->
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    FlapTile(value, large = true)
                    Text(unit, color = CalarmColors.muted, fontSize = 10.sp, letterSpacing = 1.sp)
                }
            }
        }
    }
}

@Composable
fun FlapTile(text: String, large: Boolean = false) {
    Box(
        Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(CalarmColors.tile)
            .padding(horizontal = if (large) 10.dp else 6.dp, vertical = if (large) 6.dp else 3.dp),
    ) {
        Text(
            text,
            fontFamily = FontFamily.Monospace,
            fontWeight = FontWeight.Bold,
            fontSize = if (large) 32.sp else 13.sp,
            color = CalarmColors.amber,
        )
    }
}

@Composable
private fun DayHeader(date: Instant, now: Instant, zone: ZoneId) {
    val parts = DepartureBoard.dayParts(date, now, zone)
    Row(
        Modifier.fillMaxWidth().padding(top = 20.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        parts.relative?.let { Text(it, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, modifier = Modifier.padding(end = 4.dp)) }
        parts.tiles.forEach { FlapTile(it) }
    }
}

private val timeFormat = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)

@Composable
private fun EventRow(event: ScheduleEvent, now: Instant, tooSoon: Boolean, onToggle: () -> Unit, onOpen: () -> Unit) {
    val armed = event.alarmEnabled
    val past = !event.isUpcoming(now)
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onOpen)
            .padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            event.start.atZone(ZoneId.systemDefault()).toLocalTime().format(timeFormat),
            fontFamily = FontFamily.Monospace,
            color = if (past) CalarmColors.muted else Color.White,
            modifier = Modifier.width(78.dp),
        )
        Box(
            Modifier
                .size(8.dp)
                .clip(CircleShape)
                .background(event.calendarColor?.let { Color(it) } ?: CalarmColors.muted),
        )
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text(
                event.title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = if (past || event.isDeclined) CalarmColors.muted else Color.White,
            )
            Text(
                DepartureBoard.rowLabel(event, now, tooSoon),
                color = if (armed && !past) CalarmColors.amber else CalarmColors.muted,
                style = MaterialTheme.typography.bodySmall,
                fontFamily = FontFamily.Monospace,
            )
        }
        ArmSquare(armed = armed, onClick = onToggle)
    }
}

@Composable
private fun ArmSquare(armed: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .size(44.dp)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .size(22.dp)
                .clip(RoundedCornerShape(5.dp))
                .then(
                    if (armed) Modifier.background(CalarmColors.amber)
                    else Modifier.border(2.dp, CalarmColors.muted, RoundedCornerShape(5.dp)),
                ),
        )
    }
}

@Composable
private fun EventSheet(event: ScheduleEvent, onToggle: (AlarmOffset) -> Unit) {
    val zone = ZoneId.systemDefault()
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 32.dp)) {
        Text(event.title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
        Text(
            "${event.start.atZone(zone).toLocalTime().format(timeFormat)} – ${event.end.atZone(zone).toLocalTime().format(timeFormat)} · ${event.calendarTitle}",
            color = CalarmColors.muted,
        )
        event.location?.let { Text(it, color = CalarmColors.muted) }
        if (event.isDeclined) Text("You declined this meeting.", color = CalarmColors.muted)
        Spacer(Modifier.height(16.dp))
        Text("ALARMS", color = CalarmColors.muted, letterSpacing = 1.5.sp, style = MaterialTheme.typography.labelMedium)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AlarmOffset.schedulable.forEach { offset ->
                FilterChip(
                    selected = offset in event.alarmOffsets,
                    onClick = { onToggle(offset) },
                    label = { Text(offset.title) },
                )
            }
        }
    }
}

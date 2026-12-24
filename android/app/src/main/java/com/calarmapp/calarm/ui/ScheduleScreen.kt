package com.calarmapp.calarm.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsBottomHeight
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.calarmapp.calarm.R
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.AppUpdateState
import com.calarmapp.calarm.core.DepartureBoard
import com.calarmapp.calarm.core.RingHealth
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.Tip
import com.calarmapp.calarm.core.WhatsNew
import com.calarmapp.calarm.core.WhatsNewRelease
import com.calarmapp.calarm.BuildConfig
import com.calarmapp.calarm.ui.components.ArmSquareToggle
import com.calarmapp.calarm.ui.components.BoardButton
import com.calarmapp.calarm.ui.components.DateTile
import com.calarmapp.calarm.ui.components.FlapCountdown
import com.calarmapp.calarm.ui.components.GlassIconButton
import com.calarmapp.calarm.ui.theme.CalarmType
import com.calarmapp.calarm.ui.theme.LocalCalarm
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

val shortTime: DateTimeFormatter = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)

fun Instant.shortTimeText(): String = atZone(ZoneId.systemDefault()).toLocalTime().format(shortTime)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ScheduleScreen(
    state: ScheduleUiState,
    setup: List<SetupStep>,
    now: Instant,
    viewModel: ScheduleViewModel,
    onOpenEvent: (String) -> Unit,
    onOpenSettings: () -> Unit,
    onFix: (SetupStep) -> Unit,
    health: List<RingHealth.Warning> = emptyList(),
    onFixHealth: (RingHealth.Fix) -> Unit = {},
    whatsNew: List<WhatsNewRelease> = emptyList(),
    onOpenWhatsNew: () -> Unit = {},
    update: AppUpdateState = AppUpdateState.None,
    onUpdate: () -> Unit = {},
) {
    val c = LocalCalarm.current
    val zone = ZoneId.systemDefault()
    val nextRingEventId = remember(state.events, state.pausedUntil, now.epochSecond) {
        DepartureBoard.nextRing(state.upcomingRings(now), now)
    }
    val board = remember(state.events, state.pausedUntil, now.epochSecond) {
        DepartureBoard.board(state.upcomingRings(now), state.pausedUntil, now)
    }

    Column(Modifier.fillMaxSize().background(c.background).windowInsetsPadding(WindowInsets.statusBars)) {
        HeaderBar(state, viewModel, onOpenSettings)
        setup.forEach { Banner(it.title, it.detail, it.action) { onFix(it) } }
        health.filter { it.severity == RingHealth.Severity.CRITICAL }.forEach { warning ->
            val fix = warning.fix
            Banner(warning.title, warning.detail, fix?.action ?: "") { fix?.let(onFixHealth) }
        }
        state.failures.firstOrNull()?.let { first ->
            Banner(
                if (state.failures.size > 1) "Couldn’t schedule ${state.failures.size} alarms" else "Couldn’t schedule an alarm",
                first,
                "Dismiss",
                viewModel::dismissFailures,
            )
        }
        if (update != AppUpdateState.None) {
            UpdateBanner(update, onUpdate, onDismiss = viewModel::hideUpdate)
        } else if (whatsNew.isNotEmpty()) {
            WhatsNewBanner(whatsNew, onOpen = onOpenWhatsNew, onDismiss = viewModel::markWhatsNewSeen)
        }
        Tip.current(state.tipsDone, SetupStep.CALENDAR !in setup, state.events.any { it.isUpcoming(now) })?.let { tip ->
            TipCard(tip) { viewModel.markTipDone(tip) }
        }
        if (SetupStep.CALENDAR !in setup) {
            NextAlarmBoard(board, now, zone) { (board as? DepartureBoard.Board.Next)?.let { onOpenEvent(it.ring.eventId) } }
        }
        PullToRefreshBox(isRefreshing = state.loading && state.loaded, onRefresh = viewModel::refresh, modifier = Modifier.weight(1f)) {
            when {
                SetupStep.CALENDAR in setup -> EmptyState(
                    title = "See your week at a glance",
                    message = "CALarm reads your calendars to ring before each meeting.",
                    action = "Allow calendar access",
                    onAction = { onFix(SetupStep.CALENDAR) },
                )
                !state.loaded -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = c.accent) }
                state.events.isEmpty() -> EmptyState(
                    title = "No upcoming events",
                    message = "Nothing scheduled in the next ${AlarmOffset.recommendedFetchDays} days.",
                    action = "Refresh",
                    onAction = viewModel::refresh,
                    secondary = "Choose calendars in Settings",
                    onSecondary = onOpenSettings,
                )
                else -> LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 24.dp)) {
                    state.events.groupBy { it.start.atZone(zone).toLocalDate() }.forEach { (day, dayEvents) ->
                        stickyHeader(key = "day-$day") { DayHeader(dayEvents.first().start, now, zone) }
                        items(dayEvents, key = { it.id }) { event ->
                            EventRow(
                                event = event,
                                now = now,
                                isNext = nextRingEventId?.eventId == event.id,
                                tooSoon = event.id in state.tooSoon,
                                missed = event.id in state.missedIds,
                                onToggle = { viewModel.toggleArmed(event) },
                                onOpen = { onOpenEvent(event.id) },
                            )
                        }
                    }
                    item { Spacer(Modifier.windowInsetsBottomHeight(WindowInsets.navigationBars)) }
                }
            }
        }
    }
}

@Composable
private fun HeaderBar(state: ScheduleUiState, viewModel: ScheduleViewModel, onOpenSettings: () -> Unit) {
    val c = LocalCalarm.current
    var menu by remember { mutableStateOf(false) }
    var confirmAllOn by remember { mutableStateOf(false) }
    val upcoming = state.events.filter { it.start.isAfter(Instant.now()) }
    Row(
        Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text("CALarm", style = CalarmType.headline, color = c.textSecondary, modifier = Modifier.weight(1f).semantics { heading() })
        Box {
            GlassIconButton(R.drawable.ic_bell, "Turn alarms on or off", {
                menu = true
                viewModel.markTipDone(Tip.BULK_ALARMS)
            }, enabled = upcoming.isNotEmpty())
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }, containerColor = c.surfaceOpaque) {
                DropdownMenuItem(
                    text = { Text("Turn all alarms on", style = CalarmType.boardTitle, color = c.textPrimary) },
                    enabled = upcoming.any { !it.alarmEnabled },
                    onClick = {
                        menu = false
                        if (state.defaultOffset == AlarmOffset.NO_ALARM) confirmAllOn = true else viewModel.setAllArmed(true)
                    },
                )
                DropdownMenuItem(
                    text = { Text("Turn all alarms off", style = CalarmType.boardTitle, color = c.textPrimary) },
                    enabled = upcoming.any { it.alarmEnabled },
                    onClick = { menu = false; viewModel.setAllArmed(false) },
                )
            }
        }
        if (state.loading) {
            Box(Modifier.size(44.dp).clip(RoundedCornerShape(22.dp)).background(c.toolbarIconBackground), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(Modifier.size(18.dp), color = c.accent, strokeWidth = 2.dp)
            }
        } else {
            GlassIconButton(R.drawable.ic_refresh, "Refresh", viewModel::refresh)
        }
        GlassIconButton(R.drawable.ic_settings, "Settings", onOpenSettings)
    }
    if (confirmAllOn) {
        AlertDialog(
            onDismissRequest = { confirmAllOn = false },
            containerColor = c.surfaceOpaque,
            title = { Text("Turn on all alarms?", style = CalarmType.boardTitle, color = c.textPrimary) },
            text = { Text("Your default is “No alarm.” Turn on all upcoming events with a 10-minute reminder?", style = CalarmType.boardDetail, color = c.textSecondary) },
            confirmButton = { TextButton(onClick = { confirmAllOn = false; viewModel.setAllArmed(true) }) { Text("Use 10 minutes before", color = c.accent) } },
            dismissButton = { TextButton(onClick = { confirmAllOn = false }) { Text("Cancel", color = c.textSecondary) } },
        )
    }
}

@Composable
private fun Banner(title: String, detail: String, action: String, onClick: () -> Unit) {
    val c = LocalCalarm.current
    Column(
        Modifier.fillMaxWidth().background(c.surfaceStroke.copy(alpha = c.surfaceStroke.alpha * 0.35f)).clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(title, style = CalarmType.caption, color = c.textPrimary)
        Text(detail, style = CalarmType.caption, color = c.textSecondary)
        Text(action, style = CalarmType.caption, color = c.accent)
    }
}

/** iOS `WhatsNewBanner`: thanks, the first headlines, and a link to the rest. Closing or opening it marks the version seen. */
@Composable
private fun WhatsNewBanner(releases: List<WhatsNewRelease>, onOpen: () -> Unit, onDismiss: () -> Unit) = NoticeBanner(
    icon = R.drawable.ic_sparkles,
    title = "Thanks for updating to ${BuildConfig.VERSION_NAME.substringBefore('-')}",
    detail = WhatsNew.headlines(releases),
    action = "See what’s new",
    onAction = onOpen,
    onDismiss = onDismiss,
)

/** Google Play gives apps the new version's code but not its name, so unlike iOS this cannot say which version is out. */
@Composable
private fun UpdateBanner(update: AppUpdateState, onUpdate: () -> Unit, onDismiss: () -> Unit) {
    val current = BuildConfig.VERSION_NAME.substringBefore('-')
    when (update) {
        AppUpdateState.None -> Unit
        AppUpdateState.Available -> NoticeBanner(R.drawable.ic_download, "A new CALarm is out", "You have $current. Please update for the latest fixes.", "Update", onUpdate, onDismiss)
        is AppUpdateState.Downloading -> NoticeBanner(R.drawable.ic_download, "Downloading the update", update.percent?.let { "$it% done. You can keep using CALarm." } ?: "You can keep using CALarm.", null, {}, onDismiss)
        AppUpdateState.Ready -> NoticeBanner(R.drawable.ic_download, "The update is ready", "CALarm closes for a moment to install it. Your alarms stay set.", "Restart CALarm", onUpdate, onDismiss)
    }
}

/** iOS `NoticeBanner`: an icon, two lines, one link and a close button. */
@Composable
private fun NoticeBanner(@DrawableRes icon: Int, title: String, detail: String, action: String?, onAction: () -> Unit, onDismiss: () -> Unit) {
    val c = LocalCalarm.current
    Row(
        Modifier.fillMaxWidth().background(c.surfaceStroke.copy(alpha = c.surfaceStroke.alpha * 0.35f))
            .padding(start = 16.dp, top = 10.dp, bottom = 10.dp, end = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        androidx.compose.material3.Icon(androidx.compose.ui.res.painterResource(icon), null, Modifier.padding(top = 1.dp).size(16.dp), tint = c.accent)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = CalarmType.caption, color = c.textPrimary)
            Text(detail, style = CalarmType.caption, color = c.textSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (action != null) {
                Text(action, style = CalarmType.caption, color = c.accent, modifier = Modifier.clickable(onClick = onAction).padding(vertical = 2.dp))
            }
        }
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(18.dp)).clickable(onClick = onDismiss).semantics { contentDescription = "Dismiss" },
            contentAlignment = Alignment.Center,
        ) { androidx.compose.material3.Icon(androidx.compose.ui.res.painterResource(R.drawable.ic_close), null, Modifier.size(14.dp), tint = c.textSecondary) }
    }
}

/** One first-run tip at a time (iOS TipKit's tips), closed with its X or by doing what it says. */
@Composable
fun TipCard(tip: Tip, onClose: () -> Unit) {
    val c = LocalCalarm.current
    val shape = RoundedCornerShape(14.dp)
    Row(
        Modifier.padding(horizontal = 16.dp, vertical = 6.dp).fillMaxWidth().clip(shape)
            .background(c.surfaceStroke.copy(alpha = c.surfaceStroke.alpha * 0.35f))
            .padding(start = 14.dp, top = 12.dp, bottom = 12.dp, end = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        androidx.compose.material3.Icon(androidx.compose.ui.res.painterResource(R.drawable.ic_lightbulb), null, Modifier.padding(top = 2.dp).size(18.dp), tint = c.accent)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(tip.title, style = CalarmType.boardTitle, color = c.textPrimary)
            Text(tip.message, style = CalarmType.boardDetail, color = c.textSecondary)
        }
        Box(
            Modifier.size(36.dp).clip(RoundedCornerShape(18.dp)).clickable(onClick = onClose).semantics { contentDescription = "Close tip" },
            contentAlignment = Alignment.Center,
        ) { androidx.compose.material3.Icon(androidx.compose.ui.res.painterResource(R.drawable.ic_close), null, Modifier.size(14.dp), tint = c.textSecondary) }
    }
}

@Composable
fun EventUnavailableDialog(onDismiss: () -> Unit) {
    val c = LocalCalarm.current
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.surfaceOpaque,
        title = { Text("Event unavailable", style = CalarmType.boardTitle, color = c.textPrimary) },
        text = { Text("That event is no longer on your calendar, or its calendar is turned off.", style = CalarmType.boardDetail, color = c.textSecondary) },
        confirmButton = { TextButton(onClick = onDismiss) { Text("OK", color = c.accent) } },
    )
}

@Composable
private fun NextAlarmBoard(board: DepartureBoard.Board, now: Instant, zone: ZoneId, onOpen: () -> Unit) {
    val c = LocalCalarm.current
    val next = (board as? DepartureBoard.Board.Next)?.ring
    val groups = next?.let { DepartureBoard.countdownGroups(it.fireTime, now) } ?: List(4) { "--" }
    Column(
        Modifier
            .fillMaxWidth()
            .clickable(enabled = next != null, interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onOpen)
            .padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 12.dp)
            .semantics(mergeDescendants = true) {
                contentDescription = when (board) {
                    is DepartureBoard.Board.Next -> "Next alarm: ${board.ring.title}, rings at ${board.ring.fireTime.shortTimeText()}"
                    is DepartureBoard.Board.Paused -> "Alarms paused. ${DepartureBoard.pausedDetail(board.until, zone)}"
                    DepartureBoard.Board.Idle -> "No alarm set"
                }
            },
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        val title = when (board) {
            is DepartureBoard.Board.Next -> "NEXT ALARM"
            is DepartureBoard.Board.Paused -> DepartureBoard.PAUSED_TITLE
            DepartureBoard.Board.Idle -> "NO ALARM SET"
        }
        Text(title, style = CalarmType.boardLabel, color = if (next != null) c.accent else c.textSecondary)
        FlapCountdown(groups, DepartureBoard.countdownUnits, lit = next != null)
        when (board) {
            is DepartureBoard.Board.Paused -> Text(DepartureBoard.pausedDetail(board.until, zone), style = CalarmType.boardDetail, color = c.textSecondary)
            DepartureBoard.Board.Idle -> Text("Tap a square to arm an event.", style = CalarmType.boardDetail, color = c.textSecondary)
            is DepartureBoard.Board.Next -> Unit
        }
    }
}

@Composable
private fun DayHeader(date: Instant, now: Instant, zone: ZoneId) {
    val c = LocalCalarm.current
    val parts = DepartureBoard.dayParts(date, now, zone)
    val today = parts.relative == "TODAY"
    Row(
        Modifier.fillMaxWidth().background(c.background).padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp).semantics(mergeDescendants = true) { heading() },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        parts.relative?.let { Text(it, style = CalarmType.boardLabel, color = if (today) c.accent else c.textSecondary) }
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) { parts.tiles.forEach { DateTile(it, lit = today) } }
        Box(Modifier.weight(1f).height(1.dp).background(c.surfaceStroke))
    }
}

@Composable
private fun EventRow(event: ScheduleEvent, now: Instant, isNext: Boolean, tooSoon: Boolean, missed: Boolean, onToggle: () -> Unit, onOpen: () -> Unit) {
    val c = LocalCalarm.current
    val started = !event.isUpcoming(now)
    val label = DepartureBoard.rowLabel(event, now, tooSoon, missed)
    val labelColor = when {
        missed -> c.destructive
        tooSoon || event.isReminderPassed(now) -> c.warning
        event.alarmEnabled && event.nextAlarm(now) != null -> c.accent
        else -> c.textSecondary
    }
    val ink = if (isNext) c.accent else c.textPrimary
    Column(Modifier.alpha(if (started) 0.4f else 1f)) {
        Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(
                Modifier
                    .weight(1f)
                    .heightIn(min = 44.dp)
                    .clickable(onClick = onOpen)
                    .padding(vertical = 12.dp)
                    .semantics(mergeDescendants = true) { contentDescription = "${event.title}, ${event.start.shortTimeText()}, ${if (missed) "alarm missed" else label}${event.smartMark?.let { ", ${it.spoken}" }.orEmpty()}" },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(event.start.shortTimeText(), style = CalarmType.time, color = ink, maxLines = 1, modifier = Modifier.width(78.dp))
                Column(Modifier.weight(1f)) {
                    Text(event.title, style = CalarmType.boardTitle, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    event.smartMark?.let {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            Icon(painterResource(R.drawable.ic_sparkles), null, Modifier.size(12.dp), tint = if (it.armed) c.accent else c.textSecondary)
                            Text(it.rowText, style = CalarmType.boardDetail, color = c.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
                Text(label, style = CalarmType.boardDetail, color = labelColor, maxLines = 1)
            }
            ArmSquareToggle(on = event.alarmEnabled, label = "Alarm for ${event.title}", onToggle = onToggle)
        }
        Box(Modifier.padding(start = 16.dp, end = 20.dp).fillMaxWidth().height(1.dp).background(c.separator))
    }
}

@Composable
private fun EmptyState(title: String, message: String, action: String, onAction: () -> Unit, secondary: String? = null, onSecondary: () -> Unit = {}) {
    val c = LocalCalarm.current
    Column(
        Modifier.fillMaxSize().padding(32.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(title, style = CalarmType.title2, color = c.textPrimary)
        Text(message, style = CalarmType.subheadline, color = c.textSecondary)
        Spacer(Modifier.height(8.dp))
        BoardButton(action, onAction, prominent = true)
        if (secondary != null) {
            Text(secondary, style = CalarmType.subheadline, color = c.accent, modifier = Modifier.clickable(onClick = onSecondary).padding(vertical = 10.dp))
        }
    }
}


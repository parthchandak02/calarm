package com.calarmapp.calarm.ui

import android.app.Activity
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsBottomHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.TextButton
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import com.calarmapp.calarm.core.SmartArming
import com.calarmapp.calarm.BuildConfig
import com.calarmapp.calarm.R
import com.calarmapp.calarm.alarm.AlarmScheduler
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.AppUpdateState
import com.calarmapp.calarm.core.AlarmSound
import com.calarmapp.calarm.core.CalendarSelectionPolicy
import com.calarmapp.calarm.core.CountdownLead
import com.calarmapp.calarm.core.DepartureBoard
import com.calarmapp.calarm.core.ModelDownload
import com.calarmapp.calarm.core.SmartArmingModelSource
import com.calarmapp.calarm.core.SmartArmingModelState
import com.calarmapp.calarm.core.SmartArmingReport
import com.calarmapp.calarm.core.RingHealth
import com.calarmapp.calarm.core.ReRing
import com.calarmapp.calarm.core.SnoozeDuration
import com.calarmapp.calarm.core.SoundPolicy
import com.calarmapp.calarm.alarm.AlarmRingService
import com.calarmapp.calarm.alarm.AlarmSoundPreview
import androidx.core.content.IntentCompat
import com.calarmapp.calarm.ui.components.ArmSquare
import com.calarmapp.calarm.ui.components.ArmSquareToggle
import com.calarmapp.calarm.ui.components.BoardButton
import com.calarmapp.calarm.ui.components.BoardLine
import com.calarmapp.calarm.core.WhatsNew
import com.calarmapp.calarm.core.WhatsNewRelease
import com.calarmapp.calarm.ui.components.BoardSectionLabel
import com.calarmapp.calarm.ui.components.BoardValue
import com.calarmapp.calarm.ui.components.Chevron
import com.calarmapp.calarm.ui.components.FlapPicker
import com.calarmapp.calarm.ui.components.Footnote
import com.calarmapp.calarm.ui.components.GlassIconButton
import com.calarmapp.calarm.ui.components.StatusLight
import com.calarmapp.calarm.ui.components.glow
import com.calarmapp.calarm.ui.theme.CalarmAccent
import com.calarmapp.calarm.ui.theme.CalarmAppearance
import com.calarmapp.calarm.ui.theme.CalarmType
import com.calarmapp.calarm.ui.theme.LocalCalarm
import java.time.Instant

private enum class Page(val title: String) { ROOT("Settings"), ALARMS("Alarms"), CALENDARS("Calendars"), LOOK("Look"), STATUS("Status"), WHATS_NEW("What’s new") }

/** iOS `SettingsSheet`: an accent-washed board with pushed pages, all inside one sheet. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsSheet(
    state: ScheduleUiState,
    setup: List<SetupStep>,
    now: Instant,
    viewModel: ScheduleViewModel,
    onFix: (SetupStep) -> Unit,
    onClose: () -> Unit,
    health: List<RingHealth.Warning> = emptyList(),
    onFixHealth: (RingHealth.Fix) -> Unit = {},
    startOnWhatsNew: Boolean = false,
    update: AppUpdateState = AppUpdateState.None,
    onUpdate: () -> Unit = {},
) {
    val c = LocalCalarm.current
    var page by remember { mutableStateOf(if (startOnWhatsNew) Page.WHATS_NEW else Page.ROOT) }
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = onClose,
        sheetState = sheet,
        containerColor = c.background,
        dragHandle = null,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        contentWindowInsets = { WindowInsets(0) },
    ) {
        BackHandler(enabled = page != Page.ROOT) { page = Page.ROOT }
        state.testAlarmMessage?.let { message ->
            AlertDialog(
                onDismissRequest = viewModel::dismissTestAlarmMessage,
                containerColor = c.surfaceOpaque,
                title = { Text("Test alarm", style = CalarmType.boardTitle, color = c.textPrimary) },
                text = { Text(message, style = CalarmType.boardDetail, color = c.textSecondary) },
                confirmButton = { TextButton(onClick = viewModel::dismissTestAlarmMessage) { Text("OK", color = c.accent) } },
            )
        }
        state.pendingAlignment?.let { offer ->
            val n = offer.eventCount
            AlertDialog(
                onDismissRequest = viewModel::dismissDefaultAlignment,
                containerColor = c.surfaceOpaque,
                title = { Text("Use ${offer.offset.title} everywhere?", style = CalarmType.boardTitle, color = c.textPrimary) },
                text = {
                    Text(
                        "$n armed event${if (n == 1) " has" else "s have"} a different alarm. Set ${if (n == 1) "it" else "all"} to ${offer.offset.title}?",
                        style = CalarmType.boardDetail,
                        color = c.textSecondary,
                    )
                },
                confirmButton = { TextButton(onClick = viewModel::applyDefaultToArmedEvents) { Text("Change $n event${if (n == 1) "" else "s"}", color = c.accent) } },
                dismissButton = { TextButton(onClick = viewModel::dismissDefaultAlignment) { Text("Only new events", color = c.textSecondary) } },
            )
        }
        Column(
            Modifier
                .fillMaxWidth()
                .background(Brush.verticalGradient(listOf(c.accent.copy(alpha = if (c.isDark) 0.22f else 0.16f), c.accent.copy(alpha = 0.04f)))),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            DragHandle()
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)) {
                if (page != Page.ROOT) {
                    GlassIconButton(R.drawable.ic_back, "Back", { page = Page.ROOT }, tint = c.accent, fill = c.sheetButtonFill, modifier = Modifier.align(Alignment.CenterStart))
                }
                Text(page.title.uppercase(), style = CalarmType.boardTitleBar, color = c.textPrimary, modifier = Modifier.align(Alignment.Center))
                if (page == Page.ROOT) {
                    GlassIconButton(R.drawable.ic_close, "Close", onClose, tint = c.accent, fill = c.sheetButtonFill, modifier = Modifier.align(Alignment.CenterEnd))
                }
            }
            AnimatedContent(
                targetState = page,
                transitionSpec = {
                    val forward = targetState != Page.ROOT
                    slideInHorizontally { if (forward) it else -it } togetherWith slideOutHorizontally { if (forward) -it / 3 else it }
                },
                label = "settingsPage",
            ) { target ->
                Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
                    when (target) {
                        Page.ROOT -> RootPage(state, setup, health, now, viewModel, update, onUpdate, onClose) { page = it }
                        Page.ALARMS -> AlarmsPage(state, viewModel)
                        Page.CALENDARS -> CalendarsPage(state, viewModel)
                        Page.LOOK -> LookPage(state, viewModel)
                        Page.STATUS -> StatusPage(state, setup, health, viewModel, onFix, onFixHealth)
                        Page.WHATS_NEW -> WhatsNewPage(viewModel.whatsNewReleases)
                    }
                    Spacer(Modifier.windowInsetsBottomHeight(WindowInsets.navigationBars))
                }
            }
        }
    }
}

private fun alarmsSummary(s: ScheduleUiState) =
    "${if (s.defaultOffset == AlarmOffset.NO_ALARM) "off" else s.defaultOffset.shortLabel} · ${s.snooze.minutes}m · ${if (s.vibrate) "vibrate" else "ring"}"

@Composable
private fun RootPage(state: ScheduleUiState, setup: List<SetupStep>, health: List<RingHealth.Warning>, now: Instant, viewModel: ScheduleViewModel, update: AppUpdateState, onUpdate: () -> Unit, onClose: () -> Unit, open: (Page) -> Unit) {
    val c = LocalCalarm.current
    BoardSectionLabel("System")
    BoardLine("Alarms", onClick = { open(Page.ALARMS) }) { BoardValue(alarmsSummary(state), c.accent, chevron = true) }
    val total = state.calendars.size
    val enabled = state.calendars.count(state::isOn)
    BoardLine("Calendars", onClick = { open(Page.CALENDARS) }) { BoardValue(if (total == 0) "none" else "$enabled of $total", chevron = true) }
    BoardLine("Look", onClick = { open(Page.LOOK) }) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.semantics(mergeDescendants = true) {
            contentDescription = "${state.accent.title}, ${state.appearance.title}"
        }) {
            Box(Modifier.size(18.dp).clip(RoundedCornerShape(4.dp)).background(c.accent))
            AppearanceGlyph(state.appearance, c.textSecondary)
            Chevron()
        }
    }
    BoardLine("Status", onClick = { open(Page.STATUS) }) {
        val issues = setup.size + state.failures.size + health.size
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            StatusLight(issues == 0)
            BoardValue(
                when (issues) { 0 -> "all good"; 1 -> "1 issue"; else -> "$issues issues" },
                if (issues == 0) null else c.destructive,
                chevron = true,
            )
        }
    }
    when (update) {
        AppUpdateState.None -> Unit
        AppUpdateState.Available -> BoardLine("Update available", onClick = onUpdate) { BoardValue("install", c.accent, chevron = true) }
        is AppUpdateState.Downloading -> BoardLine("Downloading update") { BoardValue(update.percent?.let { "$it%" }.orEmpty()) }
        AppUpdateState.Ready -> BoardLine("Update ready", onClick = onUpdate) { BoardValue("restart", c.accent, chevron = true) }
    }
    BoardLine("What’s new", onClick = { open(Page.WHATS_NEW) }) { BoardValue(BuildConfig.VERSION_NAME.substringBefore('-'), chevron = true) }
    val next = DepartureBoard.nextRing(state.upcomingRings(now), now)
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        BoardSectionLabel("Next ring")
        if (next == null) {
            Text("Nothing is set to ring.", style = CalarmType.boardDetail, color = c.textSecondary)
        } else {
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(next.fireTime.shortTimeText(), style = CalarmType.title, color = c.accent)
                Text(next.title, style = CalarmType.boardDetail, color = c.textSecondary, maxLines = 1, modifier = Modifier.padding(bottom = 4.dp))
            }
        }
    }
    Spacer(Modifier.height(16.dp))
    BoardButton("Test alarm · ${AlarmScheduler.TEST_RING_SECONDS}s", viewModel::testAlarm, icon = R.drawable.ic_play)
    Spacer(Modifier.height(8.dp))
    BoardButton("Show tips again", {
        viewModel.replayTips()
        onClose()
    }, icon = R.drawable.ic_lightbulb)
    Spacer(Modifier.height(32.dp))
    Text(
        "CALarm ${BuildConfig.VERSION_NAME} · Build ${BuildConfig.VERSION_CODE}\nParth Chandak · © ${java.time.Year.now()}",
        style = CalarmType.boardDetail,
        color = c.textSecondary.copy(alpha = c.textSecondary.alpha * 0.7f),
        modifier = Modifier.fillMaxWidth(),
        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
    )
}

/** Filled sun / moon / half circle, like the iOS sun.max.fill, moon.fill and circle.lefthalf.filled. */
@Composable
private fun AppearanceGlyph(a: CalarmAppearance, color: Color) {
    androidx.compose.foundation.Canvas(Modifier.size(20.dp)) {
        val r = size.minDimension / 2f
        when (a) {
            CalarmAppearance.DARK -> {
                val moon = androidx.compose.ui.graphics.Path().apply {
                    addOval(androidx.compose.ui.geometry.Rect(center, r * 0.9f))
                }
                val bite = androidx.compose.ui.graphics.Path().apply {
                    addOval(androidx.compose.ui.geometry.Rect(center + androidx.compose.ui.geometry.Offset(r * 0.55f, -r * 0.45f), r * 0.75f))
                }
                drawPath(androidx.compose.ui.graphics.Path.combine(androidx.compose.ui.graphics.PathOperation.Difference, moon, bite), color)
            }
            CalarmAppearance.LIGHT -> {
                drawCircle(color, r * 0.42f)
                repeat(8) { i ->
                    val angle = Math.toRadians(i * 45.0)
                    val dir = androidx.compose.ui.geometry.Offset(kotlin.math.cos(angle).toFloat(), kotlin.math.sin(angle).toFloat())
                    drawLine(color, center + dir * (r * 0.62f), center + dir * (r * 0.92f), strokeWidth = r * 0.16f, cap = androidx.compose.ui.graphics.StrokeCap.Round)
                }
            }
            CalarmAppearance.SYSTEM -> {
                drawCircle(color, r * 0.82f, style = androidx.compose.ui.graphics.drawscope.Stroke(r * 0.14f))
                drawArc(color, 90f, 180f, useCenter = true, topLeft = center - androidx.compose.ui.geometry.Offset(r * 0.82f, r * 0.82f), size = androidx.compose.ui.geometry.Size(r * 1.64f, r * 1.64f))
            }
        }
    }
}

@Composable
private fun AlarmsPage(state: ScheduleUiState, viewModel: ScheduleViewModel) {
    val c = LocalCalarm.current
    val offsets = AlarmOffset.defaultPreferenceOptions
    BoardSectionLabel("Default alarm · min before")
    FlapPicker(
        offsets.map { when (it) { AlarmOffset.NO_ALARM -> "OFF"; AlarmOffset.AT_EVENT_TIME -> "0"; AlarmOffset.SIXTY_MINUTES -> "1H"; AlarmOffset.ONE_DAY_BEFORE -> "1D"; else -> (it.leadSeconds / 60).toString() } },
        offsets.indexOf(state.defaultOffset),
        { viewModel.setDefaultOffset(offsets[it]) },
    )
    BoardSectionLabel("Declined meetings")
    FlapPicker(listOf("SILENT", "RING"), if (state.ringDeclined) 1 else 0, { viewModel.setRingDeclined(it == 1) })
    SmartArmingSection(state, viewModel)
    PauseSection(state, viewModel)
    BoardSectionLabel("Tell me when an alarm moves")
    FlapPicker(listOf("OFF", "ON"), if (state.notifyAlarmChanges) 1 else 0, { viewModel.setNotifyAlarmChanges(it == 1) })
    Footnote("Also when one is removed. Settings → Status lists every change.")
    BoardSectionLabel("Snooze · min")
    val snoozes = SnoozeDuration.entries
    FlapPicker(snoozes.map { it.minutes.toString() }, snoozes.indexOf(state.snooze), { viewModel.setSnooze(snoozes[it]) })
    BoardSectionLabel("Ring again if unanswered · min")
    val reRings = ReRing.Option.entries
    FlapPicker(reRings.map { it.label }, reRings.indexOf(state.reRing), { viewModel.setReRing(reRings[it]) })
    Footnote(
        if (state.reRing == ReRing.Option.OFF) "Rings for 10 minutes, then stops."
        else "Rings for 3 minutes, then once more ${state.reRing.minutes} minutes later.",
    )
    BoardSectionLabel("Countdown · min before ring")
    val leads = listOf(CountdownLead.OFF, CountdownLead.ALWAYS, CountdownLead.TEN, CountdownLead.FIVE, CountdownLead.TWO)
    FlapPicker(listOf("OFF", "ALL", "10", "5", "2"), leads.indexOf(state.countdownLead), { viewModel.setCountdownLead(leads[it]) })
    Footnote("OFF hides the countdown. Alarms still ring.")
    BoardSectionLabel("Sound")
    FlapPicker(listOf("RING", "VIBRATE"), if (state.vibrate) 1 else 0, { viewModel.setVibrate(it == 1) })
    AlarmSoundSection(state, viewModel)
    Footnote("Rings at the alarm volume, even on silent. PHONE picks one of the phone's tones.")
    BoardSectionLabel("Do Not Disturb")
    FlapPicker(listOf("RING", "VIBRATE"), if (state.vibrateDuringDnd) 1 else 0, { viewModel.setVibrateDuringDnd(it == 1) })
    if (!state.vibrate && state.vibrateDuringDnd && AlarmRingService.isDoNotDisturbOn(LocalContext.current)) {
        Footnote("Vibrating now because Do Not Disturb is on.", color = c.accent)
    }
}

/** Settings → Alarms → Sound: which sound rings, with a short preview. */
@Composable
private fun AlarmSoundSection(state: ScheduleUiState, viewModel: ScheduleViewModel) {
    val context = LocalContext.current
    val preview = remember { AlarmSoundPreview(context) }
    DisposableEffect(Unit) { onDispose { preview.stop() } }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        if (result.resultCode != Activity.RESULT_OK) return@rememberLauncherForActivityResult
        val picked = result.data?.let { IntentCompat.getParcelableExtra(it, RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java) }
        if (picked != null) viewModel.setPickedAlarmSound(picked.toString())
    }
    val sounds = AlarmSound.entries
    Spacer(Modifier.height(8.dp))
    FlapPicker(sounds.map { it.tile }, sounds.indexOf(state.alarmSound), { i ->
        preview.stop()
        val sound = sounds[i]
        if (sound == AlarmSound.PHONE) {
            runCatching { picker.launch(alarmTonePicker(state.alarmSoundUri)) }
        } else {
            viewModel.setAlarmSound(sound)
        }
    }, columns = 4)
    Spacer(Modifier.height(10.dp))
    BoardButton(
        "Preview ${state.alarmSound.title.removeSuffix("…")}",
        { preview.play(state.alarmSound, state.alarmSoundUri) },
        icon = R.drawable.ic_play,
    )
}

private fun alarmTonePicker(currentUri: String?): Intent =
    Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
        .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
        .putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Alarm sound")
        .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
        .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, false)
        .apply { currentUri?.let { putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, Uri.parse(it)) } }

/**
 * Settings → Alarms → Smart arming. Shown on any phone with the RAM to run Gemma 3 1B; the
 * model is downloaded once, on Wi-Fi, when the setting is first turned on.
 */
@Composable
private fun SmartArmingSection(state: ScheduleUiState, viewModel: ScheduleViewModel) {
    if (!state.smartArmingOffered) return
    LaunchedEffect(Unit) { viewModel.checkSmartArming() }
    val c = LocalCalarm.current
    val model = state.smartArmingModel
    BoardSectionLabel("Smart arming · experimental")
    FlapPicker(listOf("OFF", "ON"), if (state.smartArming) 1 else 0, { viewModel.setSmartArming(it == 1) })
    Footnote("On-device AI picks which events ring. It can be wrong. What you set yourself always wins.")
    Footnote(
        ModelDownload.describe(model),
        color = if (state.smartArming && model != SmartArmingModelState.Ready) c.accent else null,
    )
    when (model) {
        SmartArmingModelState.Absent, is SmartArmingModelState.Failed ->
            if (state.smartArming) BoardButton("Download model", viewModel::downloadSmartArmingModel)
        SmartArmingModelState.Ready, is SmartArmingModelState.Waiting, is SmartArmingModelState.Downloading ->
            BoardButton("Delete model", viewModel::deleteSmartArmingModel)
        SmartArmingModelState.Unconfigured -> Unit
    }
    if (state.smartArming && model == SmartArmingModelState.Ready) {
        if (SmartArmingModelSource.FOLLOWS_RULES) SmartArmingRulesSection(state.smartArmingRules, viewModel::addSmartArmingRule, viewModel::removeSmartArmingRule)
        state.smartArmingReport?.let { SmartArmingReportSection(it) }
    }
}

/** The user's own rules for the model, in their words (iOS `SmartArmingRulesView`). The placeholder is the whole manual. */
@Composable
internal fun SmartArmingRulesSection(rules: List<String>, onAdd: (String) -> Unit, onRemove: (String) -> Unit) {
    val c = LocalCalarm.current
    var draft by rememberSaveable { mutableStateOf("") }
    val add = {
        onAdd(draft)
        draft = ""
    }
    rules.forEach { rule ->
        RuleRow {
            Text(rule, Modifier.weight(1f).padding(vertical = 8.dp), style = CalarmType.boardTitle, color = c.textPrimary)
            Box(
                Modifier.size(48.dp).clickable(role = Role.Button, onClickLabel = "Remove rule: $rule") { onRemove(rule) },
                contentAlignment = Alignment.Center,
            ) { Icon(painterResource(R.drawable.ic_close), "Remove rule: $rule", Modifier.size(14.dp), tint = c.textSecondary) }
        }
    }
    if (rules.size < SmartArming.RULE_LIMIT) {
        RuleRow {
            BasicTextField(
                draft,
                { draft = it },
                Modifier.weight(1f).semantics { contentDescription = "Add a rule" },
                textStyle = CalarmType.boardTitle.copy(color = c.textPrimary),
                singleLine = true,
                cursorBrush = SolidColor(c.accent),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { add() }),
                decorationBox = { field ->
                    Box(contentAlignment = Alignment.CenterStart) {
                        if (draft.isEmpty()) {
                            Text(if (rules.isEmpty()) "Add a rule: never ring for lunch" else "Add a rule", style = CalarmType.boardTitle, color = c.textSecondary, maxLines = 1)
                        }
                        field()
                    }
                },
            )
            if (draft.isNotEmpty()) {
                Box(Modifier.size(48.dp).clickable(role = Role.Button, onClick = add), contentAlignment = Alignment.Center) {
                    Text("ADD", style = CalarmType.boardLabel, color = c.accent)
                }
            }
        }
    }
}

@Composable
private fun RuleRow(content: @Composable RowScope.() -> Unit) {
    val line = LocalCalarm.current.separator
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).drawBehind {
            drawRect(line, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx()))
        },
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

/** What smart arming did, or why it did nothing (iOS `SmartArmingReportView`). */
@Composable
internal fun SmartArmingReportSection(report: SmartArmingReport) {
    var showsAll by remember { mutableStateOf(false) }
    Footnote(report.status, color = LocalCalarm.current.accent)
    // Closed until asked for: the schedule already shows each decision on its event.
    if (showsAll) report.items.forEach { item ->
        BoardLine(item.title, Modifier.clearAndSetSemantics { contentDescription = item.spoken }, detail = item.detail) { ArmSquare(item.armed) }
    }
    if (report.items.isNotEmpty()) BoardButton(if (showsAll) "Hide decisions" else "Show decisions", { showsAll = !showsAll }, Modifier.padding(top = 10.dp))
}

/** Settings → Alarms → Pause all alarms: the day alarms resume, at local midnight starting it. */
@Composable
private fun PauseSection(state: ScheduleUiState, viewModel: ScheduleViewModel) {
    val c = LocalCalarm.current
    val context = LocalContext.current
    val zone = java.time.ZoneId.systemDefault()
    val now = java.time.Instant.now()
    val activeUntil = com.calarmapp.calarm.core.AlarmPause.activeUntil(state.pausedUntil, now)
    val earliest = com.calarmapp.calarm.core.AlarmPause.earliestResumeDay(now, zone)
    var draft by remember { mutableStateOf(earliest) }
    val shown = activeUntil?.atZone(zone)?.toLocalDate() ?: draft
    val pick = {
        android.app.DatePickerDialog(
            context,
            { _, year, month, day ->
                val chosen = java.time.LocalDate.of(year, month + 1, day)
                if (activeUntil == null) draft = chosen else viewModel.pauseAlarms(chosen)
            },
            shown.year,
            shown.monthValue - 1,
            shown.dayOfMonth,
        ).apply { datePicker.minDate = earliest.atStartOfDay(zone).toInstant().toEpochMilli() }.show()
    }
    BoardSectionLabel("Pause all alarms")
    BoardLine(if (activeUntil == null) "Resume on" else "Paused · resume on", onClick = pick) {
        BoardValue(com.calarmapp.calarm.core.AlarmPause.dayText(shown.atStartOfDay(zone).toInstant(), zone), c.accent, chevron = true)
    }
    Spacer(Modifier.height(10.dp))
    if (activeUntil == null) {
        BoardButton("Pause alarms", { viewModel.pauseAlarms(draft) }, icon = R.drawable.ic_pause)
    } else {
        BoardButton("Resume now", viewModel::resumeAlarms, icon = R.drawable.ic_play, prominent = true)
    }
    Footnote(
        activeUntil?.let { "No calendar alarms until ${com.calarmapp.calarm.core.AlarmPause.dayText(it, zone)}. Then they come back by themselves." }
            ?: "Alarms stay set and come back that day.",
        color = if (activeUntil == null) null else c.accent,
    )
}

@Composable
private fun CalendarsPage(state: ScheduleUiState, viewModel: ScheduleViewModel) {
    val c = LocalCalarm.current
    if (state.calendars.isEmpty()) {
        BoardSectionLabel("Calendars")
        Footnote("Grant calendar access to choose calendars.")
    }
    state.calendars.groupBy { it.account.ifEmpty { "This phone" } }.forEach { (account, calendars) ->
        BoardSectionLabel(account)
        calendars.forEach { cal ->
            val on = state.isOn(cal)
            BoardLine(cal.title, detail = if (cal.isHidden) "Hidden in your calendar app" else null, dotColor = cal.color?.let { Color(it) }) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(if (on) "${state.upcomingCounts[cal.id] ?: 0}" else "—", style = CalarmType.boardDetail, color = if (on) c.accent else c.textSecondary)
                    ArmSquareToggle(on, "${cal.title} calendar", { viewModel.setCalendarsEnabled(listOf(cal), !on) })
                }
            }
        }
        // "Turn all on" leaves hidden calendars alone: each of those is a choice of its own.
        val shown = calendars.filter { !it.isHidden }
        CalendarSelectionPolicy.bulkAction(shown.map(state::isOn))?.let { action ->
            Box(Modifier.fillMaxWidth().heightIn(min = 44.dp), contentAlignment = Alignment.CenterStart) {
                Text(action.title, style = CalarmType.boardDetail, color = c.accent, modifier = Modifier.clickable { viewModel.setCalendarsEnabled(if (action.enables) shown else calendars, action.enables) }.padding(vertical = 12.dp))
            }
        }
    }
    Footnote(
        "Upcoming events in the next ${AlarmOffset.recommendedFetchDays} days, without all-day ones.",
        Modifier.padding(top = 2.dp),
    )
    // Android has no Outlook client of its own: Outlook reaches CALarm through the system
    // calendar, which the Outlook app only fills once its calendar sync is switched on.
    Footnote("Outlook missing? Outlook app → Settings → your account → Sync calendars.")
    val context = LocalContext.current
    Spacer(Modifier.height(16.dp))
    // The iPhone's "Connect Google / Outlook" buttons: on Android an account added to the phone syncs its calendars here.
    BoardButton("Add a calendar account", {
        runCatching { context.startActivity(android.content.Intent(android.provider.Settings.ACTION_ADD_ACCOUNT).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }, icon = R.drawable.ic_add_circle)
}

@Composable
private fun LookPage(state: ScheduleUiState, viewModel: ScheduleViewModel) {
    val c = LocalCalarm.current
    val haptics = LocalHapticFeedback.current
    val shape = RoundedCornerShape(14.dp)
    Column(
        Modifier.padding(top = 8.dp).fillMaxWidth().clip(shape).background(c.background).border(1.dp, c.surfaceStroke, shape).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("09:00", style = CalarmType.time, color = c.accent)
            Text("Standup", style = CalarmType.boardTitle, color = c.accent, modifier = Modifier.weight(1f))
            Text("−10m", style = CalarmType.boardDetail, color = c.accent)
            Box(Modifier.size(24.dp), contentAlignment = Alignment.Center) { com.calarmapp.calarm.ui.components.ArmSquare(true) }
        }
        // The countdown notification, tinted the way the setting below chooses (iOS: the compact Island).
        val tint = if (state.useCalendarColor) Color(0xFF4F8CFF) else state.accent.color
        Row(
            Modifier.align(Alignment.CenterHorizontally).width(200.dp).height(32.dp).clip(RoundedCornerShape(16.dp)).background(Color.Black).padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text("STANDUP", style = CalarmType.boardLabel, color = tint, modifier = Modifier.weight(1f))
            Text("42:10", style = CalarmType.boardLabel, color = tint)
        }
    }
    BoardSectionLabel("Accent")
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        CalarmAccent.entries.forEach { accent ->
            val selected = accent == state.accent
            val color = accent.color(c.isDark)
            Box(
                Modifier.weight(1f).aspectRatio(1f).heightIn(min = 32.dp)
                    .clickable {
                        haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                        viewModel.setAccent(accent)
                    }
                    .semantics { contentDescription = accent.title + if (selected) ", selected" else "" },
                contentAlignment = Alignment.Center,
            ) {
                if (selected) Box(Modifier.fillMaxSize().border(1.5.dp, color, RoundedCornerShape(8.dp)))
                Box(
                    Modifier.fillMaxSize().padding(if (selected) 3.dp else 0.dp)
                        .glow(if (selected) color.copy(alpha = 0.6f) else Color.Transparent, 6.dp, 6.dp)
                        .clip(RoundedCornerShape(6.dp)).background(color),
                )
            }
        }
    }
    BoardSectionLabel("Appearance")
    val modes = CalarmAppearance.entries
    FlapPicker(modes.map { it.title.uppercase() }, modes.indexOf(state.appearance), { viewModel.setAppearance(modes[it]) })
    BoardSectionLabel("Countdown")
    BoardLine("Use each calendar’s colour", detail = "On the countdown and alarm notifications") {
        ArmSquareToggle(state.useCalendarColor, "Use each calendar’s colour", { viewModel.setUseCalendarColor(!state.useCalendarColor) })
    }
}

@Composable
private fun StatusPage(
    state: ScheduleUiState,
    setup: List<SetupStep>,
    health: List<RingHealth.Warning>,
    viewModel: ScheduleViewModel,
    onFix: (SetupStep) -> Unit,
    onFixHealth: (RingHealth.Fix) -> Unit,
) {
    val c = LocalCalarm.current
    val context = LocalContext.current
    val now = Instant.now()
    val zone = java.time.ZoneId.systemDefault()
    val dndOn = AlarmRingService.isDoNotDisturbOn(context)
    val soundNow = SoundPolicy.label(state.vibrate, state.vibrateDuringDnd, dndOn)
    val vibratesNow = SoundPolicy.vibrates(state.vibrate, state.vibrateDuringDnd, dndOn)
    if (setup.isNotEmpty() || state.failures.isNotEmpty() || health.isNotEmpty()) {
        BoardSectionLabel("Now")
        setup.forEach { step ->
            LogLine("NOW", "FAIL", c.destructive, step.title) {
                Text(step.action, style = CalarmType.boardDetail, color = c.accent, modifier = Modifier.clickable { onFix(step) })
            }
        }
        health.forEach { warning ->
            val critical = warning.severity == RingHealth.Severity.CRITICAL
            LogLine("NOW", if (critical) "FAIL" else "WARN", if (critical) c.destructive else c.accent, "${warning.title}. ${warning.detail}") {
                warning.fix?.let { fix ->
                    Text(fix.action, style = CalarmType.boardDetail, color = c.accent, modifier = Modifier.clickable { onFixHealth(fix) })
                }
            }
        }
        state.failures.forEach { failure ->
            LogLine("NOW", "FAIL", c.destructive, failure) {
                Text("Retry", style = CalarmType.boardDetail, color = c.accent, modifier = Modifier.clickable { viewModel.refresh() })
            }
        }
    }
    BoardSectionLabel("Armed")
    val armed = state.events.flatMap { e -> e.scheduledAlarms(now).map { e to it } }.sortedBy { it.second.fireTime }
    if (armed.isEmpty()) {
        Text("No alarms armed.", style = CalarmType.boardDetail, color = c.textSecondary, modifier = Modifier.padding(vertical = 4.dp))
    } else {
        armed.forEach { (event, alarm) -> LogLine(alarm.fireTime.shortTimeText(), if (vibratesNow) "VIB" else "RING", c.accent, event.title) }
    }
    Footnote("Sound now: $soundNow.", Modifier.padding(top = 0.dp))
    if (state.missed.isNotEmpty()) {
        BoardSectionLabel("Missed · 24h")
        state.missed.forEach { LogLine(it.fireTime.shortTimeText(), "MISSED", c.destructive, it.title) }
    }
    val days = com.calarmapp.calarm.core.ActivityLog.days(state.log, now, zone)
    if (days.isEmpty()) {
        BoardSectionLabel("Today")
        Text("Nothing logged yet.", style = CalarmType.boardDetail, color = c.textSecondary)
    } else {
        days.forEach { day ->
            BoardSectionLabel(day.title)
            day.entries.forEach { entry ->
                val color = when (entry.kind) {
                    com.calarmapp.calarm.core.ActivityLog.Kind.FAIL -> c.destructive
                    com.calarmapp.calarm.core.ActivityLog.Kind.SYNC, com.calarmapp.calarm.core.ActivityLog.Kind.FOCUS, com.calarmapp.calarm.core.ActivityLog.Kind.PAUSE -> c.textSecondary
                    else -> c.accent
                }
                LogLine(entry.time.shortTimeText(), entry.kind.label, color, entry.text)
            }
        }
    }
    Spacer(Modifier.height(20.dp))
    BoardButton("Test alarm · ${AlarmScheduler.TEST_RING_SECONDS}s", viewModel::testAlarm, icon = R.drawable.ic_play)
    val checks = listOf(
        "calendar access" to if (SetupStep.CALENDAR in setup) "Off" else "Allowed",
        "alarm access" to if (SetupStep.EXACT_ALARMS in setup) "Off" else "Allowed",
        "notifications" to if (SetupStep.NOTIFICATIONS in setup) "Off" else "Allowed",
        "full screen" to if (SetupStep.FULL_SCREEN in setup) "Off" else "Allowed",
        "do not disturb" to if (dndOn) "On" else "Off",
        "missed alarms" to if (state.missed.isEmpty()) "None · 24h" else "${state.missed.size} · 24h",
        "armed" to "${state.scheduledCount}",
        "last sync" to (state.lastSync?.shortTimeText() ?: "—"),
        "events loaded" to "${state.events.size} · ${state.calendars.count(state::isOn)}/${state.calendars.size} cals",
    )
    Spacer(Modifier.height(12.dp))
    BoardButton("Share log", {
        val header = listOf(
            "CALarm ${BuildConfig.VERSION_NAME} · Build ${BuildConfig.VERSION_CODE} · Android ${android.os.Build.VERSION.RELEASE}",
            "Exported ${Instant.now()}",
            "Sound now: $soundNow",
        ) + checks.map { (k, v) -> "${k.replaceFirstChar(Char::uppercase)}: $v" } + "Armed:" +
            armed.map { (event, alarm) -> "  ${alarm.fireTime}  ${if (vibratesNow) "VIB" else "RING"}  ${event.title}" }
        val send = android.content.Intent(android.content.Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(android.content.Intent.EXTRA_SUBJECT, "CALarm log")
            .putExtra(android.content.Intent.EXTRA_TEXT, viewModel.shareLogText(header))
        context.startActivity(android.content.Intent.createChooser(send, "Share log").addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
    })
    Footnote("Kept on this phone for 7 days.")
    Text(
        checks.joinToString(" · ") { (k, v) -> "$k $v" },
        style = CalarmType.boardDetail,
        color = c.textSecondary.copy(alpha = c.textSecondary.alpha * 0.7f),
        modifier = Modifier.padding(top = 6.dp),
    )
}

@Composable
private fun LogLine(time: String, kind: String, kindColor: Color, text: String, trailing: @Composable () -> Unit = {}) {
    val c = LocalCalarm.current
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
        Text(time, style = CalarmType.boardDetail, color = c.textPrimary, modifier = Modifier.width(64.dp))
        Text(kind, style = CalarmType.boardDetail, color = kindColor)
        Text(text, style = CalarmType.boardDetail, color = c.textSecondary, modifier = Modifier.weight(1f))
        trailing()
    }
}


/** Settings → What's new: every version's notes, newest first (iOS `WhatsNewList`). */
@Composable
private fun WhatsNewPage(releases: List<WhatsNewRelease>) {
    val c = LocalCalarm.current
    if (releases.isEmpty()) {
        Text("Nothing here yet.", style = CalarmType.boardDetail, color = c.textSecondary, modifier = Modifier.padding(top = 18.dp))
    }
    releases.forEach { release ->
        BoardSectionLabel("${release.version} · ${WhatsNew.displayDate(release.date)}")
        Column(Modifier.padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            release.notes.forEach { note ->
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.semantics(mergeDescendants = true) {}) {
                    Box(Modifier.padding(top = 7.dp).size(6.dp).clip(RoundedCornerShape(3.dp)).background(c.accent))
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(note.title, style = CalarmType.boardTitle, color = c.textPrimary)
                        Text(note.detail, style = CalarmType.boardDetail, color = c.textSecondary)
                    }
                }
            }
        }
    }
}

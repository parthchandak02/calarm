package com.calarmapp.calarm.ui

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import com.calarmapp.calarm.alarm.AlarmRingService
import com.calarmapp.calarm.alarm.AlarmScheduler
import com.calarmapp.calarm.alarm.DirectBootPlan
import com.calarmapp.calarm.core.AppUpdate
import com.calarmapp.calarm.core.AppUpdateState
import com.calarmapp.calarm.data.AppUpdater
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.calarmapp.calarm.core.AlarmSound
import com.calarmapp.calarm.core.ActivityLog
import com.calarmapp.calarm.core.AlarmJournal
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.AlarmPause
import com.calarmapp.calarm.core.CountdownLead
import com.calarmapp.calarm.core.DefaultAlarmChange
import com.calarmapp.calarm.core.DepartureBoard
import com.calarmapp.calarm.core.Tip
import com.calarmapp.calarm.core.WhatsNew
import com.calarmapp.calarm.core.WhatsNewRelease
import com.calarmapp.calarm.BuildConfig
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.SmartArming
import com.calarmapp.calarm.core.SmartArmingCandidate
import com.calarmapp.calarm.core.SmartArmingInput
import com.calarmapp.calarm.core.ModelDownload
import com.calarmapp.calarm.core.ModelDownloadSnapshot
import com.calarmapp.calarm.core.SmartArmingModelSource
import com.calarmapp.calarm.core.SmartArmingReport
import com.calarmapp.calarm.core.SmartArmingModelState
import com.calarmapp.calarm.data.GemmaModel
import com.calarmapp.calarm.data.ModelDownloadWorker
import com.calarmapp.calarm.data.SmartArmingModelFiles
import com.calarmapp.calarm.core.ReRing
import com.calarmapp.calarm.core.SnoozeDuration
import com.calarmapp.calarm.data.CalendarInfo
import com.calarmapp.calarm.core.CalendarSelection
import com.calarmapp.calarm.data.ScheduleRepository
import com.calarmapp.calarm.ui.theme.CalarmAccent
import com.calarmapp.calarm.ui.theme.CalarmAppearance
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

data class ScheduleUiState(
    val events: List<ScheduleEvent> = emptyList(),
    val tooSoon: Set<String> = emptySet(),
    val calendars: List<CalendarInfo> = emptyList(),
    val upcomingCounts: Map<String, Int> = emptyMap(),
    val calendarSelection: CalendarSelection = CalendarSelection(),
    val defaultOffset: AlarmOffset = AlarmOffset.NO_ALARM,
    val snooze: SnoozeDuration = SnoozeDuration.FIVE,
    val reRing: ReRing.Option = ReRing.Option.DEFAULT,
    val ringDeclined: Boolean = false,
    val notifyAlarmChanges: Boolean = true,
    val countdownLead: CountdownLead = CountdownLead.DEFAULT,
    val pausedUntil: Instant? = null,
    val vibrate: Boolean = false,
    val vibrateDuringDnd: Boolean = false,
    val alarmSound: AlarmSound = AlarmSound.SYSTEM,
    val alarmSoundUri: String? = null,
    val useCalendarColor: Boolean = false,
    val missed: List<AlarmJournal.Missed> = emptyList(),
    val failures: List<String> = emptyList(),
    val log: List<ActivityLog.Entry> = emptyList(),
    val pendingAlignment: DefaultAlarmChange.Offer? = null,
    val tipsDone: Set<String> = emptySet(),
    val testAlarmMessage: String? = null,
    val accent: CalarmAccent = CalarmAccent.AMBER,
    val appearance: CalarmAppearance = CalarmAppearance.DARK,
    val scheduledCount: Int = 0,
    val lastSync: Instant? = null,
    val loading: Boolean = false,
    val loaded: Boolean = false,
    val smartArming: Boolean = false,
    /** Settings offers smart arming only on phones with the RAM to run the model. */
    val smartArmingOffered: Boolean = false,
    val smartArmingModel: SmartArmingModelState = SmartArmingModelState.Absent,
    val smartArmingRules: List<String> = emptyList(),
    val smartArmingReport: SmartArmingReport? = null,
) {
    fun isOn(calendar: CalendarInfo) = calendarSelection.isOn(calendar.id, calendar.isHidden)

    val missedIds: Set<String> get() = missed.flatMap { it.occurrenceIds }.toSet()

    /** Every ring still ahead, less those a pause withholds; once it ends those are past anyway. */
    fun upcomingRings(now: Instant): List<DepartureBoard.Ring> = events.flatMap { e ->
        e.scheduledAlarms(now)
            .filter { !AlarmPause.withholds(it.fireTime, pausedUntil, now) }
            .map { DepartureBoard.Ring(e.id, e.title, it.fireTime) }
    }
}

class ScheduleViewModel(app: Application) : AndroidViewModel(app) {
    private val repository = ScheduleRepository(app)
    private val prefs = repository.preferences
    private val scheduler = AlarmScheduler(app)
    private val _state = MutableStateFlow(
        ScheduleUiState(accent = CalarmAccent.from(prefs.accent), appearance = CalarmAppearance.from(prefs.appearance)),
    )
    val state: StateFlow<ScheduleUiState> = _state.asStateFlow()

    /** Every version's notes for Settings → What's new, newest first. */
    val whatsNewReleases: List<WhatsNewRelease> by lazy {
        runCatching { app.assets.open(WhatsNew.ASSET).bufferedReader().use { it.readText() } }
            .map { WhatsNew.parse(it) }
            .getOrDefault(emptyList())
    }

    private val _whatsNew = MutableStateFlow<List<WhatsNewRelease>>(emptyList())
    /** The versions to thank the user for on the schedule; empty once seen. */
    val whatsNew: StateFlow<List<WhatsNewRelease>> = _whatsNew.asStateFlow()

    init {
        if (!prefs.tipsSeeded) {
            // Runs before any permission prompt, so a granted calendar still means "used CALarm before".
            if (Tip.isReturningUser(repository.calendars.hasPermission(), prefs.hasSavedPreferences)) {
                prefs.tipsDone = Tip.entries.map { it.key }.toSet()
            }
            prefs.tipsSeeded = true
        }
        _state.value = _state.value.copy(tipsDone = prefs.tipsDone)
        // Like the tips, before any permission prompt: a fresh install is told nothing.
        if (repository.store.getString(WhatsNew.LAST_SEEN_KEY) == null) {
            val returning = Tip.isReturningUser(repository.calendars.hasPermission(), prefs.hasSavedPreferences)
            repository.store.putString(WhatsNew.LAST_SEEN_KEY, WhatsNew.initialLastSeen(returning, BuildConfig.VERSION_NAME, whatsNewReleases))
        }
        _whatsNew.value = WhatsNew.releasesToAnnounce(whatsNewReleases, repository.store.getString(WhatsNew.LAST_SEEN_KEY), BuildConfig.VERSION_NAME)
    }

    fun markWhatsNewSeen() {
        repository.store.putString(WhatsNew.LAST_SEEN_KEY, BuildConfig.VERSION_NAME)
        _whatsNew.value = emptyList()
    }

    private val updater = AppUpdater(AppUpdateManagerFactory.create(app), AppUpdate(repository.store, BuildConfig.VERSION_CODE))
    val appUpdate: StateFlow<AppUpdateState> = updater.state
    val updateHidden: StateFlow<Boolean> = updater.hidden

    /** On every open; Google Play itself is asked at most once a day while CALarm is up to date. */
    fun checkForUpdate() = updater.checkIfDue(Instant.now())

    fun startUpdate(launcher: ActivityResultLauncher<IntentSenderRequest>, openStore: () -> Unit) = updater.start(launcher, openStore)

    /** Returns why not yet, when an alarm is ringing or close; otherwise restarts and returns null. */
    fun restartToUpdate(onFailure: () -> Unit): String? {
        if (AlarmRingService.isRinging) return "An alarm is ringing. Stop it, then restart CALarm."
        // The boot plan also holds snoozes, re-rings and test rings, which the schedule does not.
        val rings = DirectBootPlan.load(getApplication()).map { it.fireTime }
        AppUpdate.ringTooCloseToRestart(rings, Instant.now())?.let {
            return "An alarm is set for ${it.shortTimeText()}. Restart CALarm after it rings."
        }
        updater.restart(onFailure)
        return null
    }

    fun hideUpdate() = updater.hideForADay(Instant.now())

    fun refresh() = reload(reportAlarmChanges = true)

    /** A reload after the user's own change does not report it as a calendar change. */
    private fun reload(reportAlarmChanges: Boolean) {
        _state.value = _state.value.copy(loading = true)
        viewModelScope.launch {
            val now = Instant.now()
            val snapshot = withContext(Dispatchers.IO) { repository.sync(now, reportAlarmChanges) }
            val calendars = withContext(Dispatchers.IO) { repository.calendars.calendars() }
            val all = withContext(Dispatchers.IO) { repository.calendars.upcoming(now, AlarmOffset.recommendedFetchDays, selection = null).orEmpty() }
            val log = withContext(Dispatchers.IO) { ActivityLog.load(repository.store) }
            val report = withContext(Dispatchers.IO) { smartArmingReport(snapshot.events) }
            val previous = _state.value
            _state.value = ScheduleUiState(
                events = snapshot.events,
                tooSoon = snapshot.plan.tooSoon.map { it.occurrenceId }.toSet(),
                calendars = calendars,
                upcomingCounts = all.filter { it.start >= now }.groupingBy { it.calendarId }.eachCount(),
                calendarSelection = prefs.calendarSelection,
                defaultOffset = prefs.defaultOffset,
                snooze = prefs.snooze,
                reRing = prefs.reRing,
                ringDeclined = prefs.ringDeclinedEvents,
                notifyAlarmChanges = prefs.notifyAlarmChanges,
                countdownLead = prefs.countdownLead,
                pausedUntil = prefs.pausedUntil,
                vibrate = prefs.vibrateInsteadOfRinging,
                vibrateDuringDnd = prefs.vibrateDuringDnd,
                alarmSound = prefs.alarmSound,
                alarmSoundUri = prefs.alarmSoundUri,
                useCalendarColor = prefs.useCalendarColor,
                missed = snapshot.missed,
                failures = snapshot.failures,
                log = log,
                pendingAlignment = previous.pendingAlignment,
                tipsDone = prefs.tipsDone,
                testAlarmMessage = previous.testAlarmMessage,
                accent = CalarmAccent.from(prefs.accent),
                appearance = CalarmAppearance.from(prefs.appearance),
                scheduledCount = snapshot.scheduled,
                lastSync = now,
                loading = false,
                loaded = true,
                smartArming = prefs.smartArmingEnabled,
                smartArmingOffered = previous.smartArmingOffered,
                smartArmingModel = previous.smartArmingModel,
                smartArmingRules = prefs.smartArmingRules,
                smartArmingReport = report,
            )
            runSmartArming()
        }
    }

    private val modelFiles = SmartArmingModelFiles(app)
    private var smartArmingJob: Job? = null
    private var lastDownload: ModelDownloadSnapshot? = null

    init {
        _state.value = _state.value.copy(
            smartArmingOffered = ModelDownload.offered(SmartArmingModelFiles.totalRam(app)),
            smartArmingModel = modelState(null),
        )
        // The user asked for the model once; a new version of it replaces the old one, on Wi-Fi as before.
        viewModelScope.launch {
            val replace = withContext(Dispatchers.IO) { prefs.smartArmingEnabled && !modelFiles.isReady() && modelFiles.hasOutdated() }
            if (replace) downloadSmartArmingModel()
        }
        viewModelScope.launch {
            ModelDownloadWorker.observe(app).collect { snapshot ->
                val finishedNow = snapshot?.state == "SUCCEEDED" && lastDownload?.state != "SUCCEEDED"
                lastDownload = snapshot
                val state = withContext(Dispatchers.IO) { modelState(snapshot) }
                _state.value = _state.value.copy(smartArmingModel = state)
                if (finishedNow && state == SmartArmingModelState.Ready) runSmartArming()
            }
        }
    }

    /** Reads the disk: whether the file is there, and how much of a paused download is. */
    private fun modelState(snapshot: ModelDownloadSnapshot?): SmartArmingModelState {
        val withPartial = snapshot?.let { if (it.state == "RUNNING") it else it.copy(bytes = modelFiles.partial.length()) }
        return ModelDownload.state(modelFiles.isReady(), ModelDownload.isValidSha256(SmartArmingModelSource.SHA256), withPartial)
    }

    /** Called when Settings opens, in case the file changed while the app was away. */
    fun checkSmartArming() {
        viewModelScope.launch {
            val state = withContext(Dispatchers.IO) { modelState(lastDownload) }
            _state.value = _state.value.copy(smartArmingModel = state)
        }
    }

    /** On starts the one-time model download if it is not on the phone; off removes every alarm the model added. */
    fun setSmartArming(on: Boolean) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) {
                prefs.smartArmingEnabled = on
                ActivityLog.record(repository.store, ActivityLog.Kind.SMART, if (on) "on" else "off")
            }
            _state.value = _state.value.copy(smartArming = on)
            if (!on) {
                smartArmingJob?.cancel()
                smartArmingJob = null
            } else if (!modelFiles.isReady()) {
                downloadSmartArmingModel()
            }
            reload(reportAlarmChanges = false)
        }
    }

    fun addSmartArmingRule(text: String) = changeSmartArmingRules { SmartArming.addingRule(text, it) }

    fun removeSmartArmingRule(rule: String) = changeSmartArmingRules { it - rule }

    /** Every event is asked about again under the new rules; what was left off rings by default until then. */
    private fun changeSmartArmingRules(edit: (List<String>) -> List<String>) {
        viewModelScope.launch {
            val rules = withContext(Dispatchers.IO) {
                val before = prefs.smartArmingRules
                edit(before).takeIf { it != before }?.also {
                    prefs.smartArmingRules = it
                    prefs.smartArmingDecisions = SmartArming.droppingStaleSkips(prefs.smartArmingDecisions, emptyList(), SmartArming.rulesKey(it))
                    ActivityLog.record(repository.store, ActivityLog.Kind.SMART, "rules: ${it.size}")
                }
            } ?: return@launch
            _state.value = _state.value.copy(smartArmingRules = rules)
            smartArmingJob?.cancel()
            reload(reportAlarmChanges = false)
        }
    }

    fun downloadSmartArmingModel() {
        if (ModelDownload.isValidSha256(SmartArmingModelSource.SHA256)) ModelDownloadWorker.start(getApplication())
    }

    /** Frees the space. Alarms the model already added stay until smart arming is turned off; what it left off rings by default again. */
    fun deleteSmartArmingModel() {
        smartArmingJob?.cancel()
        ModelDownloadWorker.cancel(getApplication())
        viewModelScope.launch {
            val state = withContext(Dispatchers.IO) {
                modelFiles.delete()
                prefs.smartArmingDecisions = SmartArming.withoutSkips(prefs.smartArmingDecisions)
                ActivityLog.record(repository.store, ActivityLog.Kind.SMART, "model deleted")
                modelState(null)
            }
            _state.value = _state.value.copy(smartArmingModel = state)
            reload(reportAlarmChanges = false)
        }
    }

    private fun smartArmingCandidates(events: List<ScheduleEvent>): List<SmartArmingCandidate> =
        events.map { event ->
            SmartArmingCandidate(
                input = SmartArmingInput.of(event),
                hasUserChoice = prefs.hasUserChoice(event.id, event.seriesId),
                isDeclined = event.isDeclined,
                leadWithoutModelSeconds = prefs.leadWithoutModelSeconds(event.id, event.isDeclined, event.seriesId),
                currentLeadSeconds = event.alarmOffsets.maxOfOrNull { it.leadSeconds },
            )
        }

    /** Settings → Alarms, under Smart arming; null while it is off. */
    private fun smartArmingReport(events: List<ScheduleEvent>): SmartArmingReport? {
        if (!prefs.smartArmingEnabled) return null
        val default = prefs.defaultOffset
        return SmartArmingReport.make(
            smartArmingCandidates(events),
            prefs.smartArmingDecisions,
            hasDefaultAlarm = default != AlarmOffset.NO_ALARM,
            rulesKey = SmartArming.rulesKey(prefs.smartArmingRules),
            now = Instant.now(),
        )
    }

    /**
     * Asks Gemma about each untouched upcoming event, from the view model only, so it
     * runs while CALarm is on screen and never from a background sync. The engine is loaded for
     * the run and closed after it, freeing about 1 GB. One run at a time; what it does not
     * reach, the next refresh does; until then the default alarm applies (see [SmartArming]).
     */
    private fun runSmartArming() {
        if (!prefs.smartArmingEnabled || !_state.value.smartArmingOffered || smartArmingJob?.isActive == true) return
        val previous = smartArmingJob
        smartArmingJob = viewModelScope.launch {
            // One just cancelled may still be closing its engine, and two would not fit in memory.
            previous?.join()
            if (!modelFiles.isReady()) return@launch
            val now = Instant.now()
            val events = _state.value.events
            val rules = withContext(Dispatchers.IO) { prefs.smartArmingRules }
            val rulesKey = SmartArming.rulesKey(rules)
            val (pending, examples) = withContext(Dispatchers.IO) {
                val stored = prefs.smartArmingDecisions
                SmartArming.eligible(smartArmingCandidates(events), now).filter {
                    SmartArming.needsClassification(stored[it.occurrenceId], SmartArming.inputKey(it), rulesKey)
                } to prefs.smartArmingExamples
            }
            if (pending.isEmpty()) return@launch
            // All ten examples, as on iOS: with them a prompt is a few hundred tokens of Gemma's 2,048,
            // and exampleCount's 1,500-token reserve was sized for a 4,000-token window.
            val usable = examples.takeLast(SmartArming.EXAMPLE_LIMIT)
            val gemma = GemmaModel.open(modelFiles.model, modelFiles.cacheDir) ?: return@launch
            val fresh = gemma.use { SmartArming.run(pending, usable, rules, it) }
            val changed = withContext(Dispatchers.IO) {
                if (!prefs.smartArmingEnabled) return@withContext 0
                val keep = _state.value.events.map { it.id }.toSet()
                // Asked again of the clock and the calendar: while the model was thinking an alarm
                // may have rung or a sync may have brought an edited event.
                val stillOpen = SmartArming.eligible(smartArmingCandidates(_state.value.events), Instant.now())
                val decisions = SmartArming.merged(prefs.smartArmingDecisions, SmartArming.current(fresh, stillOpen, SmartArming.rulesKey(prefs.smartArmingRules)), keep)
                prefs.smartArmingDecisions = decisions
                val rings = { event: ScheduleEvent -> prefs.effectiveAlarmOffsets(event.id, event.isDeclined, event.seriesId).isNotEmpty() }
                val added = _state.value.events.filter { !it.alarmEnabled && rings(it) }
                val silenced = _state.value.events.filter { it.alarmEnabled && !rings(it) }
                added.forEach { ActivityLog.record(repository.store, ActivityLog.Kind.SMART, "armed ${it.title} · ${decisions[it.id]?.reason.orEmpty()}") }
                silenced.forEach { ActivityLog.record(repository.store, ActivityLog.Kind.SMART, "left off ${it.title} · ${decisions[it.id]?.reason.orEmpty()}") }
                ActivityLog.record(repository.store, ActivityLog.Kind.SMART, "asked ${minOf(pending.size, SmartArming.PER_RUN_LIMIT)} · answered ${fresh.size} · armed ${added.size} · left off ${silenced.size}")
                fresh.size
            }
            // Any answer changes a row: even a yes to an event the default already rings gets its reason.
            if (changed > 0) reload(reportAlarmChanges = false)
        }
    }

    private fun recordSmartArmingChoice(event: ScheduleEvent, armed: Boolean) {
        if (!SmartArmingInput.of(event).isBusyOnly) prefs.recordSmartArmingChoice(event.title, armed)
    }

    override fun onCleared() {
        updater.close()
        smartArmingJob?.cancel()
    }

    fun toggleArmed(event: ScheduleEvent) {
        if (!event.alarmEnabled) markTipDone(Tip.ARM_ALARM)
        change {
            prefs.toggleArmed(event.id, event.isDeclined, event.seriesId)
            recordSmartArmingChoice(event, !event.alarmEnabled)
        }
    }

    /** Event detail's "Every occurrence" / "Only this one". */
    fun setEveryOccurrence(event: ScheduleEvent, armed: Boolean) {
        val seriesId = event.seriesId ?: return
        change {
            prefs.setSeriesArmed(armed, event.id, seriesId, event.alarmOffsets)
            recordSmartArmingChoice(event, armed || event.alarmEnabled)
        }
    }

    fun addOffset(event: ScheduleEvent, offset: AlarmOffset) = change {
        prefs.setAlarmOffsets(event.alarmOffsets + offset, event.id)
        if (event.isDeclined) prefs.markArmedByHandWhileDeclined(event.id)
        recordSmartArmingChoice(event, true)
    }

    fun removeOffset(event: ScheduleEvent, offset: AlarmOffset) = change {
        prefs.setAlarmOffsets(event.alarmOffsets - offset, event.id)
        recordSmartArmingChoice(event, (event.alarmOffsets - offset).isNotEmpty())
    }

    /** The bell menu. Turning all on with "No alarm" as default uses 10 minutes, as iOS asks. */
    fun setAllArmed(on: Boolean) = change {
        val now = Instant.now()
        // Declined meetings stay off, as on iOS, unless Settings says they ring.
        val events = _state.value.events.filter { !on || !it.isDeclined || prefs.ringDeclinedEvents }
        events.filter { it.isUpcoming(now) && it.alarmEnabled != on }.forEach { event ->
            if (on) {
                prefs.resumeAlarms(event.id)
                if (event.isDeclined) prefs.markArmedByHandWhileDeclined(event.id)
            } else {
                prefs.pauseAlarms(event.id, event.seriesId)
            }
        }
    }

    fun testAlarm() {
        viewModelScope.launch {
            val error = withContext(Dispatchers.IO) {
                scheduler.testRing().also {
                    ActivityLog.record(repository.store, if (it == null) ActivityLog.Kind.TEST else ActivityLog.Kind.FAIL, it ?: "scheduled · rings in ${AlarmScheduler.TEST_RING_SECONDS}s")
                }
            }
            _state.value = _state.value.copy(
                testAlarmMessage = error ?: "Test alarm scheduled. It should ring in about ${AlarmScheduler.TEST_RING_SECONDS} seconds.",
            )
            refresh()
        }
    }

    fun dismissTestAlarmMessage() {
        _state.value = _state.value.copy(testAlarmMessage = null)
    }

    fun setDefaultOffset(offset: AlarmOffset) {
        viewModelScope.launch {
            val offer = withContext(Dispatchers.IO) {
                prefs.defaultOffset = offset
                val events = _state.value.events.map { it.copy(alarmOffsets = prefs.effectiveAlarmOffsets(it.id, it.isDeclined, it.seriesId)) }
                DefaultAlarmChange.offer(events, offset, Instant.now())
            }
            _state.value = _state.value.copy(pendingAlignment = offer)
            reload(reportAlarmChanges = false)
        }
    }

    /** "Change N events": every upcoming armed event gets the new default as its only alarm. */
    fun applyDefaultToArmedEvents() {
        val offer = _state.value.pendingAlignment ?: return
        _state.value = _state.value.copy(pendingAlignment = null)
        val ids = DefaultAlarmChange.eventIdsToAlign(_state.value.events, offer.offset, Instant.now())
        change { ids.forEach { prefs.setAlarmOffsets(listOf(offer.offset), it) } }
    }

    fun dismissFailures() {
        _state.value = _state.value.copy(failures = emptyList())
    }

    fun dismissDefaultAlignment() {
        _state.value = _state.value.copy(pendingAlignment = null)
    }

    fun setVibrateDuringDnd(on: Boolean) = change { prefs.vibrateDuringDnd = on }

    fun setUseCalendarColor(on: Boolean) = change { prefs.useCalendarColor = on }

    fun markTipDone(tip: Tip) {
        if (tip.key in _state.value.tipsDone) return
        prefs.tipsDone = prefs.tipsDone + tip.key
        _state.value = _state.value.copy(tipsDone = prefs.tipsDone)
    }

    /** Settings → Show tips again. */
    fun replayTips() {
        prefs.tipsDone = emptySet()
        _state.value = _state.value.copy(tipsDone = emptySet())
    }

    fun shareLogText(header: List<String>): String = ActivityLog.exportText(header, _state.value.log, java.time.ZoneId.systemDefault())

    fun setSnooze(snooze: SnoozeDuration) = change { prefs.snooze = snooze }
    fun setReRing(option: ReRing.Option) = change { prefs.reRing = option }
    fun setRingDeclined(ring: Boolean) = change { prefs.ringDeclinedEvents = ring }
    fun setCountdownLead(lead: CountdownLead) = change { prefs.countdownLead = lead }

    /** Settings → Alarms → Pause all alarms, until local midnight starting [resumeDay]. */
    fun pauseAlarms(resumeDay: LocalDate) = change {
        val zone = ZoneId.systemDefault()
        val now = Instant.now()
        val until = AlarmPause.end(resumeDay, zone)
        if (!AlarmPause.isPaused(until, now)) {
            clearPause(now)
            return@change
        }
        prefs.pausedUntil = until
        ActivityLog.record(repository.store, ActivityLog.Kind.PAUSE, AlarmPause.pausedLogText(until, zone), now)
    }

    fun resumeAlarms() = change { clearPause(Instant.now()) }

    private fun clearPause(now: Instant) {
        val wasPaused = AlarmPause.isPaused(prefs.pausedUntil, now)
        prefs.pausedUntil = null
        if (wasPaused) ActivityLog.record(repository.store, ActivityLog.Kind.PAUSE, AlarmPause.RESUMED_LOG_TEXT, now)
    }
    fun setVibrate(vibrate: Boolean) = change { prefs.vibrateInsteadOfRinging = vibrate }

    /** The sound is read when an alarm rings, so nothing is rescheduled. */
    fun setAlarmSound(sound: AlarmSound) = change { prefs.alarmSound = sound }

    /** A tone from the phone's picker; a null pick (Silent) keeps the current sound. */
    fun setPickedAlarmSound(uri: String) = change {
        prefs.alarmSoundUri = uri
        prefs.alarmSound = AlarmSound.PHONE
    }
    fun setNotifyAlarmChanges(on: Boolean) {
        prefs.notifyAlarmChanges = on
        _state.value = _state.value.copy(notifyAlarmChanges = on)
    }

    fun setAccent(accent: CalarmAccent) {
        prefs.accent = accent.key
        _state.value = _state.value.copy(accent = accent)
    }

    fun setAppearance(appearance: CalarmAppearance) {
        prefs.appearance = appearance.key
        _state.value = _state.value.copy(appearance = appearance)
    }

    fun setCalendarsEnabled(calendars: List<CalendarInfo>, enabled: Boolean) = change {
        val hidden = calendars.filter { it.isHidden }.map { it.id }.toSet()
        prefs.calendarSelection = prefs.calendarSelection.turning(calendars.map { it.id }, enabled, hidden)
    }

    private fun change(block: () -> Unit) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { block() }
            reload(reportAlarmChanges = false)
        }
    }
}

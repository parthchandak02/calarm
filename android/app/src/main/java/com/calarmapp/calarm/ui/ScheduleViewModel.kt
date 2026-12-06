package com.calarmapp.calarm.ui

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.calarmapp.calarm.alarm.AlarmScheduler
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.CountdownLead
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.SnoozeDuration
import com.calarmapp.calarm.data.CalendarInfo
import com.calarmapp.calarm.data.ScheduleRepository
import com.calarmapp.calarm.ui.theme.CalarmAccent
import com.calarmapp.calarm.ui.theme.CalarmAppearance
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant

data class ScheduleUiState(
    val events: List<ScheduleEvent> = emptyList(),
    val tooSoon: Set<String> = emptySet(),
    val calendars: List<CalendarInfo> = emptyList(),
    val upcomingCounts: Map<String, Int> = emptyMap(),
    val disabledCalendars: Set<String> = emptySet(),
    val defaultOffset: AlarmOffset = AlarmOffset.NO_ALARM,
    val snooze: SnoozeDuration = SnoozeDuration.FIVE,
    val ringDeclined: Boolean = false,
    val countdownLead: CountdownLead = CountdownLead.DEFAULT,
    val vibrate: Boolean = false,
    val accent: CalarmAccent = CalarmAccent.AMBER,
    val appearance: CalarmAppearance = CalarmAppearance.DARK,
    val scheduledCount: Int = 0,
    val lastSync: Instant? = null,
    val loading: Boolean = false,
    val loaded: Boolean = false,
)

class ScheduleViewModel(app: Application) : AndroidViewModel(app) {
    private val repository = ScheduleRepository(app)
    private val prefs = repository.preferences
    private val scheduler = AlarmScheduler(app)
    private val _state = MutableStateFlow(
        ScheduleUiState(accent = CalarmAccent.from(prefs.accent), appearance = CalarmAppearance.from(prefs.appearance)),
    )
    val state: StateFlow<ScheduleUiState> = _state.asStateFlow()

    fun refresh() {
        _state.value = _state.value.copy(loading = true)
        viewModelScope.launch {
            val now = Instant.now()
            val snapshot = withContext(Dispatchers.IO) { repository.sync(now) }
            val calendars = withContext(Dispatchers.IO) { repository.calendars.calendars() }
            val all = withContext(Dispatchers.IO) { repository.calendars.upcoming(now, AlarmOffset.recommendedFetchDays, emptySet()) }
            _state.value = ScheduleUiState(
                events = snapshot.events,
                tooSoon = snapshot.plan.tooSoon.map { it.occurrenceId }.toSet(),
                calendars = calendars,
                upcomingCounts = all.filter { it.start >= now }.groupingBy { it.calendarId }.eachCount(),
                disabledCalendars = prefs.disabledCalendarIds,
                defaultOffset = prefs.defaultOffset,
                snooze = prefs.snooze,
                ringDeclined = prefs.ringDeclinedEvents,
                countdownLead = prefs.countdownLead,
                vibrate = prefs.vibrateInsteadOfRinging,
                accent = CalarmAccent.from(prefs.accent),
                appearance = CalarmAppearance.from(prefs.appearance),
                scheduledCount = snapshot.scheduled,
                lastSync = now,
                loading = false,
                loaded = true,
            )
        }
    }

    fun toggleArmed(event: ScheduleEvent) = change { prefs.toggleArmed(event.id, event.isDeclined) }

    fun addOffset(event: ScheduleEvent, offset: AlarmOffset) = change {
        prefs.setAlarmOffsets(event.alarmOffsets + offset, event.id)
        if (event.isDeclined) prefs.markArmedByHandWhileDeclined(event.id)
    }

    fun removeOffset(event: ScheduleEvent, offset: AlarmOffset) = change { prefs.setAlarmOffsets(event.alarmOffsets - offset, event.id) }

    /** The bell menu. Turning all on with "No alarm" as default uses 10 minutes, as iOS asks. */
    fun setAllArmed(on: Boolean) = change {
        val now = Instant.now()
        _state.value.events.filter { it.isUpcoming(now) && it.alarmEnabled != on }.forEach { event ->
            if (on) {
                prefs.resumeAlarms(event.id)
                if (event.isDeclined) prefs.markArmedByHandWhileDeclined(event.id)
            } else {
                prefs.pauseAlarms(event.id)
            }
        }
    }

    fun testAlarm() {
        viewModelScope.launch(Dispatchers.IO) { scheduler.testRing() }
    }

    fun setDefaultOffset(offset: AlarmOffset) = change { prefs.defaultOffset = offset }
    fun setSnooze(snooze: SnoozeDuration) = change { prefs.snooze = snooze }
    fun setRingDeclined(ring: Boolean) = change { prefs.ringDeclinedEvents = ring }
    fun setCountdownLead(lead: CountdownLead) = change { prefs.countdownLead = lead }
    fun setVibrate(vibrate: Boolean) = change { prefs.vibrateInsteadOfRinging = vibrate }

    fun setAccent(accent: CalarmAccent) {
        prefs.accent = accent.key
        _state.value = _state.value.copy(accent = accent)
    }

    fun setAppearance(appearance: CalarmAppearance) {
        prefs.appearance = appearance.key
        _state.value = _state.value.copy(appearance = appearance)
    }

    fun setCalendarEnabled(id: String, enabled: Boolean) = change {
        prefs.disabledCalendarIds = if (enabled) prefs.disabledCalendarIds - id else prefs.disabledCalendarIds + id
    }

    fun setCalendarsEnabled(ids: List<String>, enabled: Boolean) = change {
        prefs.disabledCalendarIds = if (enabled) prefs.disabledCalendarIds - ids.toSet() else prefs.disabledCalendarIds + ids
    }

    private fun change(block: () -> Unit) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { block() }
            refresh()
        }
    }
}

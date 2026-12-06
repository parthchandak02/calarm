package com.calarmapp.calarm.ui

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.CountdownLead
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.SnoozeDuration
import com.calarmapp.calarm.data.CalendarInfo
import com.calarmapp.calarm.data.ScheduleRepository
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class ScheduleUiState(
    val events: List<ScheduleEvent> = emptyList(),
    val tooSoon: Set<String> = emptySet(),
    val calendars: List<CalendarInfo> = emptyList(),
    val disabledCalendars: Set<String> = emptySet(),
    val defaultOffset: AlarmOffset = AlarmOffset.NO_ALARM,
    val snooze: SnoozeDuration = SnoozeDuration.FIVE,
    val ringDeclined: Boolean = false,
    val countdownLead: CountdownLead = CountdownLead.DEFAULT,
    val scheduledCount: Int = 0,
    val loaded: Boolean = false,
)

class ScheduleViewModel(app: Application) : AndroidViewModel(app) {
    private val repository = ScheduleRepository(app)
    private val prefs = repository.preferences
    private val _state = MutableStateFlow(ScheduleUiState())
    val state: StateFlow<ScheduleUiState> = _state.asStateFlow()

    fun refresh() {
        viewModelScope.launch {
            val snapshot = withContext(Dispatchers.IO) { repository.sync() }
            val calendars = withContext(Dispatchers.IO) { repository.calendars.calendars() }
            _state.value = ScheduleUiState(
                events = snapshot.events,
                tooSoon = snapshot.plan.tooSoon.map { it.occurrenceId }.toSet(),
                calendars = calendars,
                disabledCalendars = prefs.disabledCalendarIds,
                defaultOffset = prefs.defaultOffset,
                snooze = prefs.snooze,
                ringDeclined = prefs.ringDeclinedEvents,
                countdownLead = prefs.countdownLead,
                scheduledCount = snapshot.scheduled,
                loaded = true,
            )
        }
    }

    fun toggleArmed(event: ScheduleEvent) = change { prefs.toggleArmed(event.id, event.isDeclined) }

    fun toggleOffset(event: ScheduleEvent, offset: AlarmOffset) = change {
        if (offset in event.alarmOffsets) {
            prefs.setAlarmOffsets(event.alarmOffsets - offset, event.id)
        } else {
            prefs.setAlarmOffsets(event.alarmOffsets + offset, event.id)
            if (event.isDeclined) prefs.markArmedByHandWhileDeclined(event.id)
        }
    }

    fun setDefaultOffset(offset: AlarmOffset) = change { prefs.defaultOffset = offset }
    fun setSnooze(snooze: SnoozeDuration) = change { prefs.snooze = snooze }
    fun setCountdownLead(lead: CountdownLead) = change { prefs.countdownLead = lead }
    fun setRingDeclined(ring: Boolean) = change { prefs.ringDeclinedEvents = ring }

    fun setCalendarEnabled(id: String, enabled: Boolean) = change {
        prefs.disabledCalendarIds = if (enabled) prefs.disabledCalendarIds - id else prefs.disabledCalendarIds + id
    }

    fun setAllCalendarsEnabled(enabled: Boolean) = change {
        prefs.disabledCalendarIds = if (enabled) emptySet() else _state.value.calendars.map { it.id }.toSet()
    }

    private fun change(block: () -> Unit) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { block() }
            refresh()
        }
    }
}

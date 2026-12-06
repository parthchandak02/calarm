package com.calarmapp.calarm.core

enum class CalendarBulkAction(val title: String, val enables: Boolean) {
    TURN_ALL_ON("Turn all on", true),
    TURN_ALL_OFF("Turn all off", false),
}

object CalendarSelectionPolicy {
    /** Any calendar off offers "Turn all on" first: restoring coverage is the safer default. */
    fun bulkAction(enabledStates: List<Boolean>): CalendarBulkAction? = when {
        enabledStates.isEmpty() -> null
        enabledStates.all { it } -> CalendarBulkAction.TURN_ALL_OFF
        else -> CalendarBulkAction.TURN_ALL_ON
    }

    /** Deny-list semantics: only calendars known now are switched off, so one added later still shows. */
    fun disabledIds(allCalendarIds: List<String>, enabled: Boolean): Set<String> =
        if (enabled) emptySet() else allCalendarIds.toSet()
}

package com.calarmapp.calarm.core

/**
 * Which calendars ring. One that shows in the phone's calendar app is on unless switched off, so
 * a calendar added later rings. One hidden there is off until switched on here: people hide
 * calendars they do not want to hear from, such as a colleague's, but it is listed, or its
 * meetings would be missing without a word.
 */
data class CalendarSelection(val disabled: Set<String> = emptySet(), val hiddenOn: Set<String> = emptySet()) {
    fun isOn(id: String, hidden: Boolean): Boolean = id !in disabled && (!hidden || id in hiddenOn)

    fun turning(ids: Collection<String>, on: Boolean, hidden: Set<String>): CalendarSelection =
        if (on) CalendarSelection(disabled - ids.toSet(), hiddenOn + ids.filter { it in hidden })
        else CalendarSelection(disabled + ids, hiddenOn - ids.toSet())
}

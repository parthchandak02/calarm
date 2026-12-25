package com.calarmapp.calarm.core

/** Pure rules for combining events from several calendars into one schedule. */
object SourcePolicy {
    /**
     * The same meeting often reaches the phone through two accounts with two different event
     * IDs. Without this pass it would become two rows and two independent alarms. Start times
     * compare at minute resolution because sources disagree by sub-second amounts. A copy that
     * was declined gives way to one that was not: declined on one account, it is still on.
     */
    fun dedupe(events: List<ScheduleEvent>): List<ScheduleEvent> {
        val kept = LinkedHashMap<String, ScheduleEvent>()
        for (event in events.sortedBy { it.start }) {
            val key = collisionKey(event)
            val existing = kept[key]
            if (existing == null || (existing.isDeclined && !event.isDeclined)) kept[key] = event
        }
        return kept.values.toList()
    }

    /**
     * Drops busy-only placeholders that start in the same minute as a titled event. A busy
     * block that would ring stays unless its titled twin rings too, so the list never hides
     * the one event responsible for an alarm.
     */
    fun hidingBusyTwins(events: List<ScheduleEvent>): List<ScheduleEvent> {
        val titled = events.filter { !it.isBusyOnly }
        val titledMinutes = titled.map(::startMinute).toSet()
        val ringingTitledMinutes = titled.filter { it.alarmEnabled }.map(::startMinute).toSet()
        return events.filter { event ->
            if (!event.isBusyOnly) return@filter true
            val minute = startMinute(event)
            val hideable = if (event.alarmEnabled) minute in ringingTitledMinutes else minute in titledMinutes
            !hideable
        }
    }

    fun collisionKey(event: ScheduleEvent): String {
        val title = event.title.lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
        return "${startMinute(event)}|$title"
    }

    private fun startMinute(event: ScheduleEvent): Long = Math.floorDiv(event.start.epochSecond, 60L)
}

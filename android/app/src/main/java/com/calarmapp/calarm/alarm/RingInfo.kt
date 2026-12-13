package com.calarmapp.calarm.alarm

import android.content.Intent
import com.calarmapp.calarm.core.BootPlan
import java.time.Instant

/**
 * Everything one ring carries from AlarmManager to the ringing screen and its buttons: what to
 * show, which journal key to answer, and which event a tap opens.
 */
data class RingInfo(
    val key: String,
    val title: String,
    val eventStart: Instant,
    val fireTime: Instant,
    val eventId: String? = null,
    val occurrenceIds: List<String> = emptyList(),
    val calendarColor: Int? = null,
) {
    fun writeTo(intent: Intent): Intent = intent
        .putExtra(EXTRA_KEY, key)
        .putExtra(EXTRA_TITLE, title)
        .putExtra(EXTRA_EVENT_START, eventStart.toEpochMilli())
        .putExtra(EXTRA_FIRE_TIME, fireTime.toEpochMilli())
        .putExtra(EXTRA_EVENT_ID, eventId)
        .putExtra(EXTRA_OCCURRENCES, occurrenceIds.toTypedArray())
        .putExtra(EXTRA_CALENDAR_COLOR, calendarColor ?: 0)
        .putExtra(EXTRA_HAS_COLOR, calendarColor != null)

    /** The calendar colour is left out: before unlock the setting that uses it cannot be read. */
    fun toBootRing() = BootPlan.Ring(key, title, eventStart, fireTime, eventId, occurrenceIds)

    companion object {
        const val EXTRA_KEY = "ringKey"
        const val EXTRA_TITLE = "title"
        const val EXTRA_EVENT_START = "eventStart"
        const val EXTRA_FIRE_TIME = "fireTime"
        const val EXTRA_EVENT_ID = "eventId"
        const val EXTRA_OCCURRENCES = "occurrenceIds"
        const val EXTRA_CALENDAR_COLOR = "calendarColor"
        const val EXTRA_HAS_COLOR = "hasCalendarColor"

        fun fromBoot(ring: BootPlan.Ring) = RingInfo(ring.key, ring.title, ring.eventStart, ring.fireTime, ring.eventId, ring.occurrenceIds)

        fun from(intent: Intent?): RingInfo = RingInfo(
            key = intent?.getStringExtra(EXTRA_KEY) ?: intent?.data?.lastPathSegment.orEmpty(),
            title = intent?.getStringExtra(EXTRA_TITLE).orEmpty().ifEmpty { "Calendar alarm" },
            eventStart = Instant.ofEpochMilli(intent?.getLongExtra(EXTRA_EVENT_START, 0L) ?: 0L),
            fireTime = Instant.ofEpochMilli(intent?.getLongExtra(EXTRA_FIRE_TIME, 0L) ?: 0L),
            eventId = intent?.getStringExtra(EXTRA_EVENT_ID),
            occurrenceIds = intent?.getStringArrayExtra(EXTRA_OCCURRENCES)?.toList().orEmpty(),
            calendarColor = if (intent?.getBooleanExtra(EXTRA_HAS_COLOR, false) == true) intent.getIntExtra(EXTRA_CALENDAR_COLOR, 0) else null,
        )
    }
}

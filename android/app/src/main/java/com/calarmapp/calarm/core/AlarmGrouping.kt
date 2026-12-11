package com.calarmapp.calarm.core

import java.time.Instant

/**
 * Alarms that fire in the same minute ring once. The same meeting often arrives through several
 * calendars under different titles, which no title match can pair up; one ring per minute makes
 * that harmless without hiding any event.
 */
object AlarmGrouping {
    data class Member(
        val occurrenceId: String,
        val offset: AlarmOffset,
        val fireTime: Instant,
        val title: String,
        val start: Instant,
        val isBusyOnly: Boolean = false,
        val calendarColor: Int? = null,
    ) {
        val key: String get() = "$occurrenceId|${offset.rawValue}"
    }

    data class Group(val primary: Member, val members: List<Member>, val fireTime: Instant, val title: String)

    private val leads = compareBy<Member>({ it.isBusyOnly }, { it.start }, { it.occurrenceId }, { it.offset.rawValue })

    fun groups(members: List<Member>): List<Group> =
        members.groupBy { Math.floorDiv(it.fireTime.epochSecond, 60L) }
            .values
            .map { bucket ->
                val ordered = bucket.sortedWith(leads)
                Group(
                    primary = ordered.first(),
                    members = ordered,
                    fireTime = bucket.minOf { it.fireTime },
                    title = title(ordered),
                )
            }
            .sortedBy { it.fireTime }

    fun title(ordered: List<Member>): String {
        val first = ordered.firstOrNull() ?: return ""
        val others = ordered.map { it.occurrenceId }.toSet().minus(first.occurrenceId).size
        return if (others == 0) first.title else "${first.title} + $others more"
    }
}

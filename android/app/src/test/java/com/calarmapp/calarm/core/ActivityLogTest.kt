package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.ZoneOffset
import java.util.Locale

/** Mirrors iOS `ActivityLogTests`. */
class ActivityLogTest {
    private fun entry(minutesAgo: Long, kind: ActivityLog.Kind = ActivityLog.Kind.SYNC, text: String = "12 events") =
        ActivityLog.Entry(NOW.minusSeconds(minutesAgo * 60).toEpochMilli(), kind, text)

    @Test fun repeatWithinWindowReplacesNewestEntry() {
        val result = ActivityLog.appending(entry(0), listOf(entry(5)))
        assertEquals(listOf(entry(0)), result)
    }

    @Test fun differentTextStacks() {
        assertEquals(2, ActivityLog.appending(entry(0, text = "13 events"), listOf(entry(5))).size)
    }

    @Test fun entriesOlderThanSevenDaysArePruned() {
        val result = ActivityLog.appending(entry(0, ActivityLog.Kind.RANG, "Standup"), listOf(entry(8 * 24 * 60), entry(60)))
        assertEquals(listOf(entry(60), entry(0, ActivityLog.Kind.RANG, "Standup")), result)
    }

    @Test fun daysAreNewestFirstAndGrouped() {
        val entries = listOf(entry(26 * 60, text = "a"), entry(60, text = "b"), entry(10, ActivityLog.Kind.RANG, "c"))
        val days = ActivityLog.days(entries, NOW, ZoneOffset.UTC, Locale.US)
        assertEquals(listOf("Today", "Yesterday"), days.map { it.title })
        assertEquals(listOf("c", "b"), days[0].entries.map { it.text })
    }

    @Test fun exportListsHeaderThenEntriesOldestFirst() {
        val text = ActivityLog.exportText(listOf("CALarm"), listOf(entry(0, ActivityLog.Kind.RANG, "Standup"), entry(60)), ZoneOffset.UTC)
        assertEquals("CALarm\n\n2026-12-06 15:00:00 +00:00  SYNC  12 events\n2026-12-06 16:00:00 +00:00  RANG  Standup\n", text)
    }

    @Test fun recordPersists() {
        val store = InMemoryStore()
        ActivityLog.record(store, ActivityLog.Kind.TEST, "scheduled", NOW)
        assertEquals(listOf(ActivityLog.Entry(NOW.toEpochMilli(), ActivityLog.Kind.TEST, "scheduled")), ActivityLog.load(store))
    }
}

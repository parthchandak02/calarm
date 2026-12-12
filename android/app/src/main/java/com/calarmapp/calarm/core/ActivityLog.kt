package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

/**
 * What CALarm did, in words, for Settings → Status (iOS `ActivityLog`): synced, rescheduled,
 * rang, snoozed, dismissed, Do Not Disturb, pauses, failures. On this phone only, kept for seven days.
 */
object ActivityLog {
    enum class Kind { RESCHED, SYNC, RANG, SNOOZED, DISMISSED, FOCUS, TEST, PAUSE, SMART, FAIL;
        val label: String get() = name
    }

    @Serializable
    data class Entry(val epochMillis: Long, val kind: Kind, val text: String) {
        val time: Instant get() = Instant.ofEpochMilli(epochMillis)
    }

    val retention: Duration = Duration.ofDays(7)
    const val ENTRY_LIMIT = 300
    /** A repeat of the newest entry this soon replaces it, so a sync on every resume does not bury the rest. */
    val collapseWindow: Duration = Duration.ofMinutes(10)

    private const val KEY = "activityLog"
    private val json = Json { ignoreUnknownKeys = true }
    private val serializer = ListSerializer(Entry.serializer())

    fun appending(entry: Entry, entries: List<Entry>): List<Entry> {
        val result = entries.filter { entry.epochMillis - it.epochMillis < retention.toMillis() }.toMutableList()
        val last = result.lastOrNull()
        if (last != null && last.kind == entry.kind && last.text == entry.text && entry.epochMillis - last.epochMillis < collapseWindow.toMillis()) {
            result.removeAt(result.lastIndex)
        }
        result += entry
        return if (result.size > ENTRY_LIMIT) result.takeLast(ENTRY_LIMIT) else result
    }

    data class Day(val title: String, val entries: List<Entry>)

    /** Newest first, grouped under TODAY, YESTERDAY, or a date. */
    fun days(entries: List<Entry>, now: Instant, zone: ZoneId, locale: Locale = Locale.getDefault()): List<Day> {
        val today = now.atZone(zone).toLocalDate()
        val days = mutableListOf<Day>()
        entries.filter { now.toEpochMilli() - it.epochMillis < retention.toMillis() }
            .sortedByDescending { it.epochMillis }
            .forEach { entry ->
                val date = entry.time.atZone(zone).toLocalDate()
                val title = when (date) {
                    today -> "Today"
                    today.minusDays(1) -> "Yesterday"
                    else -> "${date.dayOfWeek.getDisplayName(TextStyle.SHORT, locale)} ${date.dayOfMonth} ${date.month.getDisplayName(TextStyle.SHORT, locale)}"
                }
                if (days.lastOrNull()?.title == title) {
                    days[days.lastIndex] = Day(title, days.last().entries + entry)
                } else {
                    days += Day(title, listOf(entry))
                }
            }
        return days
    }

    /** Plain text for Share log: header lines, then every entry oldest first with a full timestamp. */
    fun exportText(header: List<String>, entries: List<Entry>, zone: ZoneId): String {
        val format = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss xxx", Locale.US).withZone(zone)
        val lines = entries.sortedBy { it.epochMillis }.map { "${format.format(it.time)}  ${it.kind.label}  ${it.text}" }
        return (header + "" + lines).joinToString("\n") + "\n"
    }

    fun load(store: KeyValueStore): List<Entry> =
        store.getString(KEY)?.let { runCatching { json.decodeFromString(serializer, it) }.getOrNull() } ?: emptyList()

    @Synchronized
    fun record(store: KeyValueStore, kind: Kind, text: String, now: Instant = Instant.now()) {
        store.putString(KEY, json.encodeToString(serializer, appending(Entry(now.toEpochMilli(), kind, text), load(store))))
    }
}

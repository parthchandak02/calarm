package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import java.time.Duration
import java.time.Instant

/**
 * What each ring was asked to do and what it did, so a missed alarm can be named (iOS
 * `AlarmJournal`). A ring that never fired, or rang out unanswered, reads `missed` on its row
 * and in Settings → Status.
 */
object AlarmJournal {
    enum class Kind { SCHEDULED, RANG, STOPPED, SNOOZED, CANCELLED, TIMED_OUT }

    @Serializable
    data class Entry(
        val kind: Kind,
        val key: String,
        val atMillis: Long,
        val fireMillis: Long? = null,
        val title: String = "",
        val occurrenceIds: List<String> = emptyList(),
    )

    data class Missed(val key: String, val title: String, val fireTime: Instant, val occurrenceIds: List<String>)

    /** A stop or ring this far before the intended time belongs to an earlier arming. */
    val observationLookback: Duration = Duration.ofMinutes(2)
    val grace: Duration = Duration.ofMinutes(5)
    val window: Duration = Duration.ofHours(24)
    private val keep: Duration = Duration.ofHours(48)
    private const val ENTRY_LIMIT = 500
    private const val KEY = "alarmJournal"
    private val json = Json { ignoreUnknownKeys = true }
    private val serializer = ListSerializer(Entry.serializer())

    fun appending(new: List<Entry>, entries: List<Entry>, now: Instant): List<Entry> {
        // An alarm armed days ahead is still needed at its ring time, to notice it was missed.
        val kept = (entries + new).filter { now.toEpochMilli() - maxOf(it.atMillis, it.fireMillis ?: 0) < keep.toMillis() }
        return if (kept.size > ENTRY_LIMIT) kept.takeLast(ENTRY_LIMIT) else kept
    }

    fun missed(entries: List<Entry>, now: Instant): List<Missed> =
        entries.groupBy { it.key }.mapNotNull { (key, group) ->
            val sorted = group.sortedBy { it.atMillis }
            val armed = sorted.lastOrNull { it.kind == Kind.SCHEDULED && it.fireMillis != null } ?: return@mapNotNull null
            val fire = armed.fireMillis!!
            val age = now.toEpochMilli() - fire
            if (age < grace.toMillis() || age > window.toMillis()) return@mapNotNull null
            // Only a cancel before the ring withdraws it: cleanup after the ring must not erase a miss.
            if (sorted.any { it.kind == Kind.CANCELLED && it.atMillis > armed.atMillis && it.atMillis < fire }) return@mapNotNull null
            val seen = sorted.filter { it.kind != Kind.SCHEDULED && it.kind != Kind.CANCELLED && it.atMillis >= fire - observationLookback.toMillis() }
            val answered = seen.any { it.kind == Kind.STOPPED || it.kind == Kind.SNOOZED }
            val unanswered = seen.isEmpty() || seen.any { it.kind == Kind.TIMED_OUT }
            if (answered || !unanswered) null else Missed(key, armed.title, Instant.ofEpochMilli(fire), armed.occurrenceIds)
        }.sortedBy { it.fireTime }

    fun load(store: KeyValueStore): List<Entry> =
        store.getString(KEY)?.let { runCatching { json.decodeFromString(serializer, it) }.getOrNull() } ?: emptyList()

    @Synchronized
    fun record(store: KeyValueStore, new: List<Entry>, now: Instant = Instant.now()) {
        if (new.isEmpty()) return
        store.putString(KEY, json.encodeToString(serializer, appending(new, load(store), now)))
    }
}

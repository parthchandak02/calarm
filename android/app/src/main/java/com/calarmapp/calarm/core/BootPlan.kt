package com.calarmapp.calarm.core

import java.time.Instant

/**
 * The rings to re-arm after a reboot, before the user unlocks. BOOT_COMPLETED only arrives
 * after the first unlock, so a phone that restarts overnight would ring nothing in the
 * morning. A copy of the plan lives in device-protected storage, which is readable while the
 * phone is still locked, in a plain line format so the JVM tests need no JSON library.
 *
 * One ring per line; fields separated by tabs: key, title, event start millis, fire millis,
 * event ID (empty for none), then each occurrence ID. Backslash, tab, CR and LF are escaped.
 */
object BootPlan {
    data class Ring(
        val key: String,
        val title: String,
        val eventStart: Instant,
        val fireTime: Instant,
        val eventId: String? = null,
        val occurrenceIds: List<String> = emptyList(),
    )

    private const val FIXED_FIELDS = 5
    const val SNOOZE_PREFIX = "snooze|"
    const val TEST_PREFIX = "test|"
    const val RERING_PREFIX = "rering|"

    fun encode(rings: List<Ring>): String = rings.joinToString("\n") { ring ->
        (listOf(ring.key, ring.title, ring.eventStart.toEpochMilli().toString(), ring.fireTime.toEpochMilli().toString(), ring.eventId.orEmpty()) + ring.occurrenceIds)
            .joinToString("\t", transform = ::escape)
    }

    /** A damaged line is skipped, not fatal: the rest of the plan must still ring. */
    fun decode(text: String?): List<Ring> {
        if (text.isNullOrEmpty()) return emptyList()
        return text.split('\n').mapNotNull { line ->
            val fields = fields(line)
            if (fields.size < FIXED_FIELDS) return@mapNotNull null
            val start = fields[2].toLongOrNull() ?: return@mapNotNull null
            val fire = fields[3].toLongOrNull() ?: return@mapNotNull null
            Ring(
                key = fields[0],
                title = fields[1],
                eventStart = Instant.ofEpochMilli(start),
                fireTime = Instant.ofEpochMilli(fire),
                eventId = fields[4].ifEmpty { null },
                occurrenceIds = fields.drop(FIXED_FIELDS),
            )
        }
    }

    /** What is still to ring: anything due at or before [now] has rung or been missed already. */
    fun upcoming(rings: List<Ring>, now: Instant): List<Ring> = rings.filter { it.fireTime.isAfter(now) }

    /** A snooze or test ring joins the saved plan, replacing any ring with the same key. */
    fun adding(ring: Ring, rings: List<Ring>, now: Instant): List<Ring> =
        upcoming(rings.filter { it.key != ring.key }, now) + ring

    /**
     * A new calendar plan replaces the saved one, but snoozes, test rings and re-rings are not
     * part of the calendar plan, so any still to come are kept. So are [held]
     * rings, due within seconds and already with the OS: the restart guard must still see them.
     */
    fun replacingPlan(planned: List<Ring>, saved: List<Ring>, now: Instant, held: Set<String> = emptySet()): List<Ring> {
        val keys = planned.map { it.key }.toSet()
        val extras = upcoming(saved, now).filter { isExtra(it.key) && it.key !in keys }
        return saved.filter { it.key in held && it.key !in keys } + extras + planned
    }

    private fun isExtra(key: String): Boolean =
        key.startsWith(SNOOZE_PREFIX) || key.startsWith(TEST_PREFIX) || key.startsWith(RERING_PREFIX)

    private fun escape(value: String): String = buildString {
        for (ch in value) {
            when (ch) {
                '\\' -> append("\\\\")
                '\t' -> append("\\t")
                '\n' -> append("\\n")
                '\r' -> append("\\r")
                else -> append(ch)
            }
        }
    }

    private fun fields(line: String): List<String> {
        val fields = mutableListOf<String>()
        val current = StringBuilder()
        var i = 0
        while (i < line.length) {
            val ch = line[i]
            when {
                ch == '\\' && i + 1 < line.length -> {
                    current.append(
                        when (val next = line[i + 1]) {
                            't' -> '\t'
                            'n' -> '\n'
                            'r' -> '\r'
                            else -> next
                        },
                    )
                    i++
                }
                ch == '\t' -> {
                    fields += current.toString()
                    current.clear()
                }
                else -> current.append(ch)
            }
            i++
        }
        fields += current.toString()
        return fields
    }
}

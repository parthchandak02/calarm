package com.calarmapp.calarm.core

import java.time.Instant

/** Stable identity for one occurrence: recurring instances of a series are distinct. */
data class OccurrenceId(val eventId: String, val startEpochSeconds: Long) {
    val rawValue: String get() = "${eventId}_$startEpochSeconds"
    val start: Instant get() = Instant.ofEpochSecond(startEpochSeconds)

    companion object {
        fun of(eventId: String, start: Instant) = OccurrenceId(eventId, start.epochSecond)

        fun parse(raw: String): OccurrenceId? {
            val separator = raw.lastIndexOf('_')
            if (separator <= 0) return null
            val seconds = raw.substring(separator + 1).toDoubleOrNull() ?: return null
            return OccurrenceId(raw.substring(0, separator), seconds.toLong())
        }
    }
}

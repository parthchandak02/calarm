package com.calarmapp.calarm.core

import java.time.Instant

/** How long before a ring its countdown notification appears: Android's take on the Live Activity. */
enum class CountdownLead(val minutes: Int, val title: String) {
    ALWAYS(0, "Always"),
    TEN(10, "10 minutes before"),
    FIVE(5, "5 minutes before"),
    TWO(2, "2 minutes before"),
    OFF(-1, "Off");

    companion object {
        val DEFAULT = FIVE
        fun fromMinutes(minutes: Int): CountdownLead = entries.firstOrNull { it.minutes == minutes } ?: DEFAULT
    }
}

object CountdownWindow {
    /**
     * When each ring's countdown card should appear, in the same order as `fireTimes` (sorted).
     * A window never starts before the previous ring, so two cards never overlap; `null` means
     * no card. A start at or before `now` means show it now.
     */
    fun starts(fireTimes: List<Instant>, lead: CountdownLead, now: Instant): List<Instant?> =
        fireTimes.mapIndexed { index, fire ->
            val previous = fireTimes.getOrNull(index - 1)
            val start = when (lead) {
                CountdownLead.OFF -> null
                CountdownLead.ALWAYS -> previous ?: now
                else -> fire.minusSeconds(lead.minutes * 60L).let { if (previous != null && it.isBefore(previous)) previous else it }
            }
            start?.takeIf { it.isBefore(fire) }?.let { if (it.isBefore(now)) now else it }
        }
}

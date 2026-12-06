package com.calarmapp.calarm.core

/**
 * Declined meetings ring only when the user asks: the setting for all of them, or arming one
 * by hand. The owner's call (2026-12-02), deliberately not fail-open.
 */
object DeclinedEventPolicy {
    fun offsets(
        offsets: List<AlarmOffset>,
        isDeclined: Boolean,
        ringDeclinedEvents: Boolean,
        armedByHand: Boolean,
    ): List<AlarmOffset> = if (isDeclined && !ringDeclinedEvents && !armedByHand) emptyList() else offsets
}

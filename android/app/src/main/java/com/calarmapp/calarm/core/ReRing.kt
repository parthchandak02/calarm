package com.calarmapp.calarm.core

import java.time.Duration
import java.time.Instant

/**
 * Settings → Alarms → Ring again if unanswered (iOS `ReRingPolicy`). A ring nobody stops or
 * snoozes rings once more, [Option.minutes] after it rang out. A missed meeting is this app's
 * worst outcome, so it is on by default.
 *
 * With it on, a calendar ring sounds for [UNANSWERED_AFTER], then falls quiet for the chosen
 * gap, then the re-ring sounds for the full [MAX_RING]: thirteen minutes of sound across at
 * least fifteen, never less than the ten minutes a ring sounded before this setting. Off, a
 * ring sounds for [MAX_RING] as before. Only calendar rings re-ring: a snooze, a test ring and
 * a re-ring itself do not, so a re-ring that also rings out is the end of it.
 */
object ReRing {
    enum class Option(val minutes: Int) {
        OFF(0), TWO(2), FIVE(5), TEN(10);

        val label: String get() = if (this == OFF) "OFF" else minutes.toString()

        companion object {
            val DEFAULT = FIVE
            fun fromMinutes(minutes: Int): Option = entries.firstOrNull { it.minutes == minutes } ?: DEFAULT
        }
    }

    /** Same key as iOS. */
    const val KEY = "calarm.alarm.reRingMinutes"
    const val PREFIX = BootPlan.RERING_PREFIX

    val UNANSWERED_AFTER: Duration = Duration.ofMinutes(3)
    val MAX_RING: Duration = Duration.ofMinutes(10)

    fun isReRing(key: String): Boolean = key.startsWith(PREFIX)

    /** True for a ring from the calendar plan: not a snooze, test ring or re-ring. */
    fun isCalendarRing(key: String): Boolean =
        key.isNotEmpty() && !key.startsWith(BootPlan.SNOOZE_PREFIX) && !key.startsWith(BootPlan.TEST_PREFIX) && !isReRing(key)

    /** True when a ring of [key] that rings out unanswered gets one more ring. */
    fun reRings(key: String, option: Option): Boolean = option != Option.OFF && isCalendarRing(key)

    /** How long a ring sounds before it counts as unanswered and stops. */
    fun ringDuration(key: String, option: Option): Duration = if (reRings(key, option)) UNANSWERED_AFTER else MAX_RING

    /** When the re-ring sounds, for a ring that rang out at [timedOutAt]. */
    fun reRingTime(timedOutAt: Instant, option: Option): Instant = timedOutAt.plus(Duration.ofMinutes(option.minutes.toLong()))

    fun reRingKey(timedOutAt: Instant): String = "$PREFIX${timedOutAt.toEpochMilli()}"

    fun logText(title: String): String = "rang again: $title"

    fun unansweredText(title: String, key: String, option: Option): String =
        if (reRings(key, option)) "$title: rang unanswered · rings again in ${option.minutes} min" else "$title: rang unanswered"
}

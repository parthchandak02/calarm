package com.calarmapp.calarm.core

import java.time.Duration
import java.time.Instant

/** Where a newer CALarm on Google Play stands. [Downloading.percent] is null until the size is known. */
sealed interface AppUpdateState {
    data object None : AppUpdateState
    data object Available : AppUpdateState
    data class Downloading(val percent: Int?) : AppUpdateState
    data object Ready : AppUpdateState
}

/**
 * Rules for the "a newer CALarm is out" prompt (iOS `AppUpdate`; keep the timing alike): ask
 * Google Play once a day, show a banner on the schedule until it is closed, then again a day
 * later while the phone is still behind.
 */
class AppUpdate(private val store: KeyValueStore, private val installed: Int) {
    /** A known update is asked about on every open instead, to follow its download. */
    fun isCheckDue(now: Instant): Boolean {
        if (known() != AppUpdateState.None) return true
        val last = instant(LAST_CHECK_KEY) ?: return true
        // A last check in the future means the clock moved back.
        return last > now || Duration.between(last, now) >= INTERVAL
    }

    /** From the last answer, so the banner is there on the first frame instead of pushing the rows down under a finger. */
    fun known(): AppUpdateState {
        val code = store.getString(KNOWN_VERSION_KEY)?.toIntOrNull() ?: return AppUpdateState.None
        return if (code > installed) AppUpdateState.Available else AppUpdateState.None
    }

    fun recordCheck(state: AppUpdateState, versionCode: Int, now: Instant) {
        store.putString(LAST_CHECK_KEY, now.toEpochMilli().toString())
        store.putString(KNOWN_VERSION_KEY, if (state == AppUpdateState.None) null else versionCode.toString())
    }

    /** More than a day ahead can only come from a clock that moved back. */
    fun isHidden(now: Instant): Boolean {
        val until = instant(HIDDEN_UNTIL_KEY) ?: return false
        return until > now && Duration.between(now, until) <= INTERVAL
    }

    fun hideForADay(now: Instant) = store.putString(HIDDEN_UNTIL_KEY, now.plus(INTERVAL).toEpochMilli().toString())

    fun unhide() = store.putString(HIDDEN_UNTIL_KEY, null)

    private fun instant(key: String): Instant? = store.getString(key)?.toLongOrNull()?.let(Instant::ofEpochMilli)

    companion object {
        val INTERVAL: Duration = Duration.ofHours(24)
        const val LAST_CHECK_KEY = "calarm.update.lastCheck"
        const val KNOWN_VERSION_KEY = "calarm.update.knownVersionCode"

        /**
         * Android will not start an app while it is being updated, so a ring due then never
         * sounds, and one already sounding is cut off. Restarting waits for any ring this close.
         */
        val RESTART_CLEARANCE: Duration = Duration.ofMinutes(10)

        /** The ring that restarting at [now] could swallow, or null when it is safe. */
        fun ringTooCloseToRestart(fireTimes: List<Instant>, now: Instant): Instant? =
            fireTimes.filter { it > now.minusSeconds(60) && it <= now.plus(RESTART_CLEARANCE) }.minOrNull()
        const val HIDDEN_UNTIL_KEY = "calarm.update.hiddenUntil"

        fun percent(downloaded: Long, total: Long): Int? =
            if (total <= 0) null else (downloaded * 100 / total).toInt().coerceIn(0, 100)
    }
}

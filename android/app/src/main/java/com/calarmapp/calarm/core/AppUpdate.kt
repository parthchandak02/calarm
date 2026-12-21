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
class AppUpdate(private val store: KeyValueStore) {
    /** A known update is asked about on every open instead, to follow its download or notice it was installed. */
    fun isCheckDue(now: Instant): Boolean {
        if (store.getBoolean(KNOWN_KEY, false)) return true
        val last = instant(LAST_CHECK_KEY) ?: return true
        // A last check in the future means the clock moved back.
        return last > now || Duration.between(last, now) >= INTERVAL
    }

    fun recordCheck(state: AppUpdateState, now: Instant) {
        store.putString(LAST_CHECK_KEY, now.toEpochMilli().toString())
        store.putBoolean(KNOWN_KEY, state != AppUpdateState.None)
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
        const val KNOWN_KEY = "calarm.update.known"
        const val HIDDEN_UNTIL_KEY = "calarm.update.hiddenUntil"

        fun percent(downloaded: Long, total: Long): Int? =
            if (total <= 0) null else (downloaded * 100 / total).toInt().coerceIn(0, 100)
    }
}

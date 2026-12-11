package com.calarmapp.calarm.core

/**
 * Whether an alarm vibrates instead of ringing, decided when it rings (iOS `AlarmSoundPolicy`).
 * iOS lets a Focus turn vibrate on through a Focus filter; Android has no per-mode filter for
 * other apps, so the setting follows Do Not Disturb as a whole. Both default to ringing.
 */
object SoundPolicy {
    fun vibrates(vibrateSetting: Boolean, vibrateDuringDnd: Boolean, dndOn: Boolean): Boolean =
        vibrateSetting || (vibrateDuringDnd && dndOn)

    fun label(vibrateSetting: Boolean, vibrateDuringDnd: Boolean, dndOn: Boolean): String = when {
        vibrateSetting -> "vibrate"
        vibrateDuringDnd && dndOn -> "vibrate (Do Not Disturb)"
        else -> "ring"
    }
}

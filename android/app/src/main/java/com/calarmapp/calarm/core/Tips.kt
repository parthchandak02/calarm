package com.calarmapp.calarm.core

/** First-run tips, one at a time in this order (iOS `CalarmTips`). */
enum class Tip(val key: String, val title: String, val message: String) {
    CONNECT_CALENDAR("connect", "Start with your calendar", "CALarm reads every calendar this phone syncs: Google, Outlook, Samsung and others."),
    ARM_ALARM("arm", "Tap the square to arm", "A lit square rings as a real alarm, even with the phone on silent."),
    OPEN_EVENT("open", "Tap an event for more", "Choose when it rings, or give it more than one alarm."),
    BULK_ALARMS("bulk", "Arm everything at once", "The bell turns every upcoming alarm on or off."),
    SETTINGS("settings", "Set your defaults", "How early new events ring, when the countdown starts, and a test alarm.");

    companion object {
        /** The tip to show now. The calendar tip belongs to the access screen, the rest to the list. */
        fun current(done: Set<String>, hasCalendarAccess: Boolean, hasEvents: Boolean): Tip? = when {
            !hasCalendarAccess -> CONNECT_CALENDAR.takeIf { it.key !in done }
            !hasEvents -> null
            else -> listOf(ARM_ALARM, OPEN_EVENT, BULK_ALARMS, SETTINGS).firstOrNull { it.key !in done }
        }

        /**
         * Anyone who already granted calendar access or saved a setting used CALarm before the tips
         * existed, and should not be walked through it again (iOS `TutorialEligibility`).
         */
        fun isReturningUser(calendarAccessGranted: Boolean, hasSavedPreferences: Boolean): Boolean =
            calendarAccessGranted || hasSavedPreferences
    }
}

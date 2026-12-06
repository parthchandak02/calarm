package com.calarmapp.calarm.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.calarmapp.calarm.data.SharedPrefsStore
import java.time.Instant

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val title = intent.getStringExtra(EXTRA_TITLE).orEmpty().ifEmpty { "Calendar alarm" }
        val start = intent.getLongExtra(EXTRA_EVENT_START, 0L)
        when (intent.action) {
            ACTION_RING -> AlarmNotifications.showRinging(context, title, start)
            ACTION_STOP -> AlarmNotifications.dismiss(context)
            ACTION_SNOOZE -> snooze(context, title, start)
        }
    }

    companion object {
        const val ACTION_RING = "com.calarmapp.calarm.RING"
        const val ACTION_STOP = "com.calarmapp.calarm.STOP"
        const val ACTION_SNOOZE = "com.calarmapp.calarm.SNOOZE"
        const val EXTRA_TITLE = "title"
        const val EXTRA_EVENT_START = "eventStart"

        fun snooze(context: Context, title: String, eventStartMillis: Long) {
            AlarmNotifications.dismiss(context)
            val minutes = SharedPrefsStore.preferences(context).snooze.minutes
            AlarmScheduler(context).snooze(title, Instant.ofEpochMilli(eventStartMillis), minutes)
        }
    }
}

package com.calarmapp.calarm.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.calarmapp.calarm.core.ActivityLog
import com.calarmapp.calarm.core.AlarmJournal
import com.calarmapp.calarm.data.SharedPrefsStore
import com.calarmapp.calarm.widget.NextAlarmWidgets
import java.time.Instant

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val ring = RingInfo.from(intent)
        when (intent.action) {
            ACTION_RING -> {
                AlarmNotifications.dismissCountdown(context)
                AlarmRingService.start(context, ring)
                NextAlarmWidgets.refreshAsync(context, goAsync())
            }
            ACTION_COUNTDOWN -> {
                if (ring.fireTime.isAfter(Instant.now())) AlarmNotifications.showCountdown(context, ring)
            }
            ACTION_STOP -> stop(context, ring)
            ACTION_SNOOZE -> snooze(context, ring)
        }
    }

    companion object {
        const val ACTION_RING = "com.calarmapp.calarm.RING"
        const val ACTION_STOP = "com.calarmapp.calarm.STOP"
        const val ACTION_SNOOZE = "com.calarmapp.calarm.SNOOZE"
        const val ACTION_COUNTDOWN = "com.calarmapp.calarm.COUNTDOWN"

        fun stop(context: Context, ring: RingInfo) {
            AlarmNotifications.dismiss(context)
            answer(context, ring, AlarmJournal.Kind.STOPPED, ActivityLog.Kind.DISMISSED)
        }

        fun snooze(context: Context, ring: RingInfo) {
            AlarmNotifications.dismiss(context)
            val minutes = SharedPrefsStore.preferencesOrDefaults(context).snooze.minutes
            AlarmScheduler(context).snooze(ring, minutes)
            answer(context, ring, AlarmJournal.Kind.SNOOZED, ActivityLog.Kind.SNOOZED)
        }

        /** Skipped before the first unlock after a reboot: the journal is credential-protected. */
        private fun answer(context: Context, ring: RingInfo, kind: AlarmJournal.Kind, log: ActivityLog.Kind) {
            val store = SharedPrefsStore.storeIfUnlocked(context) ?: return
            val now = Instant.now()
            if (ring.key.isNotEmpty()) AlarmJournal.record(store, listOf(AlarmJournal.Entry(kind, ring.key, now.toEpochMilli())), now)
            ActivityLog.record(store, log, ring.title, now)
        }
    }
}

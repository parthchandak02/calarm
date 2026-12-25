package com.calarmapp.calarm.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.calarmapp.calarm.core.ActivityLog
import com.calarmapp.calarm.core.AlarmChangeSummary
import com.calarmapp.calarm.core.AlarmJournal
import com.calarmapp.calarm.core.OccurrenceId
import com.calarmapp.calarm.core.ReRing
import com.calarmapp.calarm.core.RingCheck
import com.calarmapp.calarm.data.CalendarRepository
import com.calarmapp.calarm.data.SharedPrefsStore
import com.calarmapp.calarm.widget.NextAlarmWidgets
import java.time.Instant

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val ring = RingInfo.from(intent)
        when (intent.action) {
            ACTION_RING -> {
                AlarmNotifications.dismissCountdown(context)
                if (meetingIsGone(context, ring)) {
                    skip(context, ring)
                } else {
                    AlarmRingService.start(context, ring)
                }
                DirectBootPlan.remove(context, ring.key)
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

        /**
         * `RingCheck`: true only when the calendar says every meeting in [ring] moved, was
         * cancelled or was deleted since the last sync. Before the first unlock the provider
         * cannot be read, so it rings.
         */
        private fun meetingIsGone(context: Context, ring: RingInfo): Boolean = runCatching {
            if (!ReRing.isCalendarRing(ring.key) || !SharedPrefsStore.isUnlocked(context)) return false
            val calendar = CalendarRepository(context)
            val titles = SharedPrefsStore.preferences(context).lastSyncedOccurrences.associate { it.id to it.title }
            val lookups = ring.occurrenceIds.map { raw ->
                val id = OccurrenceId.parse(raw) ?: return@map RingCheck.Lookup.UNKNOWN
                RingCheck.lookup(raw, calendar.ringCheckRows(id.eventId, id.start, titles[raw]))
            }
            RingCheck.shouldSkip(ring.key, lookups)
        }.getOrDefault(false)

        /** Says why nothing rang, and re-arms so a moved meeting rings at its new time. */
        private fun skip(context: Context, ring: RingInfo) {
            SharedPrefsStore.storeIfUnlocked(context)?.let { store ->
                val now = Instant.now()
                ActivityLog.record(store, ActivityLog.Kind.SYNC, "${ring.title}: moved or cancelled, did not ring", now)
                // Dated just before the ring, which is what tells a withdrawn alarm from a missed one.
                AlarmJournal.record(store, listOf(AlarmJournal.Entry(AlarmJournal.Kind.CANCELLED, ring.key, ring.fireTime.toEpochMilli() - 1)), now)
            }
            AlarmChangeNotifications.show(
                context,
                AlarmChangeSummary.Notice(ring.title, listOf("Moved or cancelled in your calendar, so it did not ring.")),
            )
            SyncWorker.syncNow(context)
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

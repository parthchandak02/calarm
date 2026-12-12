package com.calarmapp.calarm.alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.compose.ui.graphics.toArgb
import com.calarmapp.calarm.R
import com.calarmapp.calarm.data.SharedPrefsStore
import com.calarmapp.calarm.ui.AlarmActivity
import com.calarmapp.calarm.ui.MainActivity
import com.calarmapp.calarm.ui.theme.CalarmAccent

object AlarmNotifications {
    const val CHANNEL_ID = "calarm-alarms-v2"
    private const val OLD_CHANNEL_ID = "calarm-alarms-v1"
    const val NOTIFICATION_ID = 4_201
    const val COUNTDOWN_CHANNEL_ID = "calarm-countdown-v1"
    const val COUNTDOWN_ID = 4_202

    fun ensureChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.deleteNotificationChannel(OLD_CHANNEL_ID)
        if (manager.getNotificationChannel(CHANNEL_ID) != null && manager.getNotificationChannel(COUNTDOWN_CHANNEL_ID) != null) return
        // Silent channel: AlarmRingService plays the sound on the alarm stream itself.
        val channel = NotificationChannel(CHANNEL_ID, "Meeting alarms", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Rings for calendar events you armed"
            setSound(null, null)
            enableVibration(false)
            setBypassDnd(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(channel)
        val countdown = NotificationChannel(COUNTDOWN_CHANNEL_ID, "Next alarm countdown", NotificationManager.IMPORTANCE_LOW).apply {
            description = "A silent countdown shortly before an alarm rings"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(countdown)
    }

    /** The system chronometer ticks on its own, so the app need not run while it counts down. */
    fun showCountdown(context: Context, ring: RingInfo) {
        ensureChannel(context)
        val fireTime = ring.fireTime
        val remaining = fireTime.toEpochMilli() - System.currentTimeMillis()
        if (remaining <= 0) return
        val open = PendingIntent.getActivity(
            context, 4, MainActivity.openEvent(context, ring.eventId),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = NotificationCompat.Builder(context, COUNTDOWN_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_alarm)
            .setColor(tint(context, ring))
            .setContentTitle(ring.title)
            .setContentText("Alarm rings at ${java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(java.util.Date(fireTime.toEpochMilli()))}")
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setWhen(fireTime.toEpochMilli())
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .setOngoing(true)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setTimeoutAfter(remaining)
            .setContentIntent(open)
            .build()
        context.getSystemService(NotificationManager::class.java).notify(COUNTDOWN_ID, notification)
    }

    fun dismissCountdown(context: Context) {
        context.getSystemService(NotificationManager::class.java).cancel(COUNTDOWN_ID)
    }

    /**
     * A full-screen, insistent alarm notification: on a locked phone it opens the alarm screen,
     * on an unlocked one it shows a heads-up card, and either way the sound loops until stopped.
     */
    fun ringing(context: Context, ring: RingInfo): Notification {
        ensureChannel(context)
        val screen = ring.writeTo(Intent(context, AlarmActivity::class.java))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
        val fullScreen = PendingIntent.getActivity(
            context, 1, screen, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stop = PendingIntent.getBroadcast(
            context, 2,
            ring.writeTo(Intent(context, AlarmReceiver::class.java).setAction(AlarmReceiver.ACTION_STOP)),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val snooze = PendingIntent.getBroadcast(
            context, 3,
            ring.writeTo(Intent(context, AlarmReceiver::class.java).setAction(AlarmReceiver.ACTION_SNOOZE)),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_alarm)
            .setColor(tint(context, ring))
            .setContentTitle(ring.title)
            .setContentText("Calendar alarm")
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setFullScreenIntent(fullScreen, true)
            .setContentIntent(fullScreen)
            .setOngoing(true)
            .setAutoCancel(false)
            .addAction(0, "Snooze", snooze)
            .addAction(0, "Stop", stop)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    /** The accent, or the event's calendar colour when Settings → Look asks for it (iOS: the Island's tint). */
    fun tint(context: Context, ring: RingInfo): Int {
        val prefs = SharedPrefsStore.preferencesOrDefaults(context)
        val calendar = ring.calendarColor
        return if (prefs.useCalendarColor && calendar != null) calendar else CalarmAccent.from(prefs.accent).color.toArgb()
    }

    fun dismiss(context: Context) {
        AlarmRingService.stop(context)
        context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
    }
}

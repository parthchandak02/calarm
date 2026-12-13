package com.calarmapp.calarm.alarm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import com.calarmapp.calarm.R
import com.calarmapp.calarm.core.AlarmChangeSummary
import com.calarmapp.calarm.ui.MainActivity

/** The quiet notice that a sync moved or dropped an armed alarm (iOS `AlarmChangeNotifier`). */
object AlarmChangeNotifications {
    const val CHANNEL_ID = "calarm-alarm-changes-v1"
    private const val NOTIFICATION_ID = 4_203

    private fun ensureChannel(manager: NotificationManager) {
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(CHANNEL_ID, "Alarm changes", NotificationManager.IMPORTANCE_LOW).apply {
            description = "When a calendar change moves or removes an alarm you armed"
            setSound(null, null)
            enableVibration(false)
        }
        manager.createNotificationChannel(channel)
    }

    fun show(context: Context, notice: AlarmChangeSummary.Notice) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        ensureChannel(manager)
        val open = PendingIntent.getActivity(
            context, 5,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_alarm)
            .setContentTitle(notice.title)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .setAutoCancel(true)
            .setContentIntent(open)
        if (notice.lines.isNotEmpty()) {
            builder.setContentText(notice.lines.first())
            builder.setStyle(NotificationCompat.InboxStyle().also { style -> notice.lines.forEach { style.addLine(it) } })
        }
        // Tagged per notice so an unread earlier change is not replaced by a later one, as on iOS.
        manager.notify("alarm-change-${System.currentTimeMillis()}", NOTIFICATION_ID, builder.build())
    }
}

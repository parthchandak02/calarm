package com.calarmapp.calarm.alarm

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.ServiceCompat
import android.app.NotificationManager
import androidx.core.content.ContextCompat
import com.calarmapp.calarm.core.ActivityLog
import com.calarmapp.calarm.core.AlarmJournal
import com.calarmapp.calarm.core.SoundPolicy
import com.calarmapp.calarm.data.SharedPrefsStore
import java.time.Instant

/**
 * Plays the alarm itself. A notification's sound obeys the ringer: on a Galaxy S10e in silent
 * mode the alarm card showed with no sound at all. Audio with USAGE_ALARM plays on the alarm
 * stream, which silent mode leaves alone, the way the clock app's alarms ring.
 */
class AlarmRingService : Service() {
    private var player: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())
    private var ring: RingInfo? = null
    private val timeout = Runnable {
        ring?.let { unanswered ->
            val store = SharedPrefsStore(this)
            val now = Instant.now()
            if (unanswered.key.isNotEmpty()) {
                AlarmJournal.record(store, listOf(AlarmJournal.Entry(AlarmJournal.Kind.TIMED_OUT, unanswered.key, now.toEpochMilli())), now)
            }
            ActivityLog.record(store, ActivityLog.Kind.FAIL, "${unanswered.title}: rang unanswered", now)
        }
        stopRinging()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopRinging()
            return START_NOT_STICKY
        }
        val info = RingInfo.from(intent)
        ring = info
        ServiceCompat.startForeground(
            this,
            AlarmNotifications.NOTIFICATION_ID,
            AlarmNotifications.ringing(this, info),
            if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK else 0,
        )
        val prefs = SharedPrefsStore.preferences(this)
        val dndOn = isDoNotDisturbOn(this)
        val vibrates = SoundPolicy.vibrates(prefs.vibrateInsteadOfRinging, prefs.vibrateDuringDnd, dndOn)
        if (!vibrates) startSound()
        startVibration()
        val store = SharedPrefsStore(this)
        val now = Instant.now()
        if (info.key.isNotEmpty()) AlarmJournal.record(store, listOf(AlarmJournal.Entry(AlarmJournal.Kind.RANG, info.key, now.toEpochMilli())), now)
        ActivityLog.record(store, ActivityLog.Kind.RANG, "${info.title} · ${SoundPolicy.label(prefs.vibrateInsteadOfRinging, prefs.vibrateDuringDnd, dndOn)}", now)
        handler.removeCallbacks(timeout)
        handler.postDelayed(timeout, MAX_RING_MILLIS)
        return START_NOT_STICKY
    }

    private fun startSound() {
        if (player != null) return
        val uri = RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        player = runCatching {
            MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                setDataSource(this@AlarmRingService, uri)
                isLooping = true
                prepare()
                start()
            }
        }.getOrNull()
    }

    private fun startVibration() {
        vibrator()?.vibrate(
            VibrationEffect.createWaveform(longArrayOf(0, 800, 400, 800, 1200), 0),
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
        )
    }

    private fun vibrator(): Vibrator? =
        if (Build.VERSION.SDK_INT >= 31) {
            getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Vibrator::class.java)
        }

    private fun stopRinging() {
        handler.removeCallbacks(timeout)
        ring = null
        player?.runCatching { stop(); release() }
        player = null
        vibrator()?.cancel()
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        player?.runCatching { release() }
        player = null
        super.onDestroy()
    }

    companion object {
        const val ACTION_STOP = "com.calarmapp.calarm.STOP_RINGING"
        /** An unattended alarm stops after ten minutes rather than draining the battery. */
        private const val MAX_RING_MILLIS = 10 * 60 * 1000L

        fun start(context: Context, ring: RingInfo) {
            ContextCompat.startForegroundService(context, ring.writeTo(Intent(context, AlarmRingService::class.java)))
        }

        /** Any Do Not Disturb or Mode that filters interruptions. */
        fun isDoNotDisturbOn(context: Context): Boolean =
            context.getSystemService(NotificationManager::class.java)?.currentInterruptionFilter
                .let { it != null && it != NotificationManager.INTERRUPTION_FILTER_ALL && it != NotificationManager.INTERRUPTION_FILTER_UNKNOWN }

        fun stop(context: Context) {
            context.startService(Intent(context, AlarmRingService::class.java).setAction(ACTION_STOP))
        }
    }
}

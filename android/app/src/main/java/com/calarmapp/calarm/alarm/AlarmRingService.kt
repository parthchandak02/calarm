package com.calarmapp.calarm.alarm

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaPlayer
import android.net.Uri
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
import com.calarmapp.calarm.core.AlarmSound
import com.calarmapp.calarm.core.AlarmTone
import com.calarmapp.calarm.core.ReRing
import com.calarmapp.calarm.core.SoundPolicy
import com.calarmapp.calarm.data.SharedPrefsStore
import java.time.Instant
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Plays the alarm itself. A notification's sound obeys the ringer: on a Galaxy S10e in silent
 * mode the alarm card showed with no sound at all. Audio with USAGE_ALARM plays on the alarm
 * stream, which silent mode leaves alone, the way the clock app's alarms ring.
 */
class AlarmRingService : Service() {
    private var player: MediaPlayer? = null
    private var tone: AudioTrack? = null
    private var focus: AudioFocusRequest? = null
    private val alarmAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()
    private val handler = Handler(Looper.getMainLooper())
    private var ring: RingInfo? = null
    private val timeout = Runnable {
        ring?.let(::wentUnanswered)
        stopRinging()
    }

    private fun wentUnanswered(unanswered: RingInfo) {
        val now = Instant.now()
        // Before the first unlock the setting cannot be read and the default applies, so a
        // ring after an overnight reboot still re-rings.
        val option = SharedPrefsStore.preferencesOrDefaults(this).reRing
        if (ReRing.reRings(unanswered.key, option)) {
            runCatching { AlarmScheduler(this).reRing(unanswered, option, now) }
        }
        val store = SharedPrefsStore.storeIfUnlocked(this) ?: return
        if (unanswered.key.isNotEmpty()) {
            AlarmJournal.record(store, listOf(AlarmJournal.Entry(AlarmJournal.Kind.TIMED_OUT, unanswered.key, now.toEpochMilli())), now)
        }
        ActivityLog.record(store, ActivityLog.Kind.FAIL, ReRing.unansweredText(unanswered.title, unanswered.key, option), now)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopRinging()
            return START_NOT_STICKY
        }
        val info = RingInfo.from(intent)
        // A second meeting takes over the sound and the screen: the first went unanswered.
        val replaced = ring?.takeIf { it.key != info.key }
        ring = info
        _ringing.value = info
        ServiceCompat.startForeground(
            this,
            AlarmNotifications.NOTIFICATION_ID,
            AlarmNotifications.ringing(this, info),
            if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK else 0,
        )
        replaced?.let(::wentUnanswered)
        // Before the first unlock after a reboot the settings cannot be read: ring with sound.
        val prefs = SharedPrefsStore.preferencesOrDefaults(this)
        val dndOn = isDoNotDisturbOn(this)
        val vibrates = SoundPolicy.vibrates(prefs.vibrateInsteadOfRinging, prefs.vibrateDuringDnd, dndOn)
        if (!vibrates) startSound(prefs.alarmSound, prefs.alarmSoundUri)
        startVibration()
        SharedPrefsStore.storeIfUnlocked(this)?.let { store ->
            val now = Instant.now()
            if (info.key.isNotEmpty()) AlarmJournal.record(store, listOf(AlarmJournal.Entry(AlarmJournal.Kind.RANG, info.key, now.toEpochMilli())), now)
            val title = if (ReRing.isReRing(info.key)) ReRing.logText(info.title) else info.title
            ActivityLog.record(store, ActivityLog.Kind.RANG, "$title · ${SoundPolicy.label(prefs.vibrateInsteadOfRinging, prefs.vibrateDuringDnd, dndOn)}", now)
        }
        handler.removeCallbacks(timeout)
        handler.postDelayed(timeout, ReRing.ringDuration(info.key, prefs.reRing).toMillis())
        return START_NOT_STICKY
    }

    /**
     * The chosen sound (bundled or picked), then the phone's alarm tone, the system's default
     * alarm and ringtone, then a beep made in the app ([AlarmSound.candidates]). A sound that
     * will not play must not mean a silent alarm: the chosen file may have been deleted, or
     * live on storage that is still locked after a reboot.
     */
    private fun startSound(sound: AlarmSound, pickedUri: String?) {
        if (player != null || tone != null) return
        // On a call (often the meeting itself) ring quietly and leave the call its audio focus.
        val volume = if (onCall()) ON_CALL_VOLUME else 1f
        if (volume == 1f) requestFocus()
        val sources = AlarmSound.candidates(sound, pickedUri)
        val chosenMissing = AlarmSoundSources.uri(this, sources.first()) == null
        val tried = mutableSetOf<Uri>()
        for ((index, source) in sources.withIndex()) {
            val uri = AlarmSoundSources.uri(this, source) ?: continue
            if (!tried.add(uri)) continue
            player = play(uri, volume)
            if (player != null) {
                when {
                    index == 0 -> Unit
                    chosenMissing -> logSoundFallback("no alarm sound set, played the default")
                    else -> logSoundFallback("alarm sound failed, played the default")
                }
                return
            }
        }
        tone = beep(volume)
        logSoundFallback(if (tone != null) "alarm sound failed, played a beep" else "no sound would play, vibrating only")
    }

    private fun onCall(): Boolean =
        getSystemService(AudioManager::class.java)?.mode.let { it == AudioManager.MODE_IN_CALL || it == AudioManager.MODE_IN_COMMUNICATION }

    private fun play(uri: Uri, volume: Float): MediaPlayer? {
        val media = MediaPlayer()
        return runCatching {
            media.setAudioAttributes(alarmAttributes)
            media.setDataSource(this, uri)
            media.isLooping = true
            media.setVolume(volume, volume)
            media.prepare()
            media.start()
            media
        }.onFailure { media.runCatching { release() } }.getOrNull()
    }

    private fun beep(volume: Float): AudioTrack? {
        val samples = AlarmTone.loop()
        val track = runCatching {
            AudioTrack.Builder()
                .setAudioAttributes(alarmAttributes)
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(AlarmTone.SAMPLE_RATE)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(samples.size * 2)
                .build()
        }.getOrNull() ?: return null
        return runCatching {
            check(track.state == AudioTrack.STATE_INITIALIZED)
            check(track.write(samples, 0, samples.size) == samples.size)
            track.setLoopPoints(0, samples.size, -1)
            track.setVolume(volume)
            track.play()
            track
        }.onFailure { track.runCatching { release() } }.getOrNull()
    }

    private fun logSoundFallback(text: String) {
        val title = ring?.title ?: "Alarm"
        val store = SharedPrefsStore.storeIfUnlocked(this) ?: return
        runCatching { ActivityLog.record(store, ActivityLog.Kind.FAIL, "$title: $text") }
    }

    private fun requestFocus() {
        val audio = getSystemService(AudioManager::class.java) ?: return
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(alarmAttributes)
            .build()
        if (audio.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) focus = request
    }

    private fun abandonFocus() {
        focus?.let { getSystemService(AudioManager::class.java)?.abandonAudioFocusRequest(it) }
        focus = null
    }

    private fun stopSound() {
        player?.runCatching { stop(); release() }
        player = null
        tone?.runCatching { stop(); release() }
        tone = null
        abandonFocus()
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
        _ringing.value = null
        stopSound()
        vibrator()?.cancel()
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        _ringing.value = null
        stopSound()
        super.onDestroy()
    }

    companion object {
        const val ACTION_STOP = "com.calarmapp.calarm.STOP_RINGING"
        private const val ON_CALL_VOLUME = 0.15f

        private val _ringing = MutableStateFlow<RingInfo?>(null)

        /** What is sounding now, null in silence. The alarm screen follows it. */
        val ringing: StateFlow<RingInfo?> = _ringing.asStateFlow()

        /** An alarm is sounding in this process, so restarting for an update would cut it off. */
        val isRinging: Boolean get() = _ringing.value != null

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

package com.calarmapp.calarm.alarm

import android.content.ContentResolver
import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.calarmapp.calarm.R
import com.calarmapp.calarm.core.AlarmSound

/** Turns [AlarmSound.Source] steps into playable URIs. */
object AlarmSoundSources {
    private fun rawRes(rawName: String): Int? = when (rawName) {
        "calarm_beacon" -> R.raw.calarm_beacon
        "calarm_klaxon" -> R.raw.calarm_klaxon
        "calarm_chime" -> R.raw.calarm_chime
        "calarm_pulse" -> R.raw.calarm_pulse
        "calarm_rise" -> R.raw.calarm_rise
        else -> null
    }

    fun uri(context: Context, source: AlarmSound.Source): Uri? = when (source) {
        is AlarmSound.Source.Bundled -> rawRes(source.rawName)?.let {
            Uri.parse("${ContentResolver.SCHEME_ANDROID_RESOURCE}://${context.packageName}/$it")
        }
        is AlarmSound.Source.Picked -> runCatching { Uri.parse(source.uri) }.getOrNull()
        AlarmSound.Source.PhoneAlarm -> runCatching { RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_ALARM) }.getOrNull()
        AlarmSound.Source.DefaultAlarm -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        AlarmSound.Source.DefaultRingtone -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
    }
}

/**
 * Settings → Alarms → Sound → Preview: the chosen sound once, quietly, for at most three
 * seconds. It plays on the alarm stream, as the alarm will, so the alarm volume is heard too.
 */
class AlarmSoundPreview(context: Context) {
    private val context = context.applicationContext
    private val handler = Handler(Looper.getMainLooper())
    private val stopper = Runnable { stop() }
    private var player: MediaPlayer? = null

    fun play(sound: AlarmSound, pickedUri: String?) {
        stop()
        val uri = AlarmSound.candidates(sound, pickedUri).firstNotNullOfOrNull { AlarmSoundSources.uri(context, it) } ?: return
        val media = MediaPlayer()
        runCatching {
            media.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            media.setDataSource(context, uri)
            media.isLooping = false
            media.setVolume(VOLUME, VOLUME)
            media.setOnCompletionListener { stop() }
            media.prepare()
            media.start()
            player = media
            handler.postDelayed(stopper, MAX_MILLIS)
        }.onFailure { media.runCatching { release() } }
    }

    fun stop() {
        handler.removeCallbacks(stopper)
        player?.runCatching { stop(); release() }
        player = null
    }

    private companion object {
        const val MAX_MILLIS = 3_000L
        const val VOLUME = 0.4f
    }
}

package com.calarmapp.calarm.core

/**
 * Settings → Alarms → Sound (iOS `AlarmSound`). Ids are stored under `calarm.alarm.sound`, the
 * same key and ids as iOS, plus [PHONE], which iOS cannot offer: a tone picked from the
 * phone's own alarm sounds, its URI stored beside the id. The bundled files come from
 * `scripts/generate-alarm-sounds.py`.
 */
enum class AlarmSound(val id: String, val title: String, val tile: String) {
    SYSTEM("system", "System default", "SYSTEM"),
    BEACON("beacon", "Beacon", "BEACON"),
    KLAXON("klaxon", "Klaxon", "KLAXON"),
    CHIME("chime", "Chime", "CHIME"),
    PULSE("pulse", "Pulse", "PULSE"),
    RISE("rise", "Rise", "RISE"),
    PHONE("phone", "Phone's alarm tone…", "PHONE"),
    ;

    /** The `res/raw` resource name of a bundled sound, or null. */
    val rawName: String? get() = if (this == SYSTEM || this == PHONE) null else "calarm_$id"

    /** A step in the fallback chain `AlarmRingService` walks until something plays. */
    sealed interface Source {
        data class Bundled(val rawName: String) : Source
        data class Picked(val uri: String) : Source
        /** The phone's own alarm tone, as set in its Clock or Sound settings. */
        data object PhoneAlarm : Source
        data object DefaultAlarm : Source
        data object DefaultRingtone : Source
    }

    companion object {
        /** An unknown or missing id rings the system sound: a setting that cannot be honoured must still ring. */
        fun fromId(id: String?): AlarmSound = entries.firstOrNull { it.id == id } ?: SYSTEM

        /**
         * The chosen sound, then the phone's alarm tone, the default alarm and the ringtone. The
         * service ends with a generated beep ([AlarmTone]) when none of these play.
         */
        fun candidates(sound: AlarmSound, pickedUri: String?): List<Source> {
            val chosen = when (sound) {
                AlarmSound.SYSTEM -> null
                AlarmSound.PHONE -> pickedUri?.takeIf { it.isNotBlank() }?.let(Source::Picked)
                else -> Source.Bundled(sound.rawName!!)
            }
            return listOfNotNull(chosen) + listOf(Source.PhoneAlarm, Source.DefaultAlarm, Source.DefaultRingtone)
        }
    }
}

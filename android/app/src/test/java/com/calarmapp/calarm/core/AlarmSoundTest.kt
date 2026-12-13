package com.calarmapp.calarm.core

import com.calarmapp.calarm.core.AlarmSound.Source
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class AlarmSoundTest {
    private val phoneFallbacks = listOf(Source.PhoneAlarm, Source.DefaultAlarm, Source.DefaultRingtone)

    @Test fun idsMatchIosAndMapToRawResources() {
        assertEquals(listOf("system", "beacon", "klaxon", "chime", "pulse", "rise", "phone"), AlarmSound.entries.map { it.id })
        assertEquals("calarm_beacon", AlarmSound.BEACON.rawName)
        assertNull(AlarmSound.SYSTEM.rawName)
        assertNull(AlarmSound.PHONE.rawName)
    }

    @Test fun everyBundledSoundShipsInResRaw() {
        AlarmSound.entries.mapNotNull { it.rawName }.forEach { name ->
            assertTrue(name, File("src/main/res/raw/$name.wav").isFile)
        }
    }

    @Test fun unknownIdRingsTheSystemSound() {
        assertEquals(AlarmSound.SYSTEM, AlarmSound.fromId(null))
        assertEquals(AlarmSound.SYSTEM, AlarmSound.fromId("gone"))
        assertEquals(AlarmSound.CHIME, AlarmSound.fromId("chime"))
    }

    @Test fun bundledSoundFallsBackToThePhoneThenTheDefaults() {
        assertEquals(listOf(Source.Bundled("calarm_klaxon")) + phoneFallbacks, AlarmSound.candidates(AlarmSound.KLAXON, null))
    }

    @Test fun pickedToneFallsBackLikeTheSystemSound() {
        assertEquals(listOf(Source.Picked("content://media/1")) + phoneFallbacks, AlarmSound.candidates(AlarmSound.PHONE, "content://media/1"))
        assertEquals(phoneFallbacks, AlarmSound.candidates(AlarmSound.PHONE, null))
        assertEquals(phoneFallbacks, AlarmSound.candidates(AlarmSound.PHONE, " "))
        assertEquals(phoneFallbacks, AlarmSound.candidates(AlarmSound.SYSTEM, "content://media/1"))
    }

    @Test fun soundIsStoredUnderTheSharedKey() {
        val store = InMemoryStore()
        val prefs = EventAlarmPreferences(store)
        assertEquals(AlarmSound.SYSTEM, prefs.alarmSound)
        prefs.alarmSound = AlarmSound.RISE
        assertEquals("rise", store.getString("calarm.alarm.sound"))
        prefs.alarmSound = AlarmSound.SYSTEM
        assertNull(store.getString("calarm.alarm.sound"))
    }
}

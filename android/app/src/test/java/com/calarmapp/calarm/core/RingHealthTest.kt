package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RingHealthTest {
    private val healthy = RingHealth.Inputs(
        alarmVolume = 7, maxAlarmVolume = 7, dndOn = false, vibrateInsteadOfRinging = false,
        vibrateDuringDnd = false, ignoringBatteryOptimizations = true, manufacturer = "Google",
    )

    private fun titles(inputs: RingHealth.Inputs) = RingHealth.warnings(inputs).map { it.title }

    @Test fun healthyPhoneHasNoWarnings() {
        assertEquals(emptyList<String>(), titles(healthy))
    }

    @Test fun volumeOffIsCritical() {
        val warnings = RingHealth.warnings(healthy.copy(alarmVolume = 0))
        assertEquals("Alarm volume is off: alarms will be silent", warnings.single().title)
        assertEquals(RingHealth.Severity.CRITICAL, warnings.single().severity)
        assertEquals(RingHealth.Fix.ALARM_VOLUME, warnings.single().fix)
        assertTrue(RingHealth.hasCritical(warnings))
    }

    @Test fun lowVolumeIsAWarning() {
        val warnings = RingHealth.warnings(healthy.copy(alarmVolume = 1))
        assertEquals(listOf("Alarm volume is low"), warnings.map { it.title })
        assertFalse(RingHealth.hasCritical(warnings))
    }

    @Test fun volumeDoesNotMatterWhenVibrating() {
        assertEquals(listOf("Alarms vibrate instead of ringing"), titles(healthy.copy(alarmVolume = 0, vibrateInsteadOfRinging = true)))
    }

    @Test fun doNotDisturbVibrateIsNamedOnlyWhenItApplies() {
        assertEquals(emptyList<String>(), titles(healthy.copy(dndOn = true)))
        assertEquals(emptyList<String>(), titles(healthy.copy(vibrateDuringDnd = true)))
        assertEquals(listOf("Do Not Disturb is on: alarms vibrate only"), titles(healthy.copy(dndOn = true, vibrateDuringDnd = true)))
    }

    @Test fun batteryOptimisationWarnsWithAFix() {
        val warning = RingHealth.warnings(healthy.copy(ignoringBatteryOptimizations = false)).single()
        assertEquals("Android may delay or stop CALarm", warning.title)
        assertEquals(RingHealth.Fix.BATTERY, warning.fix)
        assertEquals(RingHealth.Severity.WARNING, warning.severity)
    }

    @Test fun batteryStepsFollowTheMaker() {
        assertTrue("Never sleeping apps" in RingHealth.batteryDetail("samsung"))
        listOf("Xiaomi", "Redmi", "POCO").forEach { assertTrue(it, "Autostart" in RingHealth.batteryDetail(it)) }
        val generic = RingHealth.batteryDetail("Google")
        assertFalse("Never sleeping apps" in generic)
        assertFalse("Autostart" in generic)
    }
}

package com.calarmapp.calarm.core

/**
 * What on this phone could stop an alarm being heard, for Settings → Status and the schedule's
 * banners. Missing permissions (calendar, notifications, exact alarms, full screen) are setup
 * steps already, so they are not repeated here.
 */
object RingHealth {
    enum class Severity { CRITICAL, WARNING }

    /** What the warning's button opens. */
    enum class Fix(val action: String) { ALARM_VOLUME("Open sound settings"), BATTERY("Allow") }

    data class Warning(val title: String, val detail: String, val severity: Severity, val fix: Fix? = null)

    data class Inputs(
        val alarmVolume: Int,
        val maxAlarmVolume: Int,
        val dndOn: Boolean,
        val vibrateInsteadOfRinging: Boolean,
        val vibrateDuringDnd: Boolean,
        val ignoringBatteryOptimizations: Boolean,
        val manufacturer: String,
    )

    /** Below this share of the maximum, an alarm is easy to sleep through or talk over. */
    const val LOW_VOLUME_FRACTION = 0.3

    fun warnings(inputs: Inputs): List<Warning> = buildList {
        val rings = !SoundPolicy.vibrates(inputs.vibrateInsteadOfRinging, inputs.vibrateDuringDnd, inputs.dndOn)
        if (!inputs.vibrateInsteadOfRinging) {
            if (inputs.alarmVolume <= 0) {
                add(Warning("Alarm volume is off: alarms will be silent", "Raise the alarm volume in your phone's sound settings.", Severity.CRITICAL, Fix.ALARM_VOLUME))
            } else if (inputs.maxAlarmVolume > 0 && inputs.alarmVolume < inputs.maxAlarmVolume * LOW_VOLUME_FRACTION) {
                add(Warning("Alarm volume is low", "Alarms may be easy to miss. Raise the alarm volume in your phone's sound settings.", Severity.WARNING, Fix.ALARM_VOLUME))
            }
        }
        if (inputs.vibrateInsteadOfRinging) {
            add(Warning("Alarms vibrate instead of ringing", "CALarm Settings → Alarms → Sound is set to VIBRATE.", Severity.WARNING))
        } else if (!rings) {
            add(Warning("Do Not Disturb is on: alarms vibrate only", "CALarm Settings → Alarms → Do Not Disturb is set to VIBRATE.", Severity.WARNING))
        }
        if (!inputs.ignoringBatteryOptimizations) {
            add(Warning("Android may delay or stop CALarm", batteryDetail(inputs.manufacturer), Severity.WARNING, Fix.BATTERY))
        }
    }

    fun batteryDetail(manufacturer: String): String {
        val maker = manufacturer.lowercase()
        return when {
            "samsung" in maker ->
                "Allow CALarm to run unrestricted, then Settings → Battery → Background usage limits → Never sleeping apps → add CALarm."
            listOf("xiaomi", "redmi", "poco").any { it in maker } ->
                "Allow CALarm to run unrestricted, then Settings → Apps → CALarm → Autostart on, Battery saver: No restrictions."
            else ->
                "Allow CALarm to run unrestricted, so battery saving does not hold back its alarms and calendar checks."
        }
    }

    fun hasCritical(warnings: List<Warning>): Boolean = warnings.any { it.severity == Severity.CRITICAL }
}

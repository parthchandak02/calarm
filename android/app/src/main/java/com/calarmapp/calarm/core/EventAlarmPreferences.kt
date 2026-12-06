package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.SetSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json

@Serializable
data class EventOverride(
    /** `null` = follow the default for new events. `[]` = the user turned alarms off. */
    val alarmOffsets: List<String>? = null,
    /** Offsets kept while alarms are paused from the list, for a later resume. */
    val pausedAlarmOffsets: List<String>? = null,
    /** Armed by hand although declined, so it rings anyway. */
    val ringWhenDeclined: Boolean? = null,
) {
    val isEmpty: Boolean get() = alarmOffsets == null && pausedAlarmOffsets == null && ringWhenDeclined == null
}

/** Per-occurrence alarm settings plus app-wide defaults, mirroring the iOS app's rules. */
class EventAlarmPreferences(private val store: KeyValueStore) {
    private val json = Json { ignoreUnknownKeys = true }
    private val overridesSerializer = MapSerializer(String.serializer(), EventOverride.serializer())

    var defaultOffset: AlarmOffset
        get() = store.getString(KEY_DEFAULT_OFFSET)?.let(AlarmOffset::fromRaw) ?: AlarmOffset.NO_ALARM
        set(value) = store.putString(KEY_DEFAULT_OFFSET, value.rawValue)

    var ringDeclinedEvents: Boolean
        get() = store.getBoolean(KEY_RING_DECLINED, false)
        set(value) = store.putBoolean(KEY_RING_DECLINED, value)

    var snooze: SnoozeDuration
        get() = store.getString(KEY_SNOOZE)?.toIntOrNull()?.let(SnoozeDuration::fromMinutes) ?: SnoozeDuration.FIVE
        set(value) = store.putString(KEY_SNOOZE, value.minutes.toString())

    var countdownLead: CountdownLead
        get() = store.getString(KEY_COUNTDOWN)?.toIntOrNull()?.let(CountdownLead::fromMinutes) ?: CountdownLead.DEFAULT
        set(value) = store.putString(KEY_COUNTDOWN, value.minutes.toString())

    /** Accent key, matching iOS `CalarmAccent` raw values. */
    var accent: String
        get() = store.getString(KEY_ACCENT) ?: "amber"
        set(value) = store.putString(KEY_ACCENT, value)

    /** "system", "light" or "dark"; dark by default, as on iOS. */
    var appearance: String
        get() = store.getString(KEY_APPEARANCE) ?: "dark"
        set(value) = store.putString(KEY_APPEARANCE, value)

    var vibrateInsteadOfRinging: Boolean
        get() = store.getBoolean(KEY_VIBRATE, false)
        set(value) = store.putBoolean(KEY_VIBRATE, value)

    /** Deny list: a calendar added later shows up and rings. Fail open. */
    var disabledCalendarIds: Set<String>
        get() = store.getString(KEY_DISABLED_CALENDARS)
            ?.let { runCatching { json.decodeFromString(SetSerializer(String.serializer()), it) }.getOrNull() }
            ?: emptySet()
        set(value) = store.putString(
            KEY_DISABLED_CALENDARS,
            if (value.isEmpty()) null else json.encodeToString(SetSerializer(String.serializer()), value),
        )

    fun alarmOffsets(occurrenceId: String): List<AlarmOffset> {
        val all = allOverrides()
        val override = all[occurrenceId] ?: EventOverride()
        override.alarmOffsets?.let { raw -> return raw.mapNotNull(AlarmOffset::fromRaw) }
        val hasStoredOverride = override.copy(ringWhenDeclined = null) != EventOverride()
        return if (hasStoredOverride) emptyList() else defaultOffsetsForNewEvents()
    }

    /** What actually rings: stored or default offsets after the declined-meeting rule. */
    fun effectiveAlarmOffsets(occurrenceId: String, isDeclined: Boolean): List<AlarmOffset> =
        DeclinedEventPolicy.offsets(
            alarmOffsets(occurrenceId),
            isDeclined = isDeclined,
            ringDeclinedEvents = ringDeclinedEvents,
            armedByHand = allOverrides()[occurrenceId]?.ringWhenDeclined == true,
        )

    fun setAlarmOffsets(offsets: List<AlarmOffset>, occurrenceId: String) {
        val unique = offsets.filter { it.isSchedulable }.distinct()
        update(occurrenceId) { it.copy(alarmOffsets = unique.map(AlarmOffset::rawValue)) }
    }

    fun addAlarmOffset(offset: AlarmOffset, occurrenceId: String) {
        val current = alarmOffsets(occurrenceId)
        if (offset !in current) setAlarmOffsets(current + offset, occurrenceId)
    }

    fun removeAlarmOffset(offset: AlarmOffset, occurrenceId: String) =
        setAlarmOffsets(alarmOffsets(occurrenceId) - offset, occurrenceId)

    fun markArmedByHandWhileDeclined(occurrenceId: String) = update(occurrenceId) { it.copy(ringWhenDeclined = true) }

    fun hasPausedAlarms(occurrenceId: String): Boolean = !allOverrides()[occurrenceId]?.pausedAlarmOffsets.isNullOrEmpty()

    fun pauseAlarms(occurrenceId: String) {
        val current = alarmOffsets(occurrenceId)
        update(occurrenceId) { it.copy(pausedAlarmOffsets = current.map(AlarmOffset::rawValue), alarmOffsets = emptyList()) }
    }

    fun resumeAlarms(occurrenceId: String) {
        update(occurrenceId) {
            val paused = it.pausedAlarmOffsets
            if (!paused.isNullOrEmpty()) {
                it.copy(alarmOffsets = paused, pausedAlarmOffsets = null)
            } else {
                it.copy(alarmOffsets = listOf(defaultOffset.enablingFallback.rawValue), pausedAlarmOffsets = null)
            }
        }
    }

    /** The list's square: arm with paused or default offsets, or pause what is armed. */
    fun toggleArmed(occurrenceId: String, isDeclined: Boolean) {
        if (effectiveAlarmOffsets(occurrenceId, isDeclined).isNotEmpty()) {
            pauseAlarms(occurrenceId)
            return
        }
        resumeAlarms(occurrenceId)
        if (isDeclined) markArmedByHandWhileDeclined(occurrenceId)
    }

    fun hasOverride(occurrenceId: String): Boolean = occurrenceId in allOverrides()

    /** Drops settings for occurrences that ended, so the stored map does not grow forever. */
    fun pruneOverrides(keep: (OccurrenceId) -> Boolean) {
        val all = allOverrides()
        val kept = all.filterKeys { key -> OccurrenceId.parse(key)?.let(keep) ?: true }
        if (kept.size != all.size) persist(kept)
    }

    private fun defaultOffsetsForNewEvents(): List<AlarmOffset> =
        if (defaultOffset == AlarmOffset.NO_ALARM) emptyList() else listOf(defaultOffset)

    private fun update(occurrenceId: String, change: (EventOverride) -> EventOverride) {
        val all = allOverrides().toMutableMap()
        val next = change(all[occurrenceId] ?: EventOverride())
        if (next.isEmpty) all.remove(occurrenceId) else all[occurrenceId] = next
        persist(all)
    }

    private fun allOverrides(): Map<String, EventOverride> =
        store.getString(KEY_OVERRIDES)
            ?.let { runCatching { json.decodeFromString(overridesSerializer, it) }.getOrNull() }
            ?: emptyMap()

    private fun persist(overrides: Map<String, EventOverride>) =
        store.putString(KEY_OVERRIDES, if (overrides.isEmpty()) null else json.encodeToString(overridesSerializer, overrides))

    companion object {
        const val KEY_DEFAULT_OFFSET = "defaultAlarmOffset"
        const val KEY_RING_DECLINED = "ringDeclinedEvents"
        const val KEY_SNOOZE = "defaultSnoozeMinutes"
        const val KEY_OVERRIDES = "eventOverrides"
        const val KEY_DISABLED_CALENDARS = "disabledCalendarIds"
        const val KEY_COUNTDOWN = "countdownLeadMinutes"
        const val KEY_ACCENT = "accent"
        const val KEY_APPEARANCE = "appearance"
        const val KEY_VIBRATE = "vibrateInsteadOfRinging"
    }
}

package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.SetSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import java.time.Instant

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
    private val decisionsSerializer = MapSerializer(String.serializer(), SmartArmingDecision.serializer())
    private val seriesSerializer = MapSerializer(String.serializer(), SeriesOverride.serializer())

    var defaultOffset: AlarmOffset
        get() = store.getString(KEY_DEFAULT_OFFSET)?.let(AlarmOffset::fromRaw) ?: AlarmOffset.NO_ALARM
        set(value) = store.putString(KEY_DEFAULT_OFFSET, value.rawValue)

    var ringDeclinedEvents: Boolean
        get() = store.getBoolean(KEY_RING_DECLINED, false)
        set(value) = store.putBoolean(KEY_RING_DECLINED, value)

    /** Settings → Alarms → Pause all alarms: when the pause ends. Withholds rings only. */
    var pausedUntil: Instant?
        get() = store.getString(KEY_PAUSED_UNTIL)?.toLongOrNull()?.let(Instant::ofEpochMilli)
        set(value) = store.putString(KEY_PAUSED_UNTIL, value?.toEpochMilli()?.toString())

    var snooze: SnoozeDuration
        get() = store.getString(KEY_SNOOZE)?.toIntOrNull()?.let(SnoozeDuration::fromMinutes) ?: SnoozeDuration.FIVE
        set(value) = store.putString(KEY_SNOOZE, value.minutes.toString())

    /** Settings → Alarms → Ring again if unanswered. */
    var reRing: ReRing.Option
        get() = store.getString(ReRing.KEY)?.toIntOrNull()?.let(ReRing.Option::fromMinutes) ?: ReRing.Option.DEFAULT
        set(value) = store.putString(ReRing.KEY, value.minutes.toString())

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

    /** Settings → Alarms → Sound. */
    var alarmSound: AlarmSound
        get() = AlarmSound.fromId(store.getString(KEY_ALARM_SOUND))
        set(value) = store.putString(KEY_ALARM_SOUND, if (value == AlarmSound.SYSTEM) null else value.id)

    /** The tone picked for [AlarmSound.PHONE], a content URI. */
    var alarmSoundUri: String?
        get() = store.getString(KEY_ALARM_SOUND_URI)
        set(value) = store.putString(KEY_ALARM_SOUND_URI, value)

    /** Vibrate instead of ringing while Do Not Disturb is on: Android's stand-in for the iOS Focus filter. */
    var vibrateDuringDnd: Boolean
        get() = store.getBoolean(KEY_VIBRATE_DND, false)
        set(value) = store.putBoolean(KEY_VIBRATE_DND, value)

    /** Tint the countdown and ring notifications with the event's calendar colour instead of the accent. */
    var useCalendarColor: Boolean
        get() = store.getBoolean(KEY_CALENDAR_COLOR, false)
        set(value) = store.putBoolean(KEY_CALENDAR_COLOR, value)

    /** Tips already seen or acted on, by [Tip.key]. */
    var tipsDone: Set<String>
        get() = stringSet(KEY_TIPS_DONE)
        set(value) = putStringSet(KEY_TIPS_DONE, value)

    var tipsSeeded: Boolean
        get() = store.getBoolean(KEY_TIPS_SEEDED, false)
        set(value) = store.putBoolean(KEY_TIPS_SEEDED, value)

    /** Whether anything was ever saved: a returning user skips the first-run tips. */
    val hasSavedPreferences: Boolean
        get() = listOf(KEY_DEFAULT_OFFSET, KEY_OVERRIDES, KEY_SNOOZE, KEY_DISABLED_CALENDARS, KEY_ACCENT).any { store.getString(it) != null }

    /** The occurrences seen at the last sync, so a moved meeting can keep its alarm. */
    var lastSyncedOccurrences: List<EventContinuity.Occurrence>
        get() = store.getString(KEY_LAST_SYNCED)
            ?.let { runCatching { json.decodeFromString(ListSerializer(EventContinuity.Occurrence.serializer()), it) }.getOrNull() }
            ?: emptyList()
        set(value) = store.putString(KEY_LAST_SYNCED, json.encodeToString(ListSerializer(EventContinuity.Occurrence.serializer()), value))

    /** Settings → Alarms → Tell me when an alarm moves. On unless turned off; iOS uses the same key. */
    var notifyAlarmChanges: Boolean
        get() = store.getBoolean(KEY_NOTIFY_ALARM_CHANGES, true)
        set(value) = store.putBoolean(KEY_NOTIFY_ALARM_CHANGES, value)

    /** The rings last scheduled, for the next sync to compare against. Null until the first sync. */
    var alarmChangeBaseline: List<AlarmChangeSummary.Ring>?
        get() = store.getString(KEY_ALARM_CHANGE_BASELINE)
            ?.let { runCatching { json.decodeFromString(ListSerializer(AlarmChangeSummary.Ring.serializer()), it) }.getOrNull() }
        set(value) = store.putString(
            KEY_ALARM_CHANGE_BASELINE,
            value?.let { json.encodeToString(ListSerializer(AlarmChangeSummary.Ring.serializer()), it) },
        )

    /** Deny list: a calendar added later shows up and rings. Fail open. */
    var disabledCalendarIds: Set<String>
        get() = stringSet(KEY_DISABLED_CALENDARS)
        set(value) = putStringSet(KEY_DISABLED_CALENDARS, value)

    var calendarSelection: CalendarSelection
        get() = CalendarSelection(disabledCalendarIds, stringSet(KEY_HIDDEN_CALENDARS_ON))
        set(value) {
            disabledCalendarIds = value.disabled
            putStringSet(KEY_HIDDEN_CALENDARS_ON, value.hiddenOn)
        }

    private fun stringSet(key: String): Set<String> =
        store.getString(key)?.let { runCatching { json.decodeFromString(SetSerializer(String.serializer()), it) }.getOrNull() } ?: emptySet()

    private fun putStringSet(key: String, value: Set<String>) =
        store.putString(key, if (value.isEmpty()) null else json.encodeToString(SetSerializer(String.serializer()), value))

    /** The stored choice: the occurrence's own, else its armed series', else the default. */
    fun alarmOffsets(occurrenceId: String, seriesId: String? = null): List<AlarmOffset> =
        SeriesArming.offsets(ownAlarmOffsets(occurrenceId), seriesOffsets(seriesId), defaultOffsetsForNewEvents())

    /** Null when the occurrence follows its series or the default; empty when turned off. */
    private fun ownAlarmOffsets(occurrenceId: String): List<AlarmOffset>? {
        val override = allOverrides()[occurrenceId] ?: return null
        override.alarmOffsets?.let { raw -> return raw.mapNotNull(AlarmOffset::fromRaw) }
        return if (override.copy(ringWhenDeclined = null) != EventOverride()) emptyList() else null
    }

    /** What actually rings: stored or default offsets after the declined-meeting rule, then what smart arming decided. */
    fun effectiveAlarmOffsets(occurrenceId: String, isDeclined: Boolean, seriesId: String? = null): List<AlarmOffset> =
        SmartArming.offsets(
            baseAlarmOffsets(occurrenceId, isDeclined, seriesId),
            smartArmingEffect(occurrenceId, isDeclined, seriesId),
            autoOffset = defaultOffset.enablingFallback,
        )

    /** What rings without the model. */
    private fun baseAlarmOffsets(occurrenceId: String, isDeclined: Boolean, seriesId: String?): List<AlarmOffset> =
        DeclinedEventPolicy.offsets(
            alarmOffsets(occurrenceId, seriesId),
            isDeclined = isDeclined,
            ringDeclinedEvents = ringDeclinedEvents,
            armedByHand = allOverrides()[occurrenceId]?.ringWhenDeclined == true,
        )

    /** Settings → Alarms → Smart arming. Same key as iOS. */
    var smartArmingEnabled: Boolean
        get() = store.getBoolean(SmartArming.KEY_ENABLED, false)
        set(value) = store.putBoolean(SmartArming.KEY_ENABLED, value)

    /** The model's answers, kept apart from the user's own choices in the overrides. */
    var smartArmingDecisions: Map<String, SmartArmingDecision>
        get() = store.getString(SmartArming.KEY_DECISIONS)
            ?.let { runCatching { json.decodeFromString(decisionsSerializer, it) }.getOrNull() }
            ?: emptyMap()
        set(value) = store.putString(SmartArming.KEY_DECISIONS, if (value.isEmpty()) null else json.encodeToString(decisionsSerializer, value))

    var smartArmingExamples: List<SmartArmingExample>
        get() = store.getString(SmartArming.KEY_EXAMPLES)
            ?.let { runCatching { json.decodeFromString(ListSerializer(SmartArmingExample.serializer()), it) }.getOrNull() }
            ?: emptyList()
        set(value) = store.putString(SmartArming.KEY_EXAMPLES, json.encodeToString(ListSerializer(SmartArmingExample.serializer()), value))

    var smartArmingRules: List<String>
        get() = store.getString(SmartArming.KEY_RULES)
            ?.let { runCatching { json.decodeFromString(ListSerializer(String.serializer()), it) }.getOrNull() }
            ?: emptyList()
        set(value) = store.putString(SmartArming.KEY_RULES, json.encodeToString(ListSerializer(String.serializer()), value))

    private fun smartArmingEffect(occurrenceId: String, isDeclined: Boolean, seriesId: String?): SmartArmingEffect =
        SmartArming.effect(hasUserChoice(occurrenceId, seriesId), isDeclined, smartArmingEnabled, smartArmingDecisions[occurrenceId])

    /** The model's answer, only while it is what decides: an alarm it rings, or a default alarm it left off. */
    fun smartArmingMark(occurrenceId: String, isDeclined: Boolean, seriesId: String? = null): SmartArmingMark? {
        val decision = smartArmingDecisions[occurrenceId] ?: return null
        val decides = when (smartArmingEffect(occurrenceId, isDeclined, seriesId)) {
            SmartArmingEffect.NONE -> false
            SmartArmingEffect.ARMED -> true
            SmartArmingEffect.SILENCED -> baseAlarmOffsets(occurrenceId, isDeclined, seriesId).isNotEmpty()
        }
        return if (decides) SmartArmingMark(decision.arm, decision.reason) else null
    }

    /** The earliest ring without the model, for choosing what to ask it about. */
    fun leadWithoutModelSeconds(occurrenceId: String, isDeclined: Boolean, seriesId: String? = null): Long? =
        baseAlarmOffsets(occurrenceId, isDeclined, seriesId).maxOfOrNull { it.leadSeconds }

    /** Arming a series is the user's choice for each occurrence in it, so smart arming stays out. */
    fun hasUserChoice(occurrenceId: String, seriesId: String?): Boolean =
        hasOverride(occurrenceId) || seriesOffsets(seriesId) != null

    /** The armed series' offsets, or null when the series is not armed. */
    fun seriesOffsets(seriesId: String?): List<AlarmOffset>? {
        val stored = seriesId?.let { allSeriesOverrides()[it] } ?: return null
        return stored.alarmOffsets.mapNotNull(AlarmOffset::fromRaw).ifEmpty { null }
    }

    fun isSkippedInSeries(occurrenceId: String, seriesId: String?): Boolean =
        SeriesArming.isSkipped(ownAlarmOffsets(occurrenceId), seriesOffsets(seriesId))

    /**
     * "Every occurrence" on arms the series with [current] (the default when empty) and has this
     * occurrence follow it. Off ("Only this one") disarms the series and keeps this occurrence's
     * alarms as its own.
     */
    fun setSeriesArmed(armed: Boolean, occurrenceId: String, seriesId: String, current: List<AlarmOffset>, now: Instant = Instant.now()) {
        val all = allSeriesOverrides().toMutableMap()
        if (armed) {
            val offsets = current.filter { it.isSchedulable }.distinct().ifEmpty { listOf(defaultOffset.enablingFallback) }
            all[seriesId] = SeriesOverride(offsets.map(AlarmOffset::rawValue), now.epochSecond)
            persistSeries(all)
            followSeries(occurrenceId)
        } else {
            val following = ownAlarmOffsets(occurrenceId) == null
            all.remove(seriesId)
            persistSeries(all)
            if (following && current.isNotEmpty()) setAlarmOffsets(current, occurrenceId)
        }
    }

    /** Re-arms a skipped occurrence of an armed series by handing it back to the series. */
    fun rearmInSeries(occurrenceId: String, seriesId: String?): Boolean {
        if (seriesOffsets(seriesId) == null) return false
        val own = ownAlarmOffsets(occurrenceId)
        if (own != null && own.isNotEmpty()) return false
        followSeries(occurrenceId)
        return true
    }

    /** Clears the occurrence's own alarms so it follows its series; the declined flag stays. */
    fun followSeries(occurrenceId: String) = update(occurrenceId) { it.copy(alarmOffsets = null, pausedAlarmOffsets = null) }

    /** Called after every sync with the series it returned. See [SeriesArming.refreshed]. */
    fun recordSeenSeries(seen: Set<String>, now: Instant) {
        val stored = allSeriesOverrides()
        if (stored.isEmpty()) return
        val refreshed = SeriesArming.refreshed(stored, seen, now)
        if (refreshed != stored) persistSeries(refreshed)
    }

    private fun allSeriesOverrides(): Map<String, SeriesOverride> =
        store.getString(KEY_SERIES_OVERRIDES)
            ?.let { runCatching { json.decodeFromString(seriesSerializer, it) }.getOrNull() }
            ?: emptyMap()

    private fun persistSeries(overrides: Map<String, SeriesOverride>) =
        store.putString(KEY_SERIES_OVERRIDES, if (overrides.isEmpty()) null else json.encodeToString(seriesSerializer, overrides))

    fun recordSmartArmingChoice(title: String, armed: Boolean) {
        if (!smartArmingEnabled) return
        smartArmingExamples = SmartArming.recording(SmartArmingExample(title, armed), smartArmingExamples)
    }

    fun setAlarmOffsets(offsets: List<AlarmOffset>, occurrenceId: String) {
        val unique = offsets.filter { it.isSchedulable }.distinct()
        update(occurrenceId) { it.copy(alarmOffsets = unique.map(AlarmOffset::rawValue)) }
    }

    fun markArmedByHandWhileDeclined(occurrenceId: String) = update(occurrenceId) { it.copy(ringWhenDeclined = true) }

    fun hasPausedAlarms(occurrenceId: String): Boolean = !allOverrides()[occurrenceId]?.pausedAlarmOffsets.isNullOrEmpty()

    fun pauseAlarms(occurrenceId: String, seriesId: String? = null) {
        val current = alarmOffsets(occurrenceId, seriesId)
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

    /**
     * The list's square: arm with paused or default offsets, or pause what is armed. In an armed
     * series, off skips this occurrence and on hands it back to the series.
     */
    fun toggleArmed(occurrenceId: String, isDeclined: Boolean, seriesId: String? = null) {
        if (effectiveAlarmOffsets(occurrenceId, isDeclined, seriesId).isNotEmpty()) {
            pauseAlarms(occurrenceId, seriesId)
            return
        }
        if (!rearmInSeries(occurrenceId, seriesId)) resumeAlarms(occurrenceId)
        if (isDeclined) markArmedByHandWhileDeclined(occurrenceId)
    }

    fun hasOverride(occurrenceId: String): Boolean = occurrenceId in allOverrides()

    /** Hands each setting to the occurrence it moved to (iOS `moveOverrides`). A target with its own setting keeps it. */
    fun moveOverrides(moves: Map<String, String>) {
        if (moves.isEmpty()) return
        val all = allOverrides().toMutableMap()
        for ((from, to) in moves) {
            if (to in all) continue
            all.remove(from)?.let { all[to] = it }
        }
        persist(all)
    }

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
        /** Same key as iOS. */
        const val KEY_SERIES_OVERRIDES = "calarm.seriesOverrides"
        const val KEY_DISABLED_CALENDARS = "disabledCalendarIds"
        const val KEY_HIDDEN_CALENDARS_ON = "hiddenCalendarIdsOn"
        const val KEY_COUNTDOWN = "countdownLeadMinutes"
        const val KEY_ACCENT = "accent"
        const val KEY_APPEARANCE = "appearance"
        const val KEY_VIBRATE = "vibrateInsteadOfRinging"
        const val KEY_VIBRATE_DND = "vibrateDuringDoNotDisturb"
        /** Same key and ids as iOS. */
        const val KEY_ALARM_SOUND = "calarm.alarm.sound"
        const val KEY_ALARM_SOUND_URI = "calarm.alarm.soundUri"
        const val KEY_CALENDAR_COLOR = "useCalendarColorInCountdown"
        const val KEY_TIPS_DONE = "tipsDone"
        const val KEY_TIPS_SEEDED = "tipsSeeded"
        const val KEY_LAST_SYNCED = "lastSyncedOccurrences"
        /** Same key as iOS; epoch milliseconds here, seconds there. */
        const val KEY_PAUSED_UNTIL = "calarm.alarm.pausedUntil"
        const val KEY_NOTIFY_ALARM_CHANGES = "calarm.alarm.notifyAlarmChanges"
        const val KEY_ALARM_CHANGE_BASELINE = "alarmChangeBaseline"
    }
}

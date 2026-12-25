package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

/** Mirrors iOS SeriesArmingTests: precedence, identity, pruning, and the stored paths. */
class SeriesArmingTest {
    private val prefs = EventAlarmPreferences(InMemoryStore())
    private val series = "android:1:42"
    private val day = Duration.ofDays(1).seconds

    private fun id(dayIndex: Int, shiftSeconds: Long = 0) = OccurrenceId.of("42", NOW.plusSeconds(dayIndex * day + shiftSeconds)).rawValue

    private fun rings(occurrenceId: String, declined: Boolean = false) = prefs.effectiveAlarmOffsets(occurrenceId, declined, series)

    private fun armSeries(offsets: List<AlarmOffset>) {
        prefs.setAlarmOffsets(offsets, id(0))
        prefs.setSeriesArmed(true, id(0), series, prefs.effectiveAlarmOffsets(id(0), false, series), NOW)
    }

    // Precedence

    @Test fun ownChoiceBeatsSeriesBeatsDefault() {
        assertEquals(listOf("5"), SeriesArming.offsets(listOf("5"), listOf("10"), listOf("30")))
        assertEquals(listOf("10"), SeriesArming.offsets(null, listOf("10"), listOf("30")))
        assertEquals(listOf("30"), SeriesArming.offsets(null, null, listOf("30")))
    }

    @Test fun explicitNoAlarmSkipsOnlyThatOccurrence() {
        assertEquals(emptyList<String>(), SeriesArming.offsets(emptyList(), listOf("10"), listOf("30")))
        assertTrue(SeriesArming.isSkipped(emptyList<String>(), listOf("10")))
        assertFalse(SeriesArming.isSkipped(null, listOf("10")))
        assertFalse("off without a series is plain off", SeriesArming.isSkipped(emptyList<String>(), null))
    }

    @Test fun emptySeriesIsNotArmed() {
        assertEquals(listOf("30"), SeriesArming.offsets(null, emptyList(), listOf("30")))
        assertEquals(SeriesArming.Source.FALLBACK, SeriesArming.source(hasOwnChoice = false, seriesArmed = false))
    }

    // Identity

    @Test fun seriesIdsComeFromTheRuleOrTheOriginalEvent() {
        assertEquals("android:3:42", SeriesArming.androidSeriesId("3", 42, hasRule = true, originalId = null))
        assertEquals("android:3:40", SeriesArming.androidSeriesId("3", 42, hasRule = false, originalId = "40"))
        assertNull(SeriesArming.androidSeriesId("3", 42, hasRule = false, originalId = null))
    }

    // Pruning

    @Test fun seenSeriesIsKeptAndTouched() {
        val stored = mapOf("android:1:1" to SeriesOverride(listOf("tenMinutes"), NOW.epochSecond - 90 * day))
        assertEquals(NOW.epochSecond, SeriesArming.refreshed(stored, setOf("android:1:1"), NOW)["android:1:1"]?.lastSeen)
    }

    @Test fun unseenSeriesIsKeptForOverAYearThenDropped() {
        val stored = mapOf(
            "recent" to SeriesOverride(listOf("tenMinutes"), NOW.epochSecond - 366 * day),
            "stale" to SeriesOverride(listOf("tenMinutes"), NOW.epochSecond - 401 * day),
        )
        assertEquals(setOf("recent"), SeriesArming.refreshed(stored, emptySet(), NOW).keys)
    }

    // Stored paths

    @Test fun armingTheSeriesArmsEveryOccurrenceWithTheCurrentOffsets() {
        armSeries(listOf(AlarmOffset.FIVE_MINUTES, AlarmOffset.THIRTY_MINUTES))
        listOf(0, 1, 7).forEach { assertEquals(setOf(AlarmOffset.FIVE_MINUTES, AlarmOffset.THIRTY_MINUTES), rings(id(it)).toSet()) }
        assertFalse("the arming occurrence follows the series", prefs.hasOverride(id(0)))
    }

    @Test fun armingFromAnUnarmedOccurrenceUsesTheDefault() {
        prefs.setSeriesArmed(true, id(0), series, emptyList(), NOW)
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), rings(id(1)))
    }

    @Test fun seriesArmedWithOneOccurrenceSkipped() {
        armSeries(listOf(AlarmOffset.TEN_MINUTES))

        prefs.toggleArmed(id(1), isDeclined = false, seriesId = series)

        assertEquals(emptyList<AlarmOffset>(), rings(id(1)))
        assertTrue(prefs.isSkippedInSeries(id(1), series))
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), rings(id(0)))
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), rings(id(2)))

        prefs.toggleArmed(id(1), isDeclined = false, seriesId = series)

        assertEquals("re-armed with the series", listOf(AlarmOffset.TEN_MINUTES), rings(id(1)))
        assertFalse(prefs.isSkippedInSeries(id(1), series))
        assertFalse(prefs.hasOverride(id(1)))
    }

    @Test fun occurrenceArmedDifferentlyKeepsItsOwnOffsets() {
        armSeries(listOf(AlarmOffset.TEN_MINUTES))

        prefs.setAlarmOffsets(rings(id(2)) + AlarmOffset.SIXTY_MINUTES, id(2))

        assertEquals(setOf(AlarmOffset.TEN_MINUTES, AlarmOffset.SIXTY_MINUTES), rings(id(2)).toSet())
        assertEquals("the rest of the series is untouched", listOf(AlarmOffset.TEN_MINUTES), rings(id(1)))
    }

    @Test fun movedOccurrenceCarriesItsOwnSettingAndTheSeriesStillApplies() {
        armSeries(listOf(AlarmOffset.TEN_MINUTES))
        prefs.setAlarmOffsets(listOf(AlarmOffset.TEN_MINUTES, AlarmOffset.SIXTY_MINUTES), id(1))
        val occurrence = { occurrenceId: String ->
            val start = OccurrenceId.parse(occurrenceId)!!.startEpochSeconds
            EventContinuity.Occurrence(occurrenceId, "Standup", start, start + 1800)
        }
        val movedTo = occurrence(id(1, 3600))
        val otherMove = occurrence(id(2, 1800))

        val moves = EventContinuity.carriedSettings(listOf(occurrence(id(1))), listOf(movedTo, otherMove), listOf(movedTo, otherMove), NOW)
        assertEquals(mapOf(id(1) to movedTo.id), moves)
        prefs.moveOverrides(moves)

        assertEquals(setOf(AlarmOffset.TEN_MINUTES, AlarmOffset.SIXTY_MINUTES), rings(movedTo.id).toSet())
        assertEquals("a moved occurrence with no setting of its own rings with the series", listOf(AlarmOffset.TEN_MINUTES), rings(otherMove.id))
    }

    @Test fun declinedOccurrenceInAnArmedSeriesStaysSilentUntilArmedByHand() {
        armSeries(listOf(AlarmOffset.TEN_MINUTES))
        assertEquals(emptyList<AlarmOffset>(), rings(id(3), declined = true))
        assertFalse("declined, not skipped", prefs.isSkippedInSeries(id(3), series))

        prefs.toggleArmed(id(3), isDeclined = true, seriesId = series)

        assertEquals("armed by hand, it rings with the series", listOf(AlarmOffset.TEN_MINUTES), rings(id(3), declined = true))
    }

    @Test fun declinedOccurrenceRingsWithTheSeriesWhenDeclinedMeetingsRing() {
        armSeries(listOf(AlarmOffset.TEN_MINUTES))
        prefs.ringDeclinedEvents = true
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), rings(id(3), declined = true))
    }

    @Test fun onlyThisOneDisarmsTheSeriesButKeepsThisOccurrence() {
        armSeries(listOf(AlarmOffset.FIVE_MINUTES))
        prefs.toggleArmed(id(2), isDeclined = false, seriesId = series)

        prefs.setSeriesArmed(false, id(0), series, rings(id(0)), NOW)

        assertEquals(listOf(AlarmOffset.FIVE_MINUTES), rings(id(0)))
        assertEquals("back to the default, No alarm", emptyList<AlarmOffset>(), rings(id(1)))
        assertEquals(emptyList<AlarmOffset>(), rings(id(2)))
        assertNull(prefs.seriesOffsets(series))
    }

    @Test fun seriesArmIsAUserChoiceForSmartArming() {
        armSeries(listOf(AlarmOffset.TEN_MINUTES))
        assertTrue(prefs.hasUserChoice(id(9), series))
        assertFalse(prefs.hasUserChoice("other_1", null))
    }

    @Test fun syncKeepsASeriesWhileItAppearsAndDropsItAfterOverAYearAway() {
        armSeries(listOf(AlarmOffset.TEN_MINUTES))
        val later = NOW.plus(Duration.ofDays(60))

        prefs.recordSeenSeries(setOf(series), later)
        assertNotNull(prefs.seriesOffsets(series))

        prefs.recordSeenSeries(emptySet(), later.plus(Duration.ofDays(399)))
        assertNotNull(prefs.seriesOffsets(series))

        prefs.recordSeenSeries(emptySet(), later.plus(Duration.ofDays(401)))
        assertNull(prefs.seriesOffsets(series))
    }

    @Test fun skippedOccurrenceReadsSkippedOnTheBoard() {
        assertEquals("skipped", DepartureBoard.rowLabel(event(offsets = emptyList()).copy(skippedInSeries = true), NOW))
        assertEquals("off", DepartureBoard.rowLabel(event(offsets = emptyList()), NOW))
    }
}

package com.calarmapp.calarm.core

import com.calarmapp.calarm.core.AlarmChangeSummary.Change
import com.calarmapp.calarm.core.AlarmChangeSummary.Kind
import com.calarmapp.calarm.core.AlarmChangeSummary.Notice
import com.calarmapp.calarm.core.AlarmChangeSummary.Ring
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Instant

/** Mirrors iOS `AlarmChangeSummaryTests`. */
class AlarmChangeSummaryTest {
    private fun ring(id: String, title: String = "Standup", inSeconds: Long, kind: Kind = Kind.EVENT) =
        Ring(id, title, NOW.epochSecond + inSeconds, kind)

    private fun changes(previous: List<Ring>, current: List<Ring>, moved: Map<String, String> = emptyMap()) =
        AlarmChangeSummary.changes(previous, current, moved, NOW)

    private fun at(seconds: Long): Instant = NOW.plusSeconds(seconds)

    private val time = { i: Instant -> "+${(i.epochSecond - NOW.epochSecond) / 60}m" }

    @Test fun unchangedRingIsNoChange() {
        assertEquals(emptyList<Change>(), changes(listOf(ring("a", inSeconds = 3600)), listOf(ring("a", inSeconds = 3600))))
    }

    @Test fun ringMovedUnderSameIdIsReported() {
        assertEquals(
            listOf(Change.Moved("Standup", at(3600), at(5400))),
            changes(listOf(ring("a", inSeconds = 3600)), listOf(ring("a", inSeconds = 5400))),
        )
    }

    @Test fun ringMovedUnderNewIdFollowsContinuityMapping() {
        assertEquals(
            listOf(Change.Moved("Standup", at(3600), at(5400))),
            changes(listOf(ring("a", inSeconds = 3600)), listOf(ring("b", "Renamed", inSeconds = 5400)), mapOf("a" to "b")),
        )
    }

    @Test fun defaultArmedMeetingUnderNewIdMatchesBySameTitleWithinADay() {
        assertEquals(
            listOf(Change.Moved("Standup", at(3600), at(7200))),
            changes(listOf(ring("a", inSeconds = 3600)), listOf(ring("b", inSeconds = 7200))),
        )
    }

    @Test fun titleMatchIgnoresOccurrencesThatWereAlreadyThere() {
        val tomorrow = ring("tomorrow", inSeconds = 3600 + 86_000)
        assertEquals(
            listOf(Change.Removed("Standup", at(3600))),
            changes(listOf(ring("a", inSeconds = 3600), tomorrow), listOf(tomorrow)),
        )
    }

    @Test fun removedMeetingIsReported() {
        assertEquals(
            listOf(Change.Removed("Standup", at(3600))),
            changes(
                listOf(ring("a", inSeconds = 3600), ring("b", "Review", inSeconds = 7200)),
                listOf(ring("b", "Review", inSeconds = 7200)),
            ),
        )
    }

    @Test fun meetingStillThereButNoLongerRingingIsRemoved() {
        assertEquals(listOf(Change.Removed("Standup", at(3600))), changes(listOf(ring("a", inSeconds = 3600)), emptyList()))
    }

    @Test fun meetingMovedSoItsRingIsPastIsRemoved() {
        assertEquals(
            listOf(Change.Removed("Standup", at(3600))),
            changes(listOf(ring("a", inSeconds = 3600)), listOf(ring("a", inSeconds = -60))),
        )
    }

    @Test fun ringAlreadyPastIsIgnored() {
        assertEquals(emptyList<Change>(), changes(listOf(ring("a", inSeconds = -60)), emptyList()))
        assertEquals(emptyList<Change>(), changes(listOf(ring("a", inSeconds = -60)), listOf(ring("a", inSeconds = 3600))))
    }

    @Test fun shiftUnderAMinuteIsIgnored() {
        assertEquals(
            emptyList<Change>(),
            changes(listOf(ring("a", inSeconds = 3600)), listOf(ring("b", inSeconds = 3630)), mapOf("a" to "b")),
        )
    }

    @Test fun shiftOfExactlyAMinuteIsReported() {
        assertEquals(
            listOf(Change.Moved("Standup", at(3600), at(3660))),
            changes(listOf(ring("a", inSeconds = 3600)), listOf(ring("a", inSeconds = 3660))),
        )
    }

    @Test fun testAlarmsAndSnoozesAreIgnored() {
        val previous = listOf(ring("test", "Test alarm", inSeconds = 10, kind = Kind.TEST), ring("a", inSeconds = 120, kind = Kind.SNOOZE))
        assertEquals(emptyList<Change>(), changes(previous, emptyList()))
    }

    @Test fun meetingWithTwoAlarmsIsOneChange() {
        assertEquals(
            listOf(Change.Moved("Standup", at(3000), at(4800))),
            changes(
                listOf(ring("a", inSeconds = 3000), ring("a", inSeconds = 3600)),
                listOf(ring("a", inSeconds = 4800), ring("a", inSeconds = 5400)),
            ),
        )
    }

    @Test fun changesAreInOldRingOrder() {
        assertEquals(
            listOf(Change.Removed("Standup", at(3600)), Change.Removed("Review", at(7200))),
            changes(listOf(ring("b", "Review", inSeconds = 7200), ring("a", inSeconds = 3600)), emptyList()),
        )
    }

    @Test fun oneMovedChangeIsTheWholeNotice() {
        assertEquals(
            Notice("Standup moved: now rings +40m (was +10m)", emptyList()),
            AlarmChangeSummary.notice(listOf(Change.Moved("Standup", at(600), at(2400))), time),
        )
    }

    @Test fun oneRemovedChangeIsTheWholeNotice() {
        assertEquals(
            Notice("Standup removed: it will not ring", emptyList()),
            AlarmChangeSummary.notice(listOf(Change.Removed("Standup", at(600))), time),
        )
    }

    @Test fun severalChangesAreCountedWithALineEach() {
        val notice = AlarmChangeSummary.notice(
            listOf(
                Change.Moved("Standup", at(600), at(2400)),
                Change.Removed("Review", at(1200)),
                Change.Removed("1:1", at(1800)),
            ),
            time,
        )
        assertEquals(
            Notice(
                "3 alarms changed",
                listOf("Standup moved: now rings +40m (was +10m)", "Review removed: it will not ring", "1:1 removed: it will not ring"),
            ),
            notice,
        )
    }

    @Test fun noChangesIsNoNotice() {
        assertNull(AlarmChangeSummary.notice(emptyList(), time))
    }
}

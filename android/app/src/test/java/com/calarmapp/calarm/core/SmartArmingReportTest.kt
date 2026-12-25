package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset
import java.util.Locale

/** The words behind Smart arming's status; mirrors CalarmTests/SmartArmingReportTests.swift. */
class SmartArmingReportTest {
    private val now = Instant.ofEpochSecond(1_800_000_000)

    private fun candidate(id: String, hours: Long = 3, mine: Boolean = false, declined: Boolean = false, lead: Long? = null, busy: Boolean = false) =
        SmartArmingCandidate(SmartArmingInput(id, id, "Personal", now.plusSeconds(hours * 3600), 30, isBusyOnly = busy), mine, declined, lead)

    private fun decision(candidate: SmartArmingCandidate, arm: Boolean, reason: String, key: String? = null, at: Long? = null) =
        candidate.input.occurrenceId to SmartArmingDecision(arm, reason, key ?: SmartArming.inputKey(candidate.input), at, maySilence = true)

    private fun make(candidates: List<SmartArmingCandidate>, decisions: Map<String, SmartArmingDecision> = emptyMap(), default: Boolean = false) =
        SmartArmingReport.make(candidates, decisions, default, now, ZoneOffset.UTC, Locale.US)

    @Test fun aDefaultAlarmLeavesTheModelDeciding() {
        val report = make(listOf(candidate("a", lead = 60), candidate("b", lead = 60)), default = true)
        assertEquals("2 not checked yet (default alarm rings)", report.status)
    }

    @Test fun nothingToDecideSaysWhoDecided() {
        val report = make(listOf(candidate("a", mine = true, lead = 600), candidate("b", mine = true), candidate("c", declined = true), candidate("d", lead = 60, busy = true)))
        assertEquals("Nothing to decide: 2 set by you · 1 declined · 1 only “busy” (default alarm rings)", report.status)
    }

    @Test fun noEventsInTheWindow() {
        assertEquals("Nothing to decide: no events in the next 7 days.", make(listOf(candidate("late", hours = 24 * 8), candidate("past", hours = -1))).status)
    }

    @Test fun decisionsAreCountedAndListedSoonestFirst() {
        val a = candidate("a", hours = 5)
        val b = candidate("b", hours = 2)
        val changed = candidate("changed", hours = 1)
        val mine = candidate("mine", mine = true)
        val report = make(
            listOf(a, b, changed, mine),
            mapOf(
                decision(a, true, "client call", at = 1_800_000_000),
                decision(b, false, "errand", at = 1_799_990_000),
                decision(changed, false, "stale", key = "old"),
                decision(mine, true, "yours now"),
            ),
            default = true,
        )
        assertEquals(listOf("b", "a"), report.items.map { it.id })
        assertEquals(listOf("b, left off: errand", "a, armed: client call"), report.items.map { it.spoken })
        assertTrue(report.status, report.status.startsWith("1 armed · 1 left off · 1 not checked yet (default alarm rings) · checked Fri"))
    }

    @Test fun eventNoteHasTheWholeReason() {
        assertEquals("Armed by smart arming: Travel departure with hard deadline", SmartArmingReport.eventNote(SmartArmingMark(true, "Travel departure with hard deadline")))
        assertEquals("Left off by smart arming: errand", SmartArmingReport.eventNote(SmartArmingMark(false, "errand")))
    }

    @Test fun answersSavedBeforeTheTimeWasKeptStillLoad() {
        val store = InMemoryStore()
        store.putString(SmartArming.KEY_DECISIONS, """{"a_1":{"arm":true,"reason":"1:1","inputKey":"k"}}""")
        assertEquals(SmartArmingDecision(true, "1:1", "k"), EventAlarmPreferences(store).smartArmingDecisions["a_1"])
    }
}

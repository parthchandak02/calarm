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

    private fun make(candidates: List<SmartArmingCandidate>, decisions: Map<String, SmartArmingDecision> = emptyMap(), default: String? = null) =
        SmartArmingReport.make(candidates, decisions, default, now, ZoneOffset.UTC, Locale.US)

    @Test fun aDefaultAlarmLeavesTheModelDeciding() {
        val report = make(listOf(candidate("a", lead = 60), candidate("b", lead = 60)), default = "1 minute before")
        assertEquals(
            "Still to check: 2 events in the next 7 days, the next time CALarm syncs while open. Until then your default alarm (1 minute before) rings.",
            report.status,
        )
    }

    @Test fun nothingToDecideSaysWhoDecided() {
        val report = make(listOf(candidate("a", mine = true, lead = 600), candidate("b", mine = true), candidate("c", declined = true), candidate("d", lead = 60, busy = true)))
        assertEquals("Nothing to decide. Of the 4 events in the next 7 days, 2 you set yourself, 1 you declined, 1 shared only as busy, so your default alarm rings.", report.status)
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
            default = "1 minute before",
        )
        assertEquals(listOf("b", "a"), report.items.map { it.id })
        assertEquals(listOf("Left off: errand", "Armed: client call"), report.items.map { it.detail })
        assertTrue(report.status, report.status.startsWith("Armed 1 and left 1 off, of the events in the next 7 days you haven’t set yourself. Still to check: 1 event in the next 7 days, the next time CALarm syncs while open. Until then your default alarm (1 minute before) rings. Last decision Fri"))
    }

    @Test fun eventNoteSaysWhenAndWhy() {
        assertEquals("Armed by smart arming: client call. Turn it off and it stays off.", SmartArmingReport.eventNote(SmartArmingMark(true, "client call")))
        val note = SmartArmingReport.eventNote(SmartArmingMark(false, "errand", 1_800_000_000), ZoneOffset.UTC, Locale.US)
        assertTrue(note, note.startsWith("Left off by smart arming Fri"))
        assertTrue(note, note.endsWith(": errand. It will not ring unless you add an alarm."))
    }

    @Test fun answersSavedBeforeTheTimeWasKeptStillLoad() {
        val store = InMemoryStore()
        store.putString(SmartArming.KEY_DECISIONS, """{"a_1":{"arm":true,"reason":"1:1","inputKey":"k"}}""")
        assertEquals(SmartArmingDecision(true, "1:1", "k"), EventAlarmPreferences(store).smartArmingDecisions["a_1"])
    }
}

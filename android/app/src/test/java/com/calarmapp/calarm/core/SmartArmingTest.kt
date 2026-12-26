package com.calarmapp.calarm.core

import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset

/**
 * While smart arming is on the model decides which events ring, but never over the user's own
 * choice or without a real answer; mirrors CalarmTests/SmartArmingTests.swift.
 */
class SmartArmingTest {
    private val prefs = EventAlarmPreferences(InMemoryStore())
    private val now = Instant.ofEpochSecond(1_800_000_000)

    private fun input(id: String, title: String = "Design review", hours: Long = 3, facts: MeetingFacts = MeetingFacts(), busy: Boolean = false) =
        SmartArmingInput(id, title, "Personal", now.plusSeconds(hours * 3600), 30, facts, busy)

    private fun candidate(id: String, hours: Long = 3, userChoice: Boolean = false, declined: Boolean = false, lead: Long? = null, busy: Boolean = false) =
        SmartArmingCandidate(input(id, hours = hours, busy = busy), userChoice, declined, lead)

    private fun arm(id: String, reason: String = "weekly 1:1") {
        prefs.smartArmingDecisions = prefs.smartArmingDecisions + (id to SmartArmingDecision(true, reason, "k"))
    }

    @Test fun aModelArmRingsTheDefaultOrTenMinutes() {
        prefs.smartArmingEnabled = true
        arm("a_1")
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), prefs.effectiveAlarmOffsets("a_1", false))
        assertEquals("weekly 1:1", prefs.smartArmingMark("a_1", false)?.rowText)
    }

    @Test fun nothingIsArmedWhileTheSettingIsOff() {
        arm("a_1")
        assertEquals(emptyList<AlarmOffset>(), prefs.effectiveAlarmOffsets("a_1", false))
        assertNull(prefs.smartArmingMark("a_1", false))
    }

    private fun skip(id: String, maySilence: Boolean? = true) {
        prefs.smartArmingDecisions = prefs.smartArmingDecisions + (id to SmartArmingDecision(false, "lunch", "k", maySilence = maySilence))
    }

    private fun rings(id: String) = prefs.effectiveAlarmOffsets(id, false)

    @Test fun theModelDecidesWhateverTheDefaultIs() {
        prefs.smartArmingEnabled = true
        prefs.defaultOffset = AlarmOffset.FIVE_MINUTES
        arm("yes_1")
        skip("no_1")
        assertEquals(listOf(AlarmOffset.FIVE_MINUTES), rings("yes_1"))
        assertEquals(emptyList<AlarmOffset>(), rings("no_1"))
        assertEquals("left off by smart arming: lunch", prefs.smartArmingMark("no_1", false)?.spoken)
        prefs.defaultOffset = AlarmOffset.NO_ALARM
        assertNull("nothing was left off", prefs.smartArmingMark("no_1", false))
    }

    @Test fun withoutARealAnswerTheDefaultRings() {
        prefs.smartArmingEnabled = true
        prefs.defaultOffset = AlarmOffset.FIVE_MINUTES
        skip("old_1", maySilence = null)
        skip("busy_1", maySilence = false)
        skip("no_1")
        val default = listOf(AlarmOffset.FIVE_MINUTES)
        assertEquals(default, rings("notasked_1"))
        assertEquals("saved when a skip changed nothing", default, rings("old_1"))
        assertEquals(default, rings("busy_1"))
        prefs.smartArmingDecisions = SmartArming.withoutSkips(prefs.smartArmingDecisions)
        assertEquals("the model was deleted", default, rings("no_1"))
        skip("no_1")
        prefs.smartArmingEnabled = false
        assertEquals(default, rings("no_1"))
    }

    @Test fun theUsersChoiceBeatsASkip() {
        prefs.smartArmingEnabled = true
        prefs.defaultOffset = AlarmOffset.FIVE_MINUTES
        skip("a_1")
        prefs.toggleArmed("a_1", isDeclined = false)
        assertEquals(listOf(AlarmOffset.FIVE_MINUTES), rings("a_1"))
        assertNull(prefs.smartArmingMark("a_1", false))
    }

    @Test fun anEditedEventRingsUntilItIsCheckedAgain() {
        val stored = mapOf(
            "a" to SmartArmingDecision(false, "", SmartArming.inputKey(input("a", title = "Focus time")), maySilence = true),
            "b" to SmartArmingDecision(true, "", "old"),
        )
        assertEquals(stored, SmartArming.droppingStaleSkips(stored, listOf(input("a", title = "Focus time"), input("b")), null))
        assertEquals(setOf("b"), SmartArming.droppingStaleSkips(stored, listOf(input("a", title = "Interview"), input("b")), null).keys)
    }

    @Test fun declinedMeetingsStaySilent() {
        prefs.smartArmingEnabled = true
        arm("a_1")
        assertEquals(emptyList<AlarmOffset>(), prefs.effectiveAlarmOffsets("a_1", true))
    }

    @Test fun disarmingByHandBeatsTheModel() {
        prefs.smartArmingEnabled = true
        arm("a_1")
        prefs.toggleArmed("a_1", isDeclined = false)
        assertEquals(emptyList<AlarmOffset>(), prefs.effectiveAlarmOffsets("a_1", false))
        assertNull(prefs.smartArmingMark("a_1", false))
    }

    @Test fun onlyUntouchedUpcomingEventsInTheHorizonAreAsked() {
        val eligible = SmartArming.eligible(
            listOf(
                candidate("later", hours = 5),
                candidate("soon", hours = 1),
                candidate("past", hours = -1),
                candidate("far", hours = 24L * 8),
                candidate("mine", userChoice = true),
                candidate("declined", declined = true),
                candidate("default", hours = 2, lead = 600),
                candidate("about to ring", hours = 1, lead = 3600),
                candidate("busy, rings by default", lead = 600, busy = true),
                candidate("busy, silent", hours = 6, busy = true),
            ),
            now,
        )
        assertEquals(listOf("soon", "default", "later", "busy, silent"), eligible.map { it.occurrenceId })
    }

    @Test fun anArmIsFinalAndASkipIsAskedAgainWhenTheEventChanges() {
        val key = SmartArming.inputKey(input("a"))
        assertTrue(SmartArming.needsClassification(null, key, null))
        assertFalse(SmartArming.needsClassification(SmartArmingDecision(true, "", "old"), key, null))
        assertFalse(SmartArming.needsClassification(SmartArmingDecision(false, "", key, maySilence = true), key, null))
        assertTrue(SmartArming.needsClassification(SmartArmingDecision(false, "", "old", maySilence = true), key, null))
        assertTrue("saved when a skip changed nothing", SmartArming.needsClassification(SmartArmingDecision(false, "", key), key, null))
    }

    @Test fun mergeNeverReplacesAStoredArmAndDropsGoneEvents() {
        val stored = mapOf("a" to SmartArmingDecision(true, "1:1", "x"), "gone" to SmartArmingDecision(true, "", "x"))
        val fresh = mapOf("a" to SmartArmingDecision(false, "lunch", "y"), "b" to SmartArmingDecision(true, "interview", "y"))
        val merged = SmartArming.merged(stored, fresh, setOf("a", "b"))
        assertEquals(true, merged["a"]?.arm)
        assertEquals("interview", merged["b"]?.reason)
        assertNull(merged["gone"])
    }

    @Test fun inputKeyIsStableAndFollowsTheEvent() {
        assertEquals(SmartArming.inputKey(input("a")), SmartArming.inputKey(input("a")))
        assertTrue(SmartArming.inputKey(input("a")) != SmartArming.inputKey(input("a", hours = 4)))
        assertTrue(SmartArming.inputKey(input("a")) != SmartArming.inputKey(input("a", facts = MeetingFacts(attendeeCount = 4))))
    }

    @Test fun inputKeyMatchesIos() {
        // The same value is pinned in CalarmTests/SmartArmingTests.swift.
        assertEquals("d07158a013637e02", SmartArming.inputKey(input("a")))
    }

    @Test fun promptCarriesOnlyTheEventFactsAndPastChoices() {
        val prompt = SmartArming.prompt(
            input("a", title = "1:1 with Sam", facts = MeetingFacts(2, false, "accepted", true, false)),
            listOf(SmartArmingExample("Standup", true), SmartArmingExample("Lunch", false)),
            ZoneOffset.UTC,
        )
        assertTrue(prompt.contains("Event: \"1:1 with Sam\""))
        assertTrue(prompt.contains("30 min"))
        assertTrue(prompt.contains("People invited: 2"))
        assertTrue(prompt.contains("Their answer: accepted"))
        assertTrue(prompt.contains("It repeats."))
        assertTrue(prompt.contains("- armed: \"Standup\""))
        assertTrue(prompt.contains("- no alarm: \"Lunch\""))
        assertFalse(prompt.contains("Shown as free"))
        assertFalse(prompt.lowercase().contains("confiden"))
    }

    // The user's rules

    @Test fun aRuleAboutTheEventAnswersWithoutTheUsualQuestion() = runBlocking {
        val asked = mutableListOf<String>()
        val model = SmartArmingModel { instructions, prompt ->
            asked += instructions
            when {
                instructions == SmartArming.INSTRUCTIONS -> "ARM|appointment"
                "Lunch" in prompt -> "never ring for lunch|SKIP"
                "Garbled" in prompt -> "hmm"
                else -> "no rule|NONE"
            }
        }
        val rules = listOf("Never ring for lunch", "Always ring for flights")
        val decisions = SmartArming.run(listOf(input("a", "Lunch"), input("b", "Dentist"), input("c", "Garbled")), emptyList(), rules, model)
        assertEquals(false, decisions["a"]?.arm)
        assertEquals("Never ring for lunch", decisions["a"]?.reason)
        assertEquals("appointment", decisions["b"]?.reason)
        assertNull("the default alarm rings", decisions["c"])
        assertEquals(SmartArming.rulesKey(rules), decisions["a"]?.rulesKey)
        assertEquals(listOf(SmartArming.CHECK_INSTRUCTIONS, SmartArming.CHECK_INSTRUCTIONS, SmartArming.CHECK_INSTRUCTIONS, SmartArming.INSTRUCTIONS, SmartArming.CHECK_INSTRUCTIONS), asked)
    }

    @Test fun aSkipPickedFromSeveralRulesMustHoldOnItsOwn() = runBlocking {
        val standups = "No alarms for standups"
        val model = SmartArmingModel { instructions, prompt ->
            when {
                instructions == SmartArming.INSTRUCTIONS -> "ARM|health"
                "Garbled" in prompt -> "hmm"
                standups in prompt && "Never ring for spin" in prompt -> "$standups|SKIP"
                "Antibiotics" in prompt -> "no rule|NONE"
                "Spin class" in prompt -> if (standups in prompt) "no rule|NONE" else "Never ring for spin|SKIP"
                else -> "$standups|SKIP"
            }
        }
        val inputs = listOf(input("a", "Antibiotics"), input("b", "Daily standup"), input("c", "Garbled"), input("d", "Spin class"))
        val decisions = SmartArming.run(inputs, emptyList(), listOf(standups, "Never ring for spin"), model)
        assertEquals("the usual question decides", "health", decisions["a"]?.reason)
        assertEquals(standups, decisions["b"]?.reason)
        assertNull("the default alarm rings", decisions["c"])
        assertEquals("the other rules are asked without the wrong one", "Never ring for spin", decisions["d"]?.reason)
    }

    @Test fun aRuleWrittenOutWithAWordChangedStillCounts() {
        val rules = listOf("Always ring for flights", "Never ring for gym or yoga")
        assertEquals(SmartArming.RuleCheck(rules[1], false), SmartArming.parseCheck("No ring for gym or yoga|SKIP", rules))
        assertEquals(SmartArming.RuleCheck(null, false), SmartArming.parseCheck("Never ring for flights|SKIP", rules))
    }

    @Test fun aRuleTheUserNeverWroteIsNoRule() {
        val rules = listOf("Don't ring for Kai's demos")
        assertEquals(SmartArming.RuleCheck(rules[0], false), SmartArming.parseCheck("don’t ring for Kai’s demos | **SKIP**.", rules))
        assertEquals(SmartArming.RuleCheck(rules[0], true), SmartArming.parseCheck("Don't ring for Kai's demos|ARM\nextra", rules))
        assertEquals(SmartArming.RuleCheck(null, false), SmartArming.parseCheck("Never ring for meetings|SKIP", rules))
        assertEquals(SmartArming.RuleCheck(null, false), SmartArming.parseCheck("no rule|NONE", rules))
        assertNull(SmartArming.parseCheck("I think so", rules))
    }

    @Test fun checkPromptListsTheRulesThenTheEvent() {
        // The model was fine-tuned on this text: scripts/smart-arming-eval/smart_arming.py.
        assertEquals(
            "Rules:\n- Never ring for lunch\n\nEvent: \"Design review\"\nCalendar: Personal\nWhen: Friday 11:00, 30 min\nWhich rule is about this event?",
            SmartArming.checkPrompt(input("a"), listOf("Never ring for lunch"), ZoneOffset.UTC),
        )
    }

    @Test fun changingTheRulesReopensEveryAnswer() {
        val key = SmartArming.inputKey(input("a"))
        val rules = SmartArming.rulesKey(listOf("Never ring for lunch"))
        val yes = SmartArmingDecision(true, "", key)
        val no = SmartArmingDecision(false, "", key, maySilence = true)
        assertNull("answers from before rules existed still count", SmartArming.rulesKey(emptyList()))
        assertTrue(SmartArming.needsClassification(yes, key, rules))
        assertTrue(SmartArming.needsClassification(no, key, rules))
        assertEquals("a yes rings until asked again", mapOf("y" to yes), SmartArming.droppingStaleSkips(mapOf("y" to yes, "n" to no), emptyList(), rules))
        val ruled = no.copy(rulesKey = rules)
        assertEquals(mapOf("a" to ruled), SmartArming.merged(mapOf("a" to yes), mapOf("a" to ruled), setOf("a")))
        assertTrue("given under rules changed since", SmartArming.current(mapOf("a" to ruled), listOf(input("a")), null).isEmpty())
    }

    @Test fun anAlarmTheModelSetIsNotTakenBackOnceItRings() {
        val ringing = candidate("a", hours = 1).copy(currentLeadSeconds = 3600)
        assertTrue(SmartArming.eligible(listOf(ringing), now).isEmpty())
    }

    @Test fun rulesAreTidyUniqueAndFew() {
        assertEquals(listOf("Never ring for lunch"), SmartArming.addingRule("  Never ring\n for lunch ", emptyList()))
        assertEquals(listOf("Never ring for lunch"), SmartArming.addingRule("never ring for LUNCH", listOf("Never ring for lunch")))
        assertEquals(emptyList<String>(), SmartArming.addingRule("  ", emptyList()))
        assertEquals(SmartArming.RULE_LENGTH_LIMIT, SmartArming.addingRule("x".repeat(200), emptyList()).single().length)
        val full = (1..SmartArming.RULE_LIMIT).map { "rule $it" }
        assertEquals(full, SmartArming.addingRule("one more", full))
    }

    @Test fun parseReadsArmAndSkipDefensively() {
        assertEquals(SmartArmingVerdict(true, "weekly 1:1"), SmartArming.parse("ARM|weekly 1:1"))
        assertEquals(SmartArmingVerdict(false, "lunch alone"), SmartArming.parse("  skip | lunch alone. "))
        assertEquals(SmartArmingVerdict(true, "interview"), SmartArming.parse("Sure! Here is my answer:\n**ARM**|interview"))
        assertEquals(SmartArmingVerdict(true, SmartArming.FALLBACK_REASON), SmartArming.parse("`ARM|`"))
        assertNull(SmartArming.parse("I think you should arm it"))
        assertNull(SmartArming.parse("MAYBE|not sure"))
        assertNull(SmartArming.parse(""))
        assertEquals(SmartArmingVerdict(true, "team meeting"), SmartArming.parse("team meeting|ARM"))
        assertEquals(SmartArmingVerdict(false, "personal reminder"), SmartArming.parse("personal reminder | **SKIP**."))
    }

    @Test fun exampleCountShrinksWithTheContextWindow() {
        assertEquals(10, SmartArming.exampleCount(4_000))
        assertEquals(0, SmartArming.exampleCount(1_000))
    }

    @Test fun examplesKeepTheNewestChoicePerTitle() {
        var examples = emptyList<SmartArmingExample>()
        repeat(12) { examples = SmartArming.recording(SmartArmingExample("Meeting $it", true), examples) }
        examples = SmartArming.recording(SmartArmingExample("meeting 11", false), examples)
        assertEquals(10, examples.size)
        assertEquals(SmartArmingExample("meeting 11", false), examples.last())
        assertFalse(examples.any { it.title == "Meeting 0" })
    }

    @Test fun choicesAreOnlyRecordedWhileEnabled() {
        prefs.recordSmartArmingChoice("Standup", true)
        assertEquals(emptyList<SmartArmingExample>(), prefs.smartArmingExamples)
        prefs.smartArmingEnabled = true
        prefs.recordSmartArmingChoice("Standup", true)
        assertEquals(listOf(SmartArmingExample("Standup", true)), prefs.smartArmingExamples)
    }

    @Test fun runRecordsAnswersAndSkipsFailures() = runBlocking {
        val model = SmartArmingModel { _, prompt ->
            when {
                "Refused" in prompt -> throw IllegalStateException("refused")
                "Garbled" in prompt -> "yes please"
                "Interview" in prompt -> "ARM|an interview."
                else -> "SKIP|gym"
            }
        }
        val decisions = SmartArming.run(
            listOf(input("a", "Interview"), input("b", "Refused"), input("c", "Gym"), input("d", "Garbled")),
            emptyList(),
            emptyList(),
            model,
        )
        assertEquals(true, decisions["a"]?.arm)
        assertEquals("an interview", decisions["a"]?.reason)
        assertNull(decisions["b"])
        assertEquals(false, decisions["c"]?.arm)
        assertNull(decisions["d"])
    }

    @Test fun runGivesUpOnASlowModel() = runBlocking {
        val model = SmartArmingModel { _, _ -> delay(30_000); "ARM|late" }
        assertTrue(SmartArming.run(listOf(input("a")), emptyList(), emptyList(), model, timeoutMillis = 50).isEmpty())
    }

    @Test fun aNoToAnEventEditedMeanwhileIsDropped() {
        val asked = input("a", "Focus time")
        val edited = input("a", "Interview")
        val no = SmartArmingDecision(false, "focus", SmartArming.inputKey(asked), maySilence = true)
        val yes = SmartArmingDecision(true, "call", SmartArming.inputKey(asked))
        val none = emptyMap<String, SmartArmingDecision>()
        assertEquals(mapOf("a" to no), SmartArming.current(mapOf("a" to no), listOf(asked), null))
        assertEquals(none, SmartArming.current(mapOf("a" to no), listOf(edited), null))
        assertEquals("a yes stands", mapOf("a" to yes), SmartArming.current(mapOf("a" to yes), listOf(edited), null))
        assertEquals("no longer open", none, SmartArming.current(mapOf("a" to yes), emptyList(), null))
    }

    @Test fun hiddenTitlesKeepTheDefaultAlarm() {
        for (title in listOf("Busy", " busy ", "Untitled", "(No title)", "", "Private appointment")) {
            assertTrue(title, SmartArmingInput.of(event(title = title)).isBusyOnly)
        }
        for (title in listOf("Busy bees playdate", "Private lesson", "Standup")) {
            assertFalse(title, SmartArmingInput.of(event(title = title)).isBusyOnly)
        }
        assertTrue(SmartArmingInput.of(event().copy(isTitleHidden = true)).isBusyOnly)
        assertFalse("must not start hiding rows", event().copy(isTitleHidden = true).isBusyOnly)
    }

    @Test fun anEchoedFormatIsNotAnAnswer() {
        assertNull(SmartArming.parse("SKIP|ARM"))
        assertNull(SmartArming.parse("ARM | SKIP"))
    }

    @Test fun runStopsAtTheLimit() = runBlocking {
        val model = SmartArmingModel { _, _ -> "ARM|x" }
        assertEquals(2, SmartArming.run((0 until 5).map { input("e$it") }, emptyList(), emptyList(), model, limit = 2).size)
    }

    @Test fun rowsShowTheFirstPartOfALongReason() {
        mapOf(
            "Travel departure with hard deadline" to "Travel departure",
            "All-day block, no urgency" to "All-day block",
            "Personal appointment with others, booked class" to "Personal appointment",
            "1:1, with Sam" to "1:1, with Sam",
            ", with nothing before the comma" to ", with nothing before the comma",
        ).forEach { (long, short) -> assertEquals(short, SmartArming.shortReason(long)) }
    }
}

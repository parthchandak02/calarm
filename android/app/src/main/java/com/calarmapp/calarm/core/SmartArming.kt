package com.calarmapp.calarm.core

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** What the calendar says about the user's part in an event. Unknown fields stay out of the prompt. */
data class MeetingFacts(
    val attendeeCount: Int? = null,
    val isOrganizer: Boolean? = null,
    /** The user's own answer, in words: `accepted`, `maybe` or `not answered`. */
    val response: String? = null,
    val isRecurring: Boolean? = null,
    val showsAsFree: Boolean? = null,
)

/** The only event data the model sees. */
data class SmartArmingInput(
    val occurrenceId: String,
    val title: String,
    val calendarTitle: String,
    val start: Instant,
    val durationMinutes: Int,
    val facts: MeetingFacts = MeetingFacts(),
    val isBusyOnly: Boolean = false,
) {
    companion object {
        fun of(event: ScheduleEvent) = SmartArmingInput(
            occurrenceId = event.id,
            title = event.title,
            calendarTitle = event.calendarTitle,
            start = event.start,
            durationMinutes = Duration.between(event.start, event.end).toMinutes().toInt().coerceAtLeast(0),
            facts = event.facts,
            isBusyOnly = event.isBusyOnly || event.isTitleHidden || SmartArming.hidesTitle(event.title),
        )
    }
}

data class SmartArmingCandidate(
    val input: SmartArmingInput,
    /** The user armed, disarmed, paused or re-timed it by hand. */
    val hasUserChoice: Boolean,
    val isDeclined: Boolean,
    /** How long before the start it rings without the model (the default alarm, say), null when nothing else rings it. */
    val leadWithoutModelSeconds: Long? = null,
    /** How long before the start it rings as things stand, a stored yes included. */
    val currentLeadSeconds: Long? = null,
) {
    /** Its title is hidden, so the model has nothing to judge: it may add an alarm here, but never take the default one away. */
    val keepsDefault: Boolean get() = input.isBusyOnly && leadWithoutModelSeconds != null
}

/** What the model's answer does to one event right now. */
enum class SmartArmingEffect { NONE, ARMED, SILENCED }

/** The model's answer as the schedule and the event page show it, only while it decides. */
data class SmartArmingMark(val armed: Boolean, val reason: String) {
    /** The row's square and "off" label already say whether it rings. */
    val rowText: String get() = SmartArming.shortReason(reason)
    val spoken: String get() = if (armed) "armed by smart arming: $reason" else "left off by smart arming: $reason"
}

@Serializable
data class SmartArmingDecision(
    val arm: Boolean,
    val reason: String,
    val inputKey: String,
    /** Unix time of the answer. Null for answers saved before 1.0.5. */
    val decidedAt: Long? = null,
    /**
     * Whether a skip may silence the default alarm. Null for answers saved before 1.0.5, when a
     * skip promised to change nothing; those are asked again.
     */
    val maySilence: Boolean? = null,
    /** [SmartArming.rulesKey] of the user's rules at the time; null when there were none. */
    val rulesKey: String? = null,
)

/** A choice the user made by hand, shown to the model so it follows their habits. */
@Serializable
data class SmartArmingExample(val title: String, val armed: Boolean)

data class SmartArmingVerdict(val arm: Boolean, val reason: String)

/** The on-device model: instructions as its system turn and a prompt in, its raw text out. Tests use a stub. */
fun interface SmartArmingModel {
    suspend fun respond(instructions: String, prompt: String): String
}

/**
 * Settings → Alarms → Smart arming (iOS `SmartArming`): while it is on, the on-device model
 * (Gemma 3 1B) decides which upcoming events ring, whatever the default alarm is (owner's call,
 * 2026-12-24; until 1.0.5 it could only add alarms). A yes rings at the default alarm's time, a
 * no is silent.
 *
 * A silent meeting is this app's worst outcome, so a no counts only when the model really gave one
 * about this exact event. No answer yet, a refusal, a failure, a timeout, a deleted model, an event
 * that changed since, or one shared only as "busy" all leave the default alarm ringing. An event
 * the user set by hand keeps their choice.
 */
object SmartArming {
    /** Same key as iOS. */
    const val KEY_ENABLED = "calarm.smartArming.enabled"
    const val KEY_DECISIONS = "calarm.smartArming.decisions"
    const val KEY_EXAMPLES = "calarm.smartArming.examples"
    const val KEY_RULES = "calarm.smartArming.rules"

    val horizon: Duration = Duration.ofDays(7)
    const val PER_RUN_LIMIT = 12
    const val EXAMPLE_LIMIT = 10
    const val REQUEST_TIMEOUT_MILLIS = 20_000L
    const val REASON_LIMIT = 48
    /** What fits on one line beside the sparkle in a schedule row. */
    const val SHORT_REASON_LIMIT = 18
    const val TITLE_LIMIT = 80
    const val RULE_LIMIT = 10
    const val RULE_LENGTH_LIMIT = 80
    const val FALLBACK_REASON = "picked by the on-device model"

    /**
     * Part of [inputKey]: raise it when [CRITERIA] changes, so a "no" given under the old wording
     * stops silencing and is asked again. The same number as iOS.
     */
    const val CRITERIA_VERSION = "2"

    /** The rules, word for word the same as iOS `SmartArming.criteria`. */
    const val CRITERIA = "You decide whether a calendar event deserves a loud alarm so the person does not miss it.\n" +
        "Arm:\n" +
        "- live meetings with other people: 1:1s, reviews, interviews, client calls, standups, team meetings\n" +
        "- appointments with a person or business: doctor, dentist, therapy, vet, haircut, school pickup, car service\n" +
        "- travel departures\n" +
        "- ceremonies and events the person attends: weddings, recitals, booked classes\n" +
        "- hard deadlines\n" +
        "- taking medicine: pills, medication, insulin, injections\n" +
        "Skip:\n" +
        "- all-day or very long blocks: vacation, out of office, holidays\n" +
        "- personal reminders and to-dos: water plants, birthdays, errands\n" +
        "- commute or travel-time blocks\n" +
        "- focus or heads-down time\n" +
        "- holds and tentative placeholders\n" +
        "- events shown as free\n" +
        "- optional or recorded broadcasts, and webinars with hundreds of invitees\n" +
        "Personal appointments get an alarm too. An event that repeats is not a reason to skip. When the person's past choices include a similar event, follow them."

    /** The example keeps Gemma from echoing the word "reason" back as its reason. */
    const val ANSWER_FORMAT = "Answer with ARM or SKIP, a | and a reason of under 8 words, e.g. SKIP|personal reminder."

    /** The system turn (iOS: the session's instructions). */
    const val INSTRUCTIONS = "$CRITERIA $ANSWER_FORMAT"

    /**
     * With rules of the user's own, a first question: which of them is about this event? Only "no
     * rule" goes on to [INSTRUCTIONS]. Unlike iOS, which adds the rules to its instructions: Gemma
     * 3 1B ignored them there, and follows a rule it has just written out. It was fine-tuned on
     * exactly this text (scripts/smart-arming-eval/gen_rules_train.py).
     */
    const val CHECK_INSTRUCTIONS = "The person wrote rules for which calendar events ring an alarm. Find the rule that is about this event, " +
        "if there is one. A rule can name a kind of event, a person, a calendar, a day, a time or a size.\n" +
        "Answer with the rule, a | and ARM if it says to ring or SKIP if it says not to. " +
        "If no rule is about this event, answer no rule|NONE."

    /** Each round is up to two questions, about a second each on a fast machine. */
    private const val RULE_CHECK_ROUNDS = 3

    // Applying decisions

    fun effect(hasUserChoice: Boolean, isDeclined: Boolean, enabled: Boolean, decision: SmartArmingDecision?): SmartArmingEffect = when {
        !enabled || hasUserChoice || isDeclined || decision == null -> SmartArmingEffect.NONE
        decision.arm -> SmartArmingEffect.ARMED
        decision.maySilence == true -> SmartArmingEffect.SILENCED
        else -> SmartArmingEffect.NONE
    }

    fun <T> offsets(base: List<T>, effect: SmartArmingEffect, autoOffset: T): List<T> = when (effect) {
        SmartArmingEffect.NONE -> base
        SmartArmingEffect.ARMED -> base.ifEmpty { listOf(autoOffset) }
        SmartArmingEffect.SILENCED -> emptyList()
    }

    /** Without the model nothing can be asked again, so its noes stop silencing; its yeses stand. */
    fun withoutSkips(stored: Map<String, SmartArmingDecision>): Map<String, SmartArmingDecision> = stored.filterValues { it.arm }

    // Choosing what to ask

    /**
     * Upcoming, in the horizon, untouched by the user and not declined. Nearest first. One whose
     * alarm is about to ring or has rung is left alone: a late "no" would cancel a ringing or
     * snoozed alarm.
     */
    fun eligible(candidates: List<SmartArmingCandidate>, now: Instant, horizon: Duration = SmartArming.horizon): List<SmartArmingInput> =
        candidates
            .filter {
                val start = it.input.start
                val ring = start.minusSeconds(maxOf(it.leadWithoutModelSeconds ?: 0L, it.currentLeadSeconds ?: 0L))
                ring.isAfter(now.plusSeconds(60)) && !start.isAfter(now.plus(horizon)) &&
                    !it.hasUserChoice && !it.isDeclined && !it.keepsDefault
            }
            .map { it.input }
            .sortedBy { it.start }

    /**
     * An arm is final until the user overrides it or changes their rules, so the model can never
     * take one back by itself. A skip is also asked again once the event changes.
     */
    fun needsClassification(decision: SmartArmingDecision?, inputKey: String, rulesKey: String?): Boolean = when {
        decision == null || decision.rulesKey != rulesKey -> true
        decision.arm -> false
        else -> decision.maySilence == null || decision.inputKey != inputKey
    }

    /** New answers over stored ones, except that a stored arm is only replaced by an answer given under other rules. */
    fun merged(stored: Map<String, SmartArmingDecision>, fresh: Map<String, SmartArmingDecision>, keeping: Set<String>): Map<String, SmartArmingDecision> {
        val result = stored.filterKeys { it in keeping }.toMutableMap()
        for ((id, decision) in fresh) {
            if (id !in keeping || result[id]?.let { it.arm && it.rulesKey == decision.rulesKey } == true) continue
            result[id] = decision
        }
        return result
    }

    /** FNV-1a over every field the prompt uses and the version of the criteria; the same function as iOS, so keys match. */
    fun inputKey(input: SmartArmingInput): String {
        val f = input.facts
        val canonical = listOf(
            input.title,
            input.calendarTitle,
            input.start.epochSecond.toString(),
            input.durationMinutes.toString(),
            f.attendeeCount?.toString() ?: "-",
            f.isOrganizer?.let { if (it) "1" else "0" } ?: "-",
            f.response ?: "-",
            f.isRecurring?.let { if (it) "1" else "0" } ?: "-",
            f.showsAsFree?.let { if (it) "1" else "0" } ?: "-",
            if (input.isBusyOnly) "1" else "0",
            CRITERIA_VERSION,
        ).joinToString("\u001F")
        return fnv1a(canonical)
    }

    private fun fnv1a(text: String): String {
        var hash = -0x340d631b7bdddcdbL // 0xcbf29ce484222325
        for (byte in text.toByteArray(Charsets.UTF_8)) {
            hash = hash xor (byte.toLong() and 0xff)
            hash *= 0x100000001b3L
        }
        return java.lang.Long.toUnsignedString(hash, 16)
    }

    // The user's rules

    /** Null without rules, so answers from before rules existed still count. */
    fun rulesKey(rules: List<String>): String? = if (rules.isEmpty()) null else fnv1a(rules.joinToString("\u001F"))

    /** The rules with one more, or unchanged when it is empty, already there or one too many. */
    fun addingRule(raw: String, rules: List<String>): List<String> {
        val rule = clipped(raw.split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" "), RULE_LENGTH_LIMIT)
        if (rule.isEmpty() || rules.size >= RULE_LIMIT || rules.any { it.equals(rule, ignoreCase = true) }) return rules
        return rules + rule
    }

    /**
     * Stored answers without the skips whose event or the user's rules have changed since, so it
     * rings by default until the model has seen it as it is now.
     */
    fun droppingStaleSkips(stored: Map<String, SmartArmingDecision>, inputs: List<SmartArmingInput>, rulesKey: String?): Map<String, SmartArmingDecision> {
        val stale = inputs.filter { input ->
            stored[input.occurrenceId]?.let { !it.arm && it.inputKey != inputKey(input) } == true
        }.map { it.occurrenceId }.toSet() + stored.filterValues { !it.arm && it.rulesKey != rulesKey }.keys
        return if (stale.isEmpty()) stored else stored - stale
    }

    /**
     * Fresh answers that still describe an open event. The event may have been edited while the
     * model was thinking, and a "no" to what it used to be must not silence what it is now. A
     * "yes" stands: at worst it rings. An answer given under rules the user has changed since says
     * nothing about the new ones.
     */
    fun current(fresh: Map<String, SmartArmingDecision>, open: List<SmartArmingInput>, rulesKey: String?): Map<String, SmartArmingDecision> {
        val keys = open.associate { it.occurrenceId to inputKey(it) }
        return fresh.filter { (id, decision) -> decision.rulesKey == rulesKey && keys[id]?.let { decision.arm || decision.inputKey == it } == true }
    }

    /**
     * Titles calendars put in place of one they hide or that was never given. The model has
     * nothing to judge by, so its no must not silence these; the same list as iOS.
     */
    fun hidesTitle(title: String): Boolean = title.trim().lowercase(Locale.ROOT) in PLACEHOLDER_TITLES

    private val PLACEHOLDER_TITLES = setOf(
        "", "busy", "untitled", "(no title)", "no title", "private", "private event", "private appointment", "private meeting",
    )

    // Prompt

    /** Fewer examples on a small context window (iOS passes the system model's context size). */
    fun exampleCount(tokenLimit: Int): Int = ((tokenLimit - 1_500) / 150).coerceIn(0, EXAMPLE_LIMIT)

    fun prompt(
        input: SmartArmingInput,
        examples: List<SmartArmingExample>,
        zone: ZoneId = ZoneId.systemDefault(),
    ): String {
        val lines = eventLines(input, zone)
        if (examples.isNotEmpty()) {
            lines += "Their past choices:"
            examples.forEach { lines += "- ${if (it.armed) "armed" else "no alarm"}: \"${clipped(it.title, TITLE_LIMIT)}\"" }
        }
        lines += "Should this event get an alarm? $ANSWER_FORMAT"
        return lines.joinToString("\n")
    }

    /** The user message for [CHECK_INSTRUCTIONS]. No past choices: a rule beats a habit. */
    fun checkPrompt(input: SmartArmingInput, rules: List<String>, zone: ZoneId = ZoneId.systemDefault()): String =
        (listOf("Rules:") + rules.map { "- $it" } + "" + eventLines(input, zone) + "Which rule is about this event?").joinToString("\n")

    private fun eventLines(input: SmartArmingInput, zone: ZoneId): MutableList<String> {
        val time = DateTimeFormatter.ofPattern("EEEE HH:mm", Locale.US).format(input.start.atZone(zone))
        val lines = mutableListOf(
            "Event: \"${clipped(input.title, TITLE_LIMIT)}\"",
            "Calendar: ${clipped(input.calendarTitle, TITLE_LIMIT)}",
            "When: $time, ${input.durationMinutes} min",
        )
        val f = input.facts
        if (input.isBusyOnly) lines += "Only shared as busy; the real title is hidden."
        f.attendeeCount?.let { lines += "People invited: $it" }
        f.isOrganizer?.let { lines += if (it) "The person organised it." else "Someone else organised it." }
        f.response?.let { lines += "Their answer: $it" }
        if (f.isRecurring == true) lines += "It repeats."
        if (f.showsAsFree == true) lines += "Shown as free time."
        return lines
    }

    /** What the rule check said; [rule] is the user's own wording, null when none is about the event. */
    data class RuleCheck(val rule: String?, val arm: Boolean)

    /**
     * Reads `rule|ARM`, `rule|SKIP` or `no rule|NONE`. A rule the user never wrote counts as none,
     * so a made-up one cannot silence a meeting; see [matchRule]. Null when unreadable.
     */
    fun parseCheck(text: String, rules: List<String>): RuleCheck? {
        for (line in text.lineSequence()) {
            val verdict = line.substringAfterLast('|', "").trim { !it.isLetter() }.uppercase(Locale.ROOT)
            if (verdict !in setOf("ARM", "SKIP", "NONE")) continue
            val rule = matchRule(line.substringBeforeLast('|'), rules)
            return if (verdict == "NONE" || rule == null) RuleCheck(null, false) else RuleCheck(rule, verdict == "ARM")
        }
        return null
    }

    /**
     * The rule the model wrote out. It sometimes changes a word ("No ring for gym" for "Never ring
     * for gym"), so failing an exact match the closest rule counts if most words agree. The bar is
     * just above "Never ring for flights" against "Always ring for flights".
     */
    private fun matchRule(echoed: String, rules: List<String>): String? {
        rules.firstOrNull { lettersOf(it) == lettersOf(echoed) }?.let { return it }
        val said = wordsOf(echoed)
        fun score(rule: String) = wordsOf(rule).let { (said intersect it).size.toDouble() / (said union it).size.coerceAtLeast(1) }
        return rules.maxByOrNull(::score)?.takeIf { score(it) > 0.6 }
    }

    private fun wordsOf(text: String): Set<String> =
        text.lowercase(Locale.ROOT).split(Regex("[^\\p{L}\\p{N}]+")).filterTo(mutableSetOf()) { it.isNotEmpty() }

    private fun lettersOf(text: String): String = text.filter { it.isLetterOrDigit() }.lowercase(Locale.ROOT)

    /**
     * Reads the first line with an ARM or SKIP field between bars, as in `kind|ARM` or
     * `ARM|reason`, tolerating case, spaces, markdown and a leading chatty line; the other
     * fields are the reason. Anything else is null: no decision, no change.
     */
    fun parse(text: String): SmartArmingVerdict? {
        for (rawLine in text.lineSequence()) {
            val line = rawLine.trim().trim('`', '*', '"', '\'', ' ').trim()
            if ('|' !in line) continue
            val fields = line.split('|')
            // "SKIP|ARM" is the answer format echoed back, not an answer.
            val verbs = fields.map { it.trim().uppercase(Locale.ROOT) }
            if ("ARM" in verbs && "SKIP" in verbs) return null
            for ((index, field) in fields.withIndex()) {
                val arm = when (field.trim().trim('*', '`', '"', '\'', '.', ' ').uppercase(Locale.ROOT)) {
                    "ARM" -> true
                    "SKIP" -> false
                    else -> continue
                }
                val rest = fields.filterIndexed { i, f -> i != index && f.isNotBlank() }.joinToString(" ") { it.trim() }
                return SmartArmingVerdict(arm, cleanReason(rest))
            }
        }
        return null
    }

    fun cleanReason(raw: String): String {
        val oneLine = raw.lines().joinToString(" ").trim { it.isWhitespace() || it == '.' || it == '"' }
        return if (oneLine.isEmpty()) FALLBACK_REASON else clipped(oneLine, REASON_LIMIT)
    }

    /**
     * The first part of a long reason, for lists; the event page has all of it. Done when showing,
     * not in the prompt: an arm is never asked again, so its stored reason stays long.
     */
    fun shortReason(reason: String): String =
        listOf(", ", "; ", " (", " with ").fold(reason) { short, separator ->
            if (short.length > SHORT_REASON_LIMIT && short.indexOf(separator) >= 3) short.substringBefore(separator) else short
        }

    // Learning from the user's choices

    /** The newest choice per title, oldest first, at most [limit]. */
    fun recording(example: SmartArmingExample, examples: List<SmartArmingExample>, limit: Int = EXAMPLE_LIMIT): List<SmartArmingExample> {
        val title = example.title.trim()
        if (title.isEmpty()) return examples
        val result = examples.filter { !it.title.equals(title, ignoreCase = true) } + SmartArmingExample(title, example.armed)
        return result.takeLast(limit)
    }

    // Running

    /**
     * Asks the model about each input in turn, nearest first, up to [limit]: the user's [rules]
     * first, then, when none is about the event, the usual question. An error, a refusal, a timeout
     * or an unreadable answer to any of them leaves that event without a decision.
     */
    suspend fun run(
        inputs: List<SmartArmingInput>,
        examples: List<SmartArmingExample>,
        rules: List<String>,
        model: SmartArmingModel,
        limit: Int = PER_RUN_LIMIT,
        timeoutMillis: Long = REQUEST_TIMEOUT_MILLIS,
    ): Map<String, SmartArmingDecision> {
        val decisions = mutableMapOf<String, SmartArmingDecision>()
        for (input in inputs.take(limit)) {
            val check = checkRules(input, rules, model, timeoutMillis) ?: continue
            val verdict = if (check.rule != null) {
                SmartArmingVerdict(check.arm, cleanReason(check.rule))
            } else {
                ask(model, INSTRUCTIONS, prompt(input, examples), timeoutMillis)?.let(::parse) ?: continue
            }
            decisions[input.occurrenceId] = SmartArmingDecision(
                verdict.arm,
                verdict.reason,
                inputKey(input),
                Instant.now().epochSecond,
                maySilence = !input.isBusyOnly,
                rulesKey = rulesKey(rules),
            )
        }
        return decisions
    }

    /**
     * Which rule is about [input]. From a list, the model at times picks a rule about something
     * else, so one that would silence the event is asked about again on its own. If it does not
     * hold, the others are asked without it: the right one may be among them.
     */
    private suspend fun checkRules(input: SmartArmingInput, rules: List<String>, model: SmartArmingModel, timeoutMillis: Long): RuleCheck? {
        suspend fun check(some: List<String>) =
            ask(model, CHECK_INSTRUCTIONS, checkPrompt(input, some), timeoutMillis)?.let { parseCheck(it, some) }

        var left = rules
        repeat(RULE_CHECK_ROUNDS) {
            if (left.isEmpty()) return RuleCheck(null, false)
            val picked = check(left) ?: return null
            if (picked.rule == null || picked.arm || left.size == 1) return picked
            val alone = check(listOf(picked.rule)) ?: return null
            if (alone.rule != null && !alone.arm) return picked
            left = left - picked.rule
        }
        return RuleCheck(null, false)
    }

    private suspend fun ask(model: SmartArmingModel, instructions: String, prompt: String, timeoutMillis: Long): String? = try {
        withTimeout(timeoutMillis) { model.respond(instructions, prompt) }
    } catch (e: TimeoutCancellationException) {
        null
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        null
    }

    private fun clipped(text: String, limit: Int): String =
        if (text.length <= limit) text else text.take(limit - 1) + "…"
}

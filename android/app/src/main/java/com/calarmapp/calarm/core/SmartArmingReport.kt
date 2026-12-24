package com.calarmapp.calarm.core

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/**
 * What smart arming did, in words: the status line and decision list in Settings → Alarms, and
 * the line on an event it armed. Word for word the same as iOS `SmartArmingReport`.
 */
data class SmartArmingReport(
    val status: String,
    /**
     * The model's standing answers for upcoming events, soonest first. An event the user has
     * since set by hand is their decision now, so it is not here.
     */
    val items: List<Item>,
) {
    data class Item(val id: String, val title: String, val armed: Boolean, val reason: String) {
        val detail: String get() = "${if (armed) "Armed" else "Left off"}: $reason"
    }

    companion object {
        const val COLLAPSED_ITEM_COUNT = 5

        /** [defaultAlarm] is the default's title ("1 minute before"), null when it is No alarm. */
        fun make(
            candidates: List<SmartArmingCandidate>,
            decisions: Map<String, SmartArmingDecision>,
            defaultAlarm: String?,
            now: Instant,
            zone: ZoneId = ZoneId.systemDefault(),
            locale: Locale = Locale.getDefault(),
        ): SmartArmingReport {
            val window = "in the next ${SmartArming.horizon.toDays()} days"
            val inWindow = candidates.filter {
                it.input.start.isAfter(now.plusSeconds(60)) && !it.input.start.isAfter(now.plus(SmartArming.horizon))
            }
            if (inWindow.isEmpty()) return SmartArmingReport("Nothing to decide: no events $window.", emptyList())

            val open = inWindow.filter { !it.hasUserChoice && !it.isDeclined && !it.keepsDefault }.sortedBy { it.input.start }
            val decided = open.mapNotNull { candidate ->
                val input = candidate.input
                val decision = decisions[input.occurrenceId]
                if (decision == null || SmartArming.needsClassification(decision, SmartArming.inputKey(input))) null else input to decision
            }
            val items = decided.map { (input, decision) -> Item(input.occurrenceId, input.title, decision.arm, decision.reason) }
            val decidedIds = items.map { it.id }.toSet()
            val waiting = SmartArming.eligible(open, now).count { it.occurrenceId !in decidedIds }
            if (items.isEmpty() && waiting == 0) return SmartArmingReport(nothingToDecide(inWindow, window), emptyList())

            val armed = items.count { it.armed }
            val sentences = buildList {
                if (items.isNotEmpty()) add("Armed $armed and left ${items.size - armed} off, of the events $window you haven’t set yourself.")
                if (waiting > 0) {
                    add("Still to check: ${events(waiting)} $window, the next time CALarm syncs while open.")
                    if (defaultAlarm != null) add("Until then your default alarm ($defaultAlarm) rings.")
                }
                decided.mapNotNull { it.second.decidedAt }.maxOrNull()?.let { add("Last decision ${timeText(it, zone, locale)}.") }
            }
            return SmartArmingReport(sentences.joinToString(" "), items)
        }

        /** Says who already decided, so an idle feature does not look broken. */
        private fun nothingToDecide(inWindow: List<SmartArmingCandidate>, window: String): String {
            val (mine, rest) = inWindow.partition { it.hasUserChoice }
            val declined = rest.count { it.isDeclined }
            val busy = rest.count { !it.isDeclined && it.keepsDefault }
            val parts = buildList {
                if (mine.isNotEmpty()) add("${mine.size} you set yourself")
                if (declined > 0) add("$declined you declined")
                if (busy > 0) add("$busy shared only as busy, so your default alarm rings")
            }
            if (parts.isEmpty()) return "Nothing to decide right now."
            return "Nothing to decide. Of the ${events(inWindow.size)} $window, ${parts.joinToString(", ")}."
        }

        /** Event detail's line for an event the model decided. */
        fun eventNote(mark: SmartArmingMark, zone: ZoneId = ZoneId.systemDefault(), locale: Locale = Locale.getDefault()): String {
            val time = mark.decidedAt?.let { " ${timeText(it, zone, locale)}" }.orEmpty()
            return if (mark.armed) {
                "Armed by smart arming$time: ${mark.reason}. Turn it off and it stays off."
            } else {
                "Left off by smart arming$time: ${mark.reason}. It will not ring unless you add an alarm."
            }
        }

        private fun events(count: Int): String = "$count event${if (count == 1) "" else "s"}"

        private fun timeText(epochSecond: Long, zone: ZoneId, locale: Locale): String {
            val time = Instant.ofEpochSecond(epochSecond).atZone(zone)
            val day = DateTimeFormatter.ofPattern("EEE", locale).format(time)
            return "$day ${DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale).format(time)}"
        }
    }
}

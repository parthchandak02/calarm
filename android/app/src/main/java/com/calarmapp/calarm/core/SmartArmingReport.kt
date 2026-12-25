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
        /** The square beside it says whether it rings. */
        val detail: String get() = SmartArming.shortReason(reason)
        val spoken: String get() = "$title, ${if (armed) "armed" else "left off"}: $reason"
    }

    companion object {
        fun make(
            candidates: List<SmartArmingCandidate>,
            decisions: Map<String, SmartArmingDecision>,
            hasDefaultAlarm: Boolean,
            now: Instant,
            zone: ZoneId = ZoneId.systemDefault(),
            locale: Locale = Locale.getDefault(),
            rulesKey: String? = null,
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
                if (decision == null || SmartArming.needsClassification(decision, SmartArming.inputKey(input), rulesKey)) null else input to decision
            }
            val items = decided.map { (input, decision) -> Item(input.occurrenceId, input.title, decision.arm, decision.reason) }
            val decidedIds = items.map { it.id }.toSet()
            val waiting = SmartArming.eligible(open, now).count { it.occurrenceId !in decidedIds }
            if (items.isEmpty() && waiting == 0) return SmartArmingReport(nothingToDecide(inWindow), emptyList())

            val armed = items.count { it.armed }
            val parts = buildList {
                if (items.isNotEmpty()) {
                    add("$armed armed")
                    add("${items.size - armed} left off")
                }
                if (waiting > 0) add("$waiting not checked yet${if (hasDefaultAlarm) " (default alarm rings)" else ""}")
                decided.mapNotNull { it.second.decidedAt }.maxOrNull()?.let { add("checked ${timeText(it, zone, locale)}") }
            }
            return SmartArmingReport(parts.joinToString(" · "), items)
        }

        /** Says who already decided, so an idle feature does not look broken. */
        private fun nothingToDecide(inWindow: List<SmartArmingCandidate>): String {
            val (mine, rest) = inWindow.partition { it.hasUserChoice }
            val declined = rest.count { it.isDeclined }
            val busy = rest.count { !it.isDeclined && it.keepsDefault }
            val parts = buildList {
                if (mine.isNotEmpty()) add("${mine.size} set by you")
                if (declined > 0) add("$declined declined")
                if (busy > 0) add("$busy only “busy” (default alarm rings)")
            }
            if (parts.isEmpty()) return "Nothing to decide right now."
            return "Nothing to decide: ${parts.joinToString(" · ")}"
        }

        /** Event detail's line for an event the model decided, with the whole reason. */
        fun eventNote(mark: SmartArmingMark): String = "${if (mark.armed) "Armed" else "Left off"} by smart arming: ${mark.reason}"

        private fun timeText(epochSecond: Long, zone: ZoneId, locale: Locale): String {
            val time = Instant.ofEpochSecond(epochSecond).atZone(zone)
            val day = DateTimeFormatter.ofPattern("EEE", locale).format(time)
            return "$day ${DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale).format(time)}"
        }
    }
}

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

            val open = SmartArming.eligible(inWindow, now)
            if (open.isEmpty()) return SmartArmingReport(nothingToDecide(inWindow, window, defaultAlarm), emptyList())

            val decided = open.mapNotNull { input ->
                val decision = decisions[input.occurrenceId]
                if (decision == null || SmartArming.needsClassification(decision, SmartArming.inputKey(input))) null else input to decision
            }
            val items = decided.map { (input, decision) -> Item(input.occurrenceId, input.title, decision.arm, decision.reason) }
            val armed = items.count { it.armed }
            val waiting = open.size - items.size

            val sentences = buildList {
                if (items.isNotEmpty()) add("Armed $armed and left ${items.size - armed} off, of the events $window that had no alarm.")
                if (waiting > 0) add("Still to check: ${events(waiting)} $window, the next time CALarm syncs while open.")
                decided.mapNotNull { it.second.decidedAt }.maxOrNull()?.let { add("Last decision ${timeText(it, zone, locale)}.") }
            }
            return SmartArmingReport(sentences.joinToString(" "), items)
        }

        /** Says who already decided, so an idle feature does not look broken. */
        private fun nothingToDecide(inWindow: List<SmartArmingCandidate>, window: String, defaultAlarm: String?): String {
            val (mine, rest) = inWindow.partition { it.hasUserChoice }
            val byDefault = rest.count { it.isArmedWithoutModel }
            val declined = rest.size - byDefault
            val alarm = defaultAlarm?.let { "your default alarm ($it)" } ?: "your default alarm"

            val parts = buildList {
                if (byDefault > 0) add("$byDefault already ${if (byDefault == 1) "rings" else "ring"} from $alarm")
                if (mine.isNotEmpty()) add("${mine.size} you set yourself")
                if (declined > 0) add("$declined you declined")
            }
            val text = if (byDefault == inWindow.size && byDefault > 1) {
                "Nothing to decide. All $byDefault events $window already ring from $alarm."
            } else {
                "Nothing to decide. Of the ${events(inWindow.size)} $window, ${parts.joinToString(", ")}."
            }
            return if (byDefault == 0) text else "$text Smart arming only looks at events with no alarm. With the default alarm OFF it would choose, and events it leaves off would not ring."
        }

        /** Event detail's line for an event the model armed. */
        fun eventNote(reason: String, decidedAt: Long?, zone: ZoneId = ZoneId.systemDefault(), locale: Locale = Locale.getDefault()): String {
            val time = decidedAt?.let { " ${timeText(it, zone, locale)}" }.orEmpty()
            return "Armed by smart arming$time: $reason. Turn it off and it stays off."
        }

        private fun events(count: Int): String = "$count event${if (count == 1) "" else "s"}"

        private fun timeText(epochSecond: Long, zone: ZoneId, locale: Locale): String {
            val time = Instant.ofEpochSecond(epochSecond).atZone(zone)
            val day = DateTimeFormatter.ofPattern("EEE", locale).format(time)
            return "$day ${DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale).format(time)}"
        }
    }
}

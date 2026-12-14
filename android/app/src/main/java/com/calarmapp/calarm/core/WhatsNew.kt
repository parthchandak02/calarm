package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

@Serializable
data class WhatsNewNote(val title: String, val detail: String, val platforms: List<String>? = null)

@Serializable
data class WhatsNewRelease(val version: String, val date: String, val platforms: List<String>? = null, val notes: List<WhatsNewNote>)

/**
 * The user-facing changelog: a short "thanks for updating" note after an update, and every
 * version in Settings → What's new (iOS `WhatsNew`; keep the rules alike). The text is
 * `Calarm/WhatsNew/whats-new.json` at the repo root, the one source for both apps, packaged
 * here as an asset by app/build.gradle.kts.
 */
object WhatsNew {
    const val PLATFORM = "android"
    const val ASSET = "whats-new.json"
    /** Same key as iOS: the version whose notes were seen, or the version a fresh install started on. */
    const val LAST_SEEN_KEY = "calarm.whatsNew.lastSeenVersion"

    @Serializable
    private data class File(val versions: List<WhatsNewRelease>)

    private val json = Json { ignoreUnknownKeys = true }

    /** Releases and notes for [platform], newest first; bad JSON gives none rather than a crash. */
    fun parse(text: String, platform: String = PLATFORM): List<WhatsNewRelease> {
        val file = runCatching { json.decodeFromString<File>(text) }.getOrNull() ?: return emptyList()
        return file.versions
            .filter { applies(it.platforms, platform) }
            .map { release -> release.copy(notes = release.notes.filter { applies(it.platforms, platform) }) }
            .filter { it.notes.isNotEmpty() }
            .sortedWith { a, b -> compare(b.version, a.version) }
    }

    /** Numeric, part by part, missing parts read as 0: "1.0" == "1.0.0" < "1.0.2" < "1.0.10"; "-staging" is ignored. */
    fun compare(a: String, b: String): Int {
        val left = numbers(a)
        val right = numbers(b)
        for (i in 0 until maxOf(left.size, right.size)) {
            val l = left.getOrElse(i) { 0 }
            val r = right.getOrElse(i) { 0 }
            if (l != r) return l.compareTo(r)
        }
        return 0
    }

    /**
     * What to store the first time this runs on an install. A fresh install starts on [current] and is
     * told nothing; someone who used an earlier version gets the notes of [current].
     */
    fun initialLastSeen(isReturningUser: Boolean, current: String, releases: List<WhatsNewRelease>): String {
        if (!isReturningUser) return current
        return releases.firstOrNull { compare(it.version, current) < 0 }?.version ?: "0"
    }

    /** Releases after [lastSeen] up to and including [current], newest first. */
    fun releasesToAnnounce(releases: List<WhatsNewRelease>, lastSeen: String?, current: String): List<WhatsNewRelease> {
        if (lastSeen.isNullOrEmpty()) return emptyList()
        return releases.filter { compare(it.version, lastSeen) > 0 && compare(it.version, current) <= 0 }
    }

    /** "14 Dec 2026" for `yyyy-MM-dd`; the raw text if it does not parse. */
    fun displayDate(raw: String, locale: Locale = Locale.getDefault()): String =
        runCatching { LocalDate.parse(raw).format(DateTimeFormatter.ofPattern("d MMM yyyy", locale)) }.getOrDefault(raw)

    /** "Pick your alarm sound · Rings again if you miss it · +7 more". */
    fun headlines(releases: List<WhatsNewRelease>): String {
        val titles = releases.flatMap { it.notes }.map { it.title }
        val shown = titles.take(2).joinToString(" · ")
        return if (titles.size > 2) "$shown · +${titles.size - 2} more" else shown
    }

    private fun applies(platforms: List<String>?, platform: String) = platforms.isNullOrEmpty() || platform in platforms

    private fun numbers(version: String) = version.split('.').map { part -> part.takeWhile(Char::isDigit).toIntOrNull() ?: 0 }
}

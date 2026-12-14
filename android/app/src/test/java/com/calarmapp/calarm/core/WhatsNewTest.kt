package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.util.Locale

class WhatsNewTest {
    private fun release(v: String) = WhatsNewRelease(v, "2026-12-14", notes = listOf(WhatsNewNote("t$v", "d")))
    private val releases = listOf(release("1.0.3"), release("1.0.2"), release("1.0.1"), release("1.0"))

    @Test fun compareIsNumericAndPadsMissingParts() {
        assertEquals(0, WhatsNew.compare("1.0", "1.0.0"))
        assertTrue(WhatsNew.compare("1.0.2", "1.0.10") < 0)
        assertTrue(WhatsNew.compare("2.0", "1.9.9") > 0)
        assertEquals(0, WhatsNew.compare("1.0.2-staging", "1.0.2"))
    }

    @Test fun freshInstallStartsOnCurrentAndSeesNothing() {
        val lastSeen = WhatsNew.initialLastSeen(isReturningUser = false, current = "1.0.2", releases = releases)
        assertEquals("1.0.2", lastSeen)
        assertTrue(WhatsNew.releasesToAnnounce(releases, lastSeen, "1.0.2").isEmpty())
    }

    @Test fun returningUserWithoutStoredVersionSeesOnlyCurrent() {
        val lastSeen = WhatsNew.initialLastSeen(isReturningUser = true, current = "1.0.2", releases = releases)
        assertEquals("1.0.1", lastSeen)
        assertEquals(listOf("1.0.2"), WhatsNew.releasesToAnnounce(releases, lastSeen, "1.0.2").map { it.version })
        assertEquals("0", WhatsNew.initialLastSeen(isReturningUser = true, current = "1.0", releases = releases))
    }

    @Test fun skippedVersionsAreAnnouncedTogetherNewestFirst() {
        assertEquals(listOf("1.0.3", "1.0.2", "1.0.1"), WhatsNew.releasesToAnnounce(releases, "1.0", "1.0.3").map { it.version })
    }

    @Test fun nothingWhenUpToDateDowngradedUnsetOrWithoutNotes() {
        assertTrue(WhatsNew.releasesToAnnounce(releases, "1.0.2", "1.0.2").isEmpty())
        assertTrue(WhatsNew.releasesToAnnounce(releases, "1.0.3", "1.0.2").isEmpty())
        assertTrue(WhatsNew.releasesToAnnounce(releases, null, "1.0.2").isEmpty())
        assertTrue(WhatsNew.releasesToAnnounce(releases, "1.0.3", "1.0.4").isEmpty())
    }

    @Test fun platformFilterDropsOtherPlatformsReleasesAndNotes() {
        val json = """
            {"versions":[
              {"version":"1.0.2","date":"2026-12-14","notes":[{"title":"Both","detail":"x"},{"title":"Phone","detail":"x","platforms":["ios"]}]},
              {"version":"1.0.1","date":"2026-12-07","platforms":["ios"],"notes":[{"title":"A","detail":"x"}]}
            ]}
        """.trimIndent()
        val parsed = WhatsNew.parse(json)
        assertEquals(listOf("1.0.2"), parsed.map { it.version })
        assertEquals(listOf("Both"), parsed.single().notes.map { it.title })
        assertTrue(WhatsNew.parse("nope").isEmpty())
    }

    @Test fun headlinesAndDate() {
        assertEquals("t1.0.3 · t1.0.2 · +2 more", WhatsNew.headlines(releases))
        assertEquals("t1.0.3", WhatsNew.headlines(releases.take(1)))
        assertEquals("14 Dec 2026", WhatsNew.displayDate("2026-12-14", Locale.UK))
        assertEquals("soon", WhatsNew.displayDate("soon"))
    }

    /** The shipped file (shared with iOS) parses, has no notes newer than the app, and keeps notes short. */
    @Test fun shippedFileParsesAndFitsTheAppVersion() {
        val text = File("../../Calarm/WhatsNew/whats-new.json").readText()
        val gradle = File("build.gradle.kts").readText()
        val versionName = Regex("""versionName = "([0-9.]+)"""").find(gradle)!!.groupValues[1]
        val parsed = WhatsNew.parse(text)
        assertFalse(parsed.isEmpty())
        assertTrue("notes for ${parsed.first().version}, app is $versionName", WhatsNew.compare(parsed.first().version, versionName) <= 0)
        parsed.flatMap { it.notes }.forEach {
            assertTrue(it.title, it.title.length <= 40)
            assertTrue(it.detail, it.detail.length <= 160)
        }
    }
}

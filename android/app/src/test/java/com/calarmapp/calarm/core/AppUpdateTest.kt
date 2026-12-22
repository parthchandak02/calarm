package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import java.time.Instant

class AppUpdateTest {
    private val now = Instant.ofEpochSecond(1_800_000_000)
    private val rules = AppUpdate(InMemoryStore(), installed = 4)

    @Test fun `asks once a day while up to date`() {
        assertTrue(rules.isCheckDue(now))
        rules.recordCheck(AppUpdateState.None, 4, now)
        assertFalse(rules.isCheckDue(now.plus(Duration.ofHours(23))))
        assertTrue(rules.isCheckDue(now.plus(Duration.ofHours(24))))
    }

    @Test fun `a known update is followed on every open`() {
        rules.recordCheck(AppUpdateState.Available, 5, now)
        assertEquals(AppUpdateState.Available, rules.known())
        assertTrue(rules.isCheckDue(now.plusSeconds(5)))
        rules.recordCheck(AppUpdateState.None, 4, now.plusSeconds(5))
        assertFalse(rules.isCheckDue(now.plusSeconds(10)))
    }

    @Test fun `once installed, a stored update is no longer offered`() {
        val store = InMemoryStore()
        AppUpdate(store, installed = 4).recordCheck(AppUpdateState.Ready, 5, now)
        assertEquals(AppUpdateState.Available, AppUpdate(store, installed = 4).known())
        assertEquals(AppUpdateState.None, AppUpdate(store, installed = 5).known())
    }

    @Test fun `restarting waits for a ring due within ten minutes`() {
        val soon = now.plus(Duration.ofMinutes(9))
        val later = now.plus(Duration.ofMinutes(11))
        assertEquals(soon, AppUpdate.ringTooCloseToRestart(listOf(later, soon), now))
        assertEquals(now, AppUpdate.ringTooCloseToRestart(listOf(now), now))
        assertNull(AppUpdate.ringTooCloseToRestart(listOf(later, now.minus(Duration.ofHours(1))), now))
        assertNull(AppUpdate.ringTooCloseToRestart(emptyList(), now))
    }

    @Test fun `closing the banner hides it for a day`() {
        assertFalse(rules.isHidden(now))
        rules.hideForADay(now)
        assertTrue(rules.isHidden(now.plusSeconds(60)))
        assertFalse(rules.isHidden(now.plus(Duration.ofHours(24))))
        rules.unhide()
        assertFalse(rules.isHidden(now.plusSeconds(60)))
    }

    @Test fun `a clock moved back neither stops checks nor hides the banner`() {
        rules.recordCheck(AppUpdateState.None, 4, now)
        rules.hideForADay(now)
        val earlier = now.minus(Duration.ofDays(7))
        assertTrue(rules.isCheckDue(earlier))
        assertFalse(rules.isHidden(earlier))
    }

    @Test fun `percent is unknown until Play knows the size`() {
        assertNull(AppUpdate.percent(0, 0))
        assertEquals(45, AppUpdate.percent(45, 100))
        assertEquals(100, AppUpdate.percent(120, 100))
    }
}

package com.calarmapp.calarm.alarm

import android.app.AlarmManager
import android.app.Application
import androidx.test.core.app.ApplicationProvider
import com.calarmapp.calarm.core.AlarmPlanner
import com.calarmapp.calarm.core.CountdownLead
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.event
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager
import java.time.Instant

/** The real scheduler against Android's AlarmManager: a sync just before a ring must not cancel it. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class InFlightRingTest {
    private val context: Application = ApplicationProvider.getApplicationContext()
    private val alarms = shadowOf(context.getSystemService(AlarmManager::class.java))
    private val scheduler = AlarmScheduler(context)
    private val meeting = event(id = "r_1", startMinutesFromNow = 60)
    private val fire = meeting.alarmOffsets.single().fireTime(meeting.start)

    private fun sync(events: List<ScheduleEvent>, now: Instant) {
        val plan = AlarmPlanner.plan(events, now)
        scheduler.replaceAll(plan.groups, CountdownLead.OFF, now, plan.inFlight)
    }

    private fun armed() = alarms.scheduledAlarms.map { it.triggerAtMs }

    private fun arm() {
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        sync(listOf(meeting), fire.minusSeconds(600))
        assertEquals(listOf(fire.toEpochMilli()), armed())
    }

    @Test fun `a sync one second before the ring keeps the alarm and the saved plan`() {
        arm()
        sync(listOf(meeting), fire.minusSeconds(1))
        assertEquals(listOf(fire.toEpochMilli()), armed())
        assertEquals(listOf(fire), DirectBootPlan.load(context).map { it.fireTime })
        DirectBootPlan.remove(context, DirectBootPlan.load(context).single().key)
        assertTrue(DirectBootPlan.load(context).isEmpty())
    }

    @Test fun `a meeting deleted one second before its ring is still cancelled`() {
        arm()
        sync(emptyList(), fire.minusSeconds(1))
        assertTrue(armed().isEmpty())
        assertTrue(DirectBootPlan.load(context).isEmpty())
    }
}

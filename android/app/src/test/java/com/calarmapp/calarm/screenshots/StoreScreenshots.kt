package com.calarmapp.calarm.screenshots

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.core.app.ApplicationProvider
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.AppUpdateState
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.data.CalendarInfo
import com.calarmapp.calarm.ui.EventScreen
import com.calarmapp.calarm.ui.ScheduleScreen
import com.calarmapp.calarm.ui.ScheduleUiState
import com.calarmapp.calarm.ui.ScheduleViewModel
import com.calarmapp.calarm.ui.SettingsSheet
import com.calarmapp.calarm.ui.theme.CalarmAccent
import com.calarmapp.calarm.ui.theme.CalarmAppearance
import com.calarmapp.calarm.ui.theme.CalarmTheme
import com.github.takahirom.roborazzi.captureScreenRoboImage
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.util.TimeZone

/**
 * Google Play phone screenshots (1080 x 2160) with sample events, rendered on the JVM so no
 * phone or emulator is needed. Skipped unless the build passes -Pscreenshots.
 * Output: app/build/outputs/roborazzi/store-*.png
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w360dp-h720dp-night-xxhdpi")
class StoreScreenshots {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val zone = ZoneId.of("America/Los_Angeles")
    private val today = LocalDate.of(2026, 12, 9)
    private val now: Instant = today.atTime(9, 17, 42).atZone(zone).toInstant()

    @Before fun setUp() {
        assumeTrue(System.getProperty("calarm.screenshots") == "true")
        TimeZone.setDefault(TimeZone.getTimeZone(zone))
    }

    private fun at(dayOffset: Long, h: Int, m: Int): Instant = today.plusDays(dayOffset).atTime(LocalTime.of(h, m)).atZone(zone).toInstant()

    private fun ev(id: String, title: String, start: Instant, minutes: Long = 30, offsets: List<AlarmOffset> = emptyList(), location: String? = null, cal: String = "1") =
        ScheduleEvent(id, title, start, start.plusSeconds(minutes * 60), location, cal, if (cal == "1") "Work" else "Personal", null, offsets)

    private val events = listOf(
        ev("1_a", "Team standup", at(0, 9, 0), 15),
        ev("2_b", "Design review", at(0, 11, 30), 60, listOf(AlarmOffset.THIRTY_MINUTES, AlarmOffset.TEN_MINUTES), location = "Studio B"),
        ev("3_c", "Lunch with Sam", at(0, 13, 0), 60, listOf(AlarmOffset.FIVE_MINUTES), cal = "2"),
        ev("4_d", "1:1 with Priya", at(0, 16, 0), 30),
        ev("5_e", "Sprint planning", at(1, 10, 0), 60, listOf(AlarmOffset.TEN_MINUTES)),
        ev("6_f", "Dentist", at(1, 15, 45), 45, listOf(AlarmOffset.SIXTY_MINUTES), cal = "2"),
        ev("7_g", "Customer call", at(2, 8, 30), 30, listOf(AlarmOffset.TEN_MINUTES)),
        ev("8_h", "Yoga", at(2, 18, 0), 60, cal = "2"),
    )

    private fun state(accent: CalarmAccent = CalarmAccent.AMBER, appearance: CalarmAppearance = CalarmAppearance.DARK) = ScheduleUiState(
        events = events,
        calendars = listOf(CalendarInfo("1", "Work", "work", null), CalendarInfo("2", "Personal", "personal", null)),
        upcomingCounts = mapOf("1" to 5, "2" to 3),
        defaultOffset = AlarmOffset.TEN_MINUTES,
        accent = accent,
        appearance = appearance,
        loaded = true,
        lastSync = now,
    )

    private val viewModel by lazy { ScheduleViewModel(ApplicationProvider.getApplicationContext<Application>()) }

    private fun shoot(name: String, content: @Composable () -> Unit) {
        compose.setContent(content)
        compose.waitForIdle()
        captureScreenRoboImage("build/outputs/roborazzi/store-$name.png")
    }

    @Test fun schedule() = shoot("1-schedule") {
        val s = state()
        CalarmTheme(s.accent, s.appearance) { ScheduleScreen(s, emptyList(), now, viewModel, {}, {}, {}) }
    }

    @Test fun event() = shoot("2-event") {
        val s = state()
        CalarmTheme(s.accent, s.appearance) { EventScreen(events[1], now, viewModel) {} }
    }

    @Test fun settings() = shoot("3-settings") {
        val s = state()
        CalarmTheme(s.accent, s.appearance) {
            ScheduleScreen(s, emptyList(), now, viewModel, {}, {}, {})
            SettingsSheet(s, emptyList(), now, viewModel, {}, {})
        }
    }

    /** Not for the store: the "thanks for updating" banner and Settings → What's new, to check them by eye. */
    @Test fun whatsNew() = shoot("whatsnew-banner") {
        val s = state()
        CalarmTheme(s.accent, s.appearance) { ScheduleScreen(s, emptyList(), now, viewModel, {}, {}, {}, whatsNew = viewModel.whatsNewReleases.take(1)) }
    }

    /** Not for the store: the update prompt and its Settings row, to check them by eye. */
    @Test fun update() = shoot("update-banner") {
        val s = state()
        CalarmTheme(s.accent, s.appearance) { ScheduleScreen(s, emptyList(), now, viewModel, {}, {}, {}, update = AppUpdateState.Available) }
    }

    @Test fun updateReady() = shoot("update-ready") {
        val s = state()
        CalarmTheme(s.accent, s.appearance) { ScheduleScreen(s, emptyList(), now, viewModel, {}, {}, {}, update = AppUpdateState.Ready) }
    }

    @Test fun updateSettings() = shoot("update-settings") {
        val s = state()
        CalarmTheme(s.accent, s.appearance) {
            ScheduleScreen(s, emptyList(), now, viewModel, {}, {}, {})
            SettingsSheet(s, emptyList(), now, viewModel, {}, {}, update = AppUpdateState.Available)
        }
    }

    @Test fun whatsNewPage() = shoot("whatsnew-page") {
        val s = state()
        CalarmTheme(s.accent, s.appearance) {
            ScheduleScreen(s, emptyList(), now, viewModel, {}, {}, {})
            SettingsSheet(s, emptyList(), now, viewModel, {}, {}, startOnWhatsNew = true)
        }
    }

    @Test fun scheduleLight() = shoot("4-schedule-light") {
        val s = state(CalarmAccent.VIOLET, CalarmAppearance.LIGHT)
        CalarmTheme(s.accent, s.appearance) { ScheduleScreen(s, emptyList(), now, viewModel, {}, {}, {}) }
    }
}

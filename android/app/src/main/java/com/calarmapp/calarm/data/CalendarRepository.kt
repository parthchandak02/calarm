package com.calarmapp.calarm.data

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import androidx.core.content.ContextCompat
import com.calarmapp.calarm.core.OccurrenceId
import java.time.Duration
import java.time.Instant

data class CalendarInfo(val id: String, val title: String, val account: String, val color: Int?)

data class RawEvent(
    val occurrenceId: String,
    val title: String,
    val start: Instant,
    val end: Instant,
    val location: String?,
    val calendarId: String,
    val calendarTitle: String,
    val calendarColor: Int?,
    val isDeclined: Boolean,
)

/**
 * Reads the system calendar provider. Every account the phone syncs (Google, Exchange and
 * Outlook through their apps, CalDAV) lands here, so Android needs no per-service API client.
 */
class CalendarRepository(private val context: Context) {
    fun hasPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    fun calendars(): List<CalendarInfo> {
        if (!hasPermission()) return emptyList()
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.CALENDAR_COLOR,
        )
        val result = mutableListOf<CalendarInfo>()
        context.contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI, projection,
            "${CalendarContract.Calendars.VISIBLE} = 1", null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                result += CalendarInfo(
                    id = c.getLong(0).toString(),
                    title = c.getString(1) ?: "Calendar",
                    account = c.getString(2) ?: "",
                    color = if (c.isNull(3)) null else c.getInt(3),
                )
            }
        }
        return result.sortedWith(compareBy({ it.account.lowercase() }, { it.title.lowercase() }))
    }

    /** Timed events from now to `days` ahead. All-day events never ring, matching iOS. */
    fun upcoming(now: Instant, days: Int, disabledCalendarIds: Set<String>): List<RawEvent> {
        if (!hasPermission()) return emptyList()
        val end = now.plus(Duration.ofDays(days.toLong()))
        val builder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(builder, now.minus(Duration.ofHours(12)).toEpochMilli())
        ContentUris.appendId(builder, end.toEpochMilli())
        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.CALENDAR_ID,
            CalendarContract.Instances.CALENDAR_DISPLAY_NAME,
            CalendarContract.Instances.DISPLAY_COLOR,
            CalendarContract.Instances.SELF_ATTENDEE_STATUS,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.STATUS,
        )
        val result = mutableListOf<RawEvent>()
        context.contentResolver.query(
            builder.build(), projection,
            "${CalendarContract.Instances.VISIBLE} = 1", null,
            "${CalendarContract.Instances.BEGIN} ASC",
        )?.use { c ->
            while (c.moveToNext()) {
                if (c.getInt(9) == 1) continue
                if (!c.isNull(10) && c.getInt(10) == CalendarContract.Events.STATUS_CANCELED) continue
                val calendarId = c.getLong(5).toString()
                if (calendarId in disabledCalendarIds) continue
                val endTime = Instant.ofEpochMilli(c.getLong(3))
                if (!endTime.isAfter(now)) continue
                val start = Instant.ofEpochMilli(c.getLong(2))
                result += RawEvent(
                    occurrenceId = OccurrenceId.of(c.getLong(0).toString(), start).rawValue,
                    title = c.getString(1)?.takeIf { it.isNotBlank() } ?: "(No title)",
                    start = start,
                    end = endTime,
                    location = c.getString(4)?.takeIf { it.isNotBlank() },
                    calendarId = calendarId,
                    calendarTitle = c.getString(6) ?: "",
                    calendarColor = if (c.isNull(7)) null else c.getInt(7),
                    isDeclined = !c.isNull(8) && c.getInt(8) == CalendarContract.Attendees.ATTENDEE_STATUS_DECLINED,
                )
            }
        }
        return result
    }
}

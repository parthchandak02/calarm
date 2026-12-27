package com.calarmapp.calarm.data

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import androidx.core.content.ContextCompat
import com.calarmapp.calarm.core.CalendarRows
import com.calarmapp.calarm.core.CalendarSelection
import com.calarmapp.calarm.core.MeetingFacts
import com.calarmapp.calarm.core.OccurrenceId
import com.calarmapp.calarm.core.RingCheck
import com.calarmapp.calarm.core.SeriesArming
import java.time.Duration
import java.time.Instant

/** [isHidden]: unticked in the phone's calendar app. */
data class CalendarInfo(val id: String, val title: String, val account: String, val color: Int?, val isHidden: Boolean = false)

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
    val facts: MeetingFacts = MeetingFacts(),
    val seriesId: String? = null,
    val isTitleHidden: Boolean = false,
)

/**
 * Reads the system calendar provider. Every account the phone syncs (Google, Exchange and
 * Outlook through their apps, CalDAV) lands here, so Android needs no per-service API client.
 */
class CalendarRepository(private val context: Context) {
    fun hasPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    /** Hidden ones too, unless the phone does not sync them: those have no events to ring for. */
    fun calendars(): List<CalendarInfo> {
        if (!hasPermission()) return emptyList()
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.CALENDAR_COLOR,
            CalendarContract.Calendars.VISIBLE,
        )
        val result = mutableListOf<CalendarInfo>()
        context.contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI, projection,
            "${CalendarContract.Calendars.VISIBLE} = 1 OR ${CalendarContract.Calendars.SYNC_EVENTS} = 1 OR " +
                "${CalendarContract.Calendars.ACCOUNT_TYPE} = '${CalendarContract.ACCOUNT_TYPE_LOCAL}'",
            null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                result += CalendarInfo(
                    id = c.getLong(0).toString(),
                    title = c.getString(1) ?: "Calendar",
                    account = c.getString(2) ?: "",
                    color = if (c.isNull(3)) null else c.getInt(3),
                    isHidden = isHidden(c.isNull(4), c.getInt(4)),
                )
            }
        }
        return result.sortedWith(compareBy({ it.account.lowercase() }, { it.title.lowercase() }))
    }

    /** An unknown value counts as shown, which rings. */
    private fun isHidden(isNull: Boolean, visible: Int): Boolean = !isNull && visible == 0

    /** Calendars shared as free/busy only. Never costs a sync: any error reads as none. */
    private fun freeBusyCalendarIds(): Set<String> = runCatching {
        context.contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI, arrayOf(CalendarContract.Calendars._ID),
            "${CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL} = ${CalendarContract.Calendars.CAL_ACCESS_FREEBUSY}", null, null,
        )?.use { c -> buildSet { while (c.moveToNext()) add(c.getLong(0).toString()) } }
    }.getOrNull().orEmpty()

    /**
     * Timed events from now to `days` ahead. All-day events never ring, matching iOS. Null when
     * the calendar could not be read, which is not the same as an empty one. A null [selection]
     * reads every calendar, for the counts in Settings.
     */
    fun upcoming(now: Instant, days: Int, selection: CalendarSelection?): List<RawEvent>? {
        if (!hasPermission()) return null
        val end = now.plus(Duration.ofDays(days.toLong()))
        val freeBusyCalendars = freeBusyCalendarIds()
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
            CalendarContract.Instances.RRULE,
            CalendarContract.Instances.ORIGINAL_ID,
            CalendarContract.Instances.AVAILABILITY,
            CalendarContract.Instances.IS_ORGANIZER,
            CalendarContract.Instances.HAS_ATTENDEE_DATA,
            CalendarContract.Instances.VISIBLE,
        )
        val result = mutableListOf<RawEvent>()
        val cursor = context.contentResolver.query(
            builder.build(), projection, null, null,
            "${CalendarContract.Instances.BEGIN} ASC",
        ) ?: return null
        cursor.use { c ->
            while (c.moveToNext()) {
                val calendarId = c.getLong(5).toString()
                val endTime = Instant.ofEpochMilli(c.getLong(3))
                val cancelled = !c.isNull(10) && c.getInt(10) == CalendarContract.Events.STATUS_CANCELED
                val isOn = selection == null || selection.isOn(calendarId, isHidden(c.isNull(16), c.getInt(16)))
                if (!CalendarRows.include(c.getInt(9) == 1, cancelled, isOn, endTime, now)) continue
                val start = Instant.ofEpochMilli(c.getLong(2))
                result += RawEvent(
                    occurrenceId = OccurrenceId.of(c.getLong(0).toString(), start).rawValue,
                    title = CalendarRows.title(c.getString(1)),
                    start = start,
                    end = endTime,
                    location = CalendarRows.location(c.getString(4)),
                    calendarId = calendarId,
                    calendarTitle = c.getString(6) ?: "",
                    calendarColor = if (c.isNull(7)) null else c.getInt(7),
                    isDeclined = !c.isNull(8) && c.getInt(8) == CalendarContract.Attendees.ATTENDEE_STATUS_DECLINED,
                    facts = MeetingFacts(
                        // The provider has no attendee count on an instance; a per-event query
                        // for it is not worth a sync's time, so the model goes without.
                        isOrganizer = if (c.isNull(14) || c.getInt(15) != 1) null else c.getString(14) == "1",
                        response = if (c.isNull(8)) null else responseText(c.getInt(8)),
                        isRecurring = !c.isNull(11) || !c.isNull(12),
                        showsAsFree = if (c.isNull(13)) null else c.getInt(13) == CalendarContract.Events.AVAILABILITY_FREE,
                    ),
                    seriesId = SeriesArming.androidSeriesId(calendarId, c.getLong(0), hasRule = !c.isNull(11), originalId = c.getString(12)),
                    isTitleHidden = calendarId in freeBusyCalendars,
                )
            }
        }
        return result
    }

    /**
     * Instances that can stand for [eventId] within a day of [start] (`RingCheck.matches`). Null
     * when the provider cannot be read (no permission, locked after a reboot, any error), which rings.
     */
    fun ringCheckRows(eventId: String, start: Instant, title: String?): List<RingCheck.Row>? = runCatching {
        if (!hasPermission()) return null
        val deleted = context.contentResolver.query(
            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId.toLong()),
            arrayOf(CalendarContract.Events.DELETED), null, null, null,
        )?.use { c -> if (c.moveToFirst()) !c.isNull(0) && c.getInt(0) == 1 else true } ?: return null
        val builder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(builder, start.minus(Duration.ofDays(1)).toEpochMilli())
        ContentUris.appendId(builder, start.plus(Duration.ofDays(1)).toEpochMilli())
        context.contentResolver.query(
            builder.build(),
            arrayOf(
                CalendarContract.Instances.BEGIN,
                CalendarContract.Instances.STATUS,
                CalendarContract.Instances.EVENT_ID,
                CalendarContract.Instances.ORIGINAL_ID,
                CalendarContract.Instances.TITLE,
            ),
            null, null, null,
        )?.use { c ->
            buildList {
                while (c.moveToNext()) {
                    if (!RingCheck.matches(eventId, title, deleted, c.getLong(2).toString(), c.getString(3), c.getString(4))) continue
                    val cancelled = !c.isNull(1) && c.getInt(1) == CalendarContract.Events.STATUS_CANCELED
                    add(RingCheck.Row(Instant.ofEpochMilli(c.getLong(0)), cancelled))
                }
            }
        }
    }.getOrNull()

    private fun responseText(status: Int): String? = when (status) {
        CalendarContract.Attendees.ATTENDEE_STATUS_ACCEPTED -> "accepted"
        CalendarContract.Attendees.ATTENDEE_STATUS_TENTATIVE -> "maybe"
        CalendarContract.Attendees.ATTENDEE_STATUS_INVITED -> "not answered"
        else -> null
    }
}

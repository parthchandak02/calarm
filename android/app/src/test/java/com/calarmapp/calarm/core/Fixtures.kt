package com.calarmapp.calarm.core

import java.time.Instant

val NOW: Instant = Instant.parse("2026-12-06T16:00:00Z")

fun event(
    id: String = "e1_100",
    title: String = "Standup",
    startMinutesFromNow: Long = 60,
    offsets: List<AlarmOffset> = listOf(AlarmOffset.TEN_MINUTES),
    busyOnly: Boolean = false,
    declined: Boolean = false,
) = ScheduleEvent(
    id = id,
    title = title,
    start = NOW.plusSeconds(startMinutesFromNow * 60),
    end = NOW.plusSeconds(startMinutesFromNow * 60 + 1800),
    calendarId = "1",
    calendarTitle = "Personal",
    alarmOffsets = offsets,
    isBusyOnly = busyOnly,
    isDeclined = declined,
)

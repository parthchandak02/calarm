package com.calarmapp.calarm.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.os.SystemClock
import android.widget.RemoteViews
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.edit
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.AndroidRemoteViews
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.calarmapp.calarm.R
import com.calarmapp.calarm.core.NextAlarmSnapshot
import com.calarmapp.calarm.core.NextAlarmSnapshot.Board
import com.calarmapp.calarm.data.SharedPrefsStore
import com.calarmapp.calarm.ui.MainActivity
import com.calarmapp.calarm.ui.theme.CalarmAccent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import java.time.Duration
import java.time.Instant
import java.time.ZoneId

/** Home-screen "Next alarm" widget (iOS `NextAlarmWidget`), in the schedule's board look. */
class NextAlarmWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, MEDIUM))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        // A widget placed after the last sync has no Glance state yet; the saved copy covers it.
        val saved = NextAlarmWidgets.saved(context)
        val accent = runCatching { CalarmAccent.from(SharedPrefsStore.preferences(context).accent).color }
            .getOrDefault(CalarmAccent.AMBER.color)
        provideContent {
            val snapshot = NextAlarmSnapshot.decode(currentState(NextAlarmWidgets.SNAPSHOT)) ?: saved
            // Read so a refresh at a ring time recomposes even when the snapshot did not change.
            currentState(NextAlarmWidgets.STAMP)
            val now = Instant.now()
            NextAlarmBoard(snapshot?.board(now) ?: Board.Stale, now, accent)
        }
    }

    companion object {
        val SMALL = DpSize(110.dp, 110.dp)
        val MEDIUM = DpSize(250.dp, 110.dp)
    }
}

class NextAlarmWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NextAlarmWidget()
}

/** Hands the widget what to show. Nothing here may fail a sync or a ring. */
object NextAlarmWidgets {
    val SNAPSHOT = stringPreferencesKey("snapshot")
    val STAMP = longPreferencesKey("stamp")
    private const val PREFS = "calarm.widget"
    private const val KEY_SNAPSHOT = "snapshot"

    fun saved(context: Context): NextAlarmSnapshot? =
        runCatching { NextAlarmSnapshot.decode(prefs(context).getString(KEY_SNAPSHOT, null)) }.getOrNull()

    /** After a sync, which runs off the main thread. */
    fun publish(context: Context, snapshot: NextAlarmSnapshot) {
        runCatching {
            prefs(context).edit { putString(KEY_SNAPSHOT, NextAlarmSnapshot.encode(snapshot)) }
            runBlocking { refresh(context) }
        }
    }

    /** At a ring the board moves on to the next alarm; [pending] is the receiver's `goAsync()`. */
    fun refreshAsync(context: Context, pending: BroadcastReceiver.PendingResult?) {
        CoroutineScope(Dispatchers.Default).launch {
            try {
                refresh(context.applicationContext)
            } finally {
                pending?.finish()
            }
        }
    }

    private suspend fun refresh(context: Context) {
        runCatching {
            val text = prefs(context).getString(KEY_SNAPSHOT, null).orEmpty()
            val widget = NextAlarmWidget()
            GlanceAppWidgetManager(context).getGlanceIds(NextAlarmWidget::class.java).forEach { id ->
                updateAppWidgetState(context, id) {
                    it[SNAPSHOT] = text
                    it[STAMP] = System.currentTimeMillis()
                }
                widget.update(context, id)
            }
        }
    }

    // Credential-protected storage: throws before the first unlock, hence the runCatching above.
    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}

private val Background = Color(0xFF0B0B0C)
private val Dim = Color.White.copy(alpha = 0.55f)

@Composable
private fun NextAlarmBoard(board: Board, now: Instant, accent: Color) {
    val context = LocalContext.current
    val next = (board as? Board.Next)?.ring
    Row(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(Background)
            .cornerRadius(16.dp)
            .padding(14.dp)
            .clickable(actionStartActivity(MainActivity.openEvent(context, next?.eventId))),
    ) {
        Column(modifier = GlanceModifier.defaultWeight().fillMaxHeight()) {
            Label(headline(board), if (next == null) Dim else accent, 10.sp)
            Spacer(GlanceModifier.height(6.dp))
            if (next != null) {
                Text(next.title, style = titleStyle(14.sp), maxLines = 2)
                Spacer(GlanceModifier.defaultWeight())
                Label(NextAlarmSnapshot.ringLabel(next.fireTime, now, ZoneId.systemDefault()), Dim, 9.sp)
                Spacer(GlanceModifier.height(4.dp))
                AndroidRemoteViews(countdown(context, next.fireTime, now, accent))
            } else {
                Spacer(GlanceModifier.defaultWeight())
                Label(detail(board), Dim, 9.sp)
            }
        }
        if (LocalSize.current.width >= NextAlarmWidget.MEDIUM.width) {
            Spacer(GlanceModifier.width(14.dp))
            Column(modifier = GlanceModifier.defaultWeight().fillMaxHeight()) {
                Label("THEN", Dim, 10.sp)
                val following = (board as? Board.Next)?.following.orEmpty()
                if (following.isEmpty()) Label("-", Dim, 10.sp)
                following.forEach { ring ->
                    Spacer(GlanceModifier.height(8.dp))
                    Column(modifier = GlanceModifier.clickable(actionStartActivity(MainActivity.openEvent(context, ring.eventId)))) {
                        Label(NextAlarmSnapshot.ringLabel(ring.fireTime, now, ZoneId.systemDefault()).removePrefix("RINGS "), accent, 9.sp)
                        Text(ring.title, style = titleStyle(12.sp), maxLines = 1)
                    }
                }
            }
        }
    }
}

/** The system chronometer ticks on its own, as in the countdown notification; Glance has none. */
private fun countdown(context: Context, fire: Instant, now: Instant, accent: Color): RemoteViews =
    RemoteViews(context.packageName, R.layout.widget_countdown).apply {
        val base = SystemClock.elapsedRealtime() + Duration.between(now, fire).toMillis()
        setChronometer(R.id.widget_countdown, base, null, true)
        setChronometerCountDown(R.id.widget_countdown, true)
        setTextColor(R.id.widget_countdown, accent.toArgb())
    }

@Composable
private fun Label(text: String, color: Color, size: TextUnit) =
    Text(text, style = TextStyle(color = ColorProvider(color), fontSize = size, fontFamily = FontFamily.Monospace), maxLines = 1)

private fun titleStyle(size: TextUnit) =
    TextStyle(color = ColorProvider(Color.White), fontSize = size, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace)

private fun headline(board: Board) = when (board) {
    is Board.Next -> "NEXT ALARM"
    is Board.Paused -> "ALARMS PAUSED"
    Board.Idle -> NextAlarmSnapshot.IDLE_LABEL
    Board.Stale -> NextAlarmSnapshot.STALE_LABEL
}

private fun detail(board: Board) = when (board) {
    is Board.Paused -> NextAlarmSnapshot.pausedLabel(board.until, ZoneId.systemDefault())
    Board.Idle -> "TAP A SQUARE TO ARM"
    Board.Stale -> "TO REFRESH ALARMS"
    is Board.Next -> ""
}

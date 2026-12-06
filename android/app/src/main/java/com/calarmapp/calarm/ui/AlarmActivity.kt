package com.calarmapp.calarm.ui

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.calarmapp.calarm.alarm.AlarmNotifications
import com.calarmapp.calarm.alarm.AlarmReceiver
import com.calarmapp.calarm.data.SharedPrefsStore
import com.calarmapp.calarm.ui.components.BoardButton
import com.calarmapp.calarm.ui.components.DateTile
import com.calarmapp.calarm.ui.theme.CalarmAccent
import com.calarmapp.calarm.ui.theme.CalarmAppearance
import com.calarmapp.calarm.ui.theme.CalarmTheme
import com.calarmapp.calarm.ui.theme.CalarmType
import com.calarmapp.calarm.ui.theme.LocalCalarm
import java.time.Instant

/** The full-screen ring over the lock screen, in the board style. The service owns the sound. */
class AlarmActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setShowWhenLocked(true)
        setTurnScreenOn(true)
        val title = intent.getStringExtra(AlarmReceiver.EXTRA_TITLE).orEmpty()
        val start = intent.getLongExtra(AlarmReceiver.EXTRA_EVENT_START, 0L)
        val prefs = SharedPrefsStore.preferences(this)
        setContent {
            CalarmTheme(CalarmAccent.from(prefs.accent), CalarmAppearance.from(prefs.appearance)) {
                val c = LocalCalarm.current
                Column(
                    Modifier.fillMaxSize().background(c.background).padding(32.dp),
                    verticalArrangement = Arrangement.Center,
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text("RINGING", style = CalarmType.boardLabel, color = c.accent)
                    Spacer(Modifier.height(16.dp))
                    if (start > 0) {
                        Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                            Instant.ofEpochMilli(start).shortTimeText().split(" ").forEach { DateTile(it, lit = true, style = CalarmType.title2) }
                        }
                        Spacer(Modifier.height(24.dp))
                    }
                    Text(title, style = CalarmType.title2, color = c.textPrimary, textAlign = TextAlign.Center)
                    Spacer(Modifier.height(48.dp))
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        BoardButton("Snooze", {
                            AlarmReceiver.snooze(this@AlarmActivity, title, start)
                            finish()
                        }, Modifier.weight(1f))
                        BoardButton("Stop", {
                            AlarmNotifications.dismiss(this@AlarmActivity)
                            finish()
                        }, Modifier.weight(1f), prominent = true)
                    }
                }
            }
        }
    }
}

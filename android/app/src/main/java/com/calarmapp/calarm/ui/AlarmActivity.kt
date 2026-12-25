package com.calarmapp.calarm.ui

import android.content.Intent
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.calarmapp.calarm.alarm.AlarmReceiver
import com.calarmapp.calarm.alarm.AlarmRingService
import com.calarmapp.calarm.alarm.RingInfo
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
    private var shown by mutableStateOf<RingInfo?>(null)

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        shown = AlarmRingService.ringing.value ?: RingInfo.from(intent)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setShowWhenLocked(true)
        setTurnScreenOn(true)
        shown = AlarmRingService.ringing.value ?: RingInfo.from(intent)
        val prefs = SharedPrefsStore.preferencesOrDefaults(this)
        setContent {
            val ring = shown ?: return@setContent
            val title = ring.title
            val start = ring.eventStart.toEpochMilli()
            LaunchedEffect(Unit) {
                // This one screen serves every ring: it moves on to a second meeting, and closes
                // when the sound ends, or it offered to stop an alarm that was already over.
                var sounded = false
                AlarmRingService.ringing.collect { current ->
                    if (current != null) {
                        sounded = true
                        shown = current
                    } else if (sounded) {
                        finish()
                    }
                }
            }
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
                            AlarmReceiver.snooze(this@AlarmActivity, ring)
                            finish()
                        }, Modifier.weight(1f))
                        BoardButton("Stop", {
                            AlarmReceiver.stop(this@AlarmActivity, ring)
                            finish()
                        }, Modifier.weight(1f), prominent = true)
                    }
                }
            }
        }
    }
}

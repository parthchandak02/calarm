package com.calarmapp.calarm.ui

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.calarmapp.calarm.alarm.AlarmNotifications
import com.calarmapp.calarm.alarm.AlarmReceiver
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** The full-screen ring, shown over the lock screen. The notification owns the sound. */
class AlarmActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setShowWhenLocked(true)
        setTurnScreenOn(true)
        val title = intent.getStringExtra(AlarmReceiver.EXTRA_TITLE).orEmpty()
        val start = intent.getLongExtra(AlarmReceiver.EXTRA_EVENT_START, 0L)
        val startText = if (start > 0) {
            Instant.ofEpochMilli(start).atZone(ZoneId.systemDefault()).toLocalTime()
                .format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT))
        } else {
            ""
        }
        setContent {
            CalarmTheme {
                Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
                    Column(
                        Modifier.fillMaxSize().padding(32.dp),
                        verticalArrangement = Arrangement.Center,
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        if (startText.isNotEmpty()) FlapTile(startText, large = true)
                        Spacer(Modifier.height(24.dp))
                        Text(title, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                        Spacer(Modifier.height(48.dp))
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            OutlinedButton(onClick = {
                                AlarmReceiver.snooze(this@AlarmActivity, title, start)
                                finish()
                            }, modifier = Modifier.weight(1f)) { Text("Snooze") }
                            Button(
                                onClick = {
                                    AlarmNotifications.dismiss(this@AlarmActivity)
                                    finish()
                                },
                                colors = ButtonDefaults.buttonColors(containerColor = CalarmColors.amber),
                                modifier = Modifier.weight(1f),
                            ) { Text("Stop") }
                        }
                    }
                }
            }
        }
    }
}

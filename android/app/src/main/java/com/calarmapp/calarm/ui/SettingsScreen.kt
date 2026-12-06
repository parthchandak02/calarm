package com.calarmapp.calarm.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.CalendarSelectionPolicy
import com.calarmapp.calarm.core.CountdownLead
import com.calarmapp.calarm.core.SnoozeDuration

@Composable
fun SettingsScreen(state: ScheduleUiState, viewModel: ScheduleViewModel, onClose: () -> Unit) {
    Scaffold(containerColor = MaterialTheme.colorScheme.background) { padding ->
        LazyColumn(Modifier.fillMaxSize().padding(padding).padding(horizontal = 20.dp)) {
            item {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 12.dp)) {
                    Text("Settings", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Black)
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = onClose) { Text("Done") }
                }
            }
            item { Section("DEFAULT ALARM FOR NEW EVENTS") }
            item {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    AlarmOffset.defaultPreferenceOptions.forEach { offset ->
                        FilterChip(
                            selected = state.defaultOffset == offset,
                            onClick = { viewModel.setDefaultOffset(offset) },
                            label = { Text(offset.title) },
                        )
                    }
                }
            }
            item { Section("SNOOZE") }
            item {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SnoozeDuration.entries.forEach { snooze ->
                        FilterChip(
                            selected = state.snooze == snooze,
                            onClick = { viewModel.setSnooze(snooze) },
                            label = { Text(snooze.title) },
                        )
                    }
                }
            }
            item { Section("COUNTDOWN NOTIFICATION") }
            item {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CountdownLead.entries.forEach { lead ->
                        FilterChip(
                            selected = state.countdownLead == lead,
                            onClick = { viewModel.setCountdownLead(lead) },
                            label = { Text(lead.title) },
                        )
                    }
                }
            }
            item { Section("DECLINED MEETINGS") }
            item {
                ToggleRow(
                    title = "Ring for declined meetings",
                    detail = "Off: a meeting you declined shows but stays silent unless you arm it.",
                    checked = state.ringDeclined,
                    onChange = viewModel::setRingDeclined,
                )
            }
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Section("CALENDARS")
                    Spacer(Modifier.weight(1f))
                    CalendarSelectionPolicy.bulkAction(state.calendars.map { it.id !in state.disabledCalendars })?.let { action ->
                        TextButton(onClick = { viewModel.setAllCalendarsEnabled(action.enables) }) { Text(action.title) }
                    }
                }
            }
            items(state.calendars, key = { it.id }) { calendar ->
                ToggleRow(
                    title = calendar.title,
                    detail = calendar.account,
                    checked = calendar.id !in state.disabledCalendars,
                    onChange = { viewModel.setCalendarEnabled(calendar.id, it) },
                )
            }
            item {
                Text(
                    "All-day events are always skipped. ${state.scheduledCount} alarms set with Android.",
                    color = CalarmColors.muted,
                    style = MaterialTheme.typography.bodySmall,
                    modifier = Modifier.padding(vertical = 24.dp),
                )
            }
        }
    }
}

@Composable
private fun Section(title: String) {
    Text(
        title,
        color = CalarmColors.muted,
        letterSpacing = 1.5.sp,
        style = MaterialTheme.typography.labelMedium,
        modifier = Modifier.padding(top = 24.dp, bottom = 8.dp),
    )
}

@Composable
private fun ToggleRow(title: String, detail: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable { onChange(!checked) }.padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title)
            if (detail.isNotEmpty()) Text(detail, color = CalarmColors.muted, style = MaterialTheme.typography.bodySmall)
        }
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

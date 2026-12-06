package com.calarmapp.calarm.ui

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.calarmapp.calarm.alarm.AlarmNotifications
import com.calarmapp.calarm.alarm.SyncWorker

class MainActivity : ComponentActivity() {
    private val viewModel: ScheduleViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        AlarmNotifications.ensureChannel(this)
        SyncWorker.schedule(this)
        setContent {
            CalarmTheme {
                val state by viewModel.state.collectAsStateWithLifecycle()
                var showSettings by rememberSaveable { mutableStateOf(false) }
                var permissionTick by remember { mutableIntStateOf(0) }
                LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
                    permissionTick++
                    viewModel.refresh()
                }
                val permissions = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
                    permissionTick++
                    viewModel.refresh()
                }
                val setup = setupState(permissionTick)
                BackHandler(enabled = showSettings) { showSettings = false }
                if (showSettings) {
                    SettingsScreen(state, viewModel, onClose = { showSettings = false })
                } else {
                    ScheduleScreen(
                        state = state,
                        setup = setup,
                        viewModel = viewModel,
                        onOpenSettings = { showSettings = true },
                        onFix = { step -> fix(step) { permissions.launch(it) } },
                    )
                }
            }
        }
    }

    @Composable
    private fun setupState(@Suppress("UNUSED_PARAMETER") tick: Int): List<SetupStep> = buildList {
        if (!granted(Manifest.permission.READ_CALENDAR)) add(SetupStep.CALENDAR)
        if (Build.VERSION.SDK_INT >= 33 && !granted(Manifest.permission.POST_NOTIFICATIONS)) add(SetupStep.NOTIFICATIONS)
        if (Build.VERSION.SDK_INT >= 31 && !getSystemService(AlarmManager::class.java).canScheduleExactAlarms()) {
            add(SetupStep.EXACT_ALARMS)
        }
        if (Build.VERSION.SDK_INT >= 34 && !getSystemService(NotificationManager::class.java).canUseFullScreenIntent()) {
            add(SetupStep.FULL_SCREEN)
        }
    }

    private fun granted(permission: String) =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun fix(step: SetupStep, request: (Array<String>) -> Unit) {
        val packageUri = Uri.parse("package:$packageName")
        when (step) {
            SetupStep.CALENDAR -> request(arrayOf(Manifest.permission.READ_CALENDAR))
            SetupStep.NOTIFICATIONS -> if (Build.VERSION.SDK_INT >= 33) {
                request(arrayOf(Manifest.permission.POST_NOTIFICATIONS))
            }
            SetupStep.EXACT_ALARMS -> if (Build.VERSION.SDK_INT >= 31) {
                startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, packageUri))
            }
            SetupStep.FULL_SCREEN -> if (Build.VERSION.SDK_INT >= 34) {
                startActivity(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, packageUri))
            }
        }
    }
}

enum class SetupStep(val title: String, val detail: String) {
    CALENDAR("Allow calendar access", "CALarm reads your calendars to know when to ring."),
    NOTIFICATIONS("Allow notifications", "Alarms ring through a notification."),
    EXACT_ALARMS("Allow alarms", "Without this, Android may ring late or not at all."),
    FULL_SCREEN("Allow full-screen alarms", "Lets an alarm take over the lock screen."),
}

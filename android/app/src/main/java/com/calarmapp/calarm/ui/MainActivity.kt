package com.calarmapp.calarm.ui

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.toArgb
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.calarmapp.calarm.BuildConfig
import com.calarmapp.calarm.alarm.AlarmNotifications
import com.calarmapp.calarm.alarm.AlarmRingService
import com.calarmapp.calarm.alarm.SyncWorker
import com.calarmapp.calarm.core.AppUpdateState
import com.calarmapp.calarm.core.RingHealth
import com.calarmapp.calarm.core.Tip
import com.calarmapp.calarm.ui.theme.CalarmTheme
import com.calarmapp.calarm.ui.theme.LocalCalarm
import com.google.android.play.core.install.model.ActivityResult
import kotlinx.coroutines.delay
import java.time.Instant

class MainActivity : ComponentActivity() {
    private val viewModel: ScheduleViewModel by viewModels()

    /** An event a notification asked to open (iOS: the Live Activity's `calarm://` deep link). */
    private var pendingEventId by mutableStateOf<String?>(null)

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        pendingEventId = intent.getStringExtra(EXTRA_OPEN_EVENT)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) pendingEventId = intent.getStringExtra(EXTRA_OPEN_EVENT)
        AlarmNotifications.ensureChannel(this)
        SyncWorker.schedule(this)
        setContent {
            val state by viewModel.state.collectAsStateWithLifecycle()
            CalarmTheme(state.accent, state.appearance) {
                val palette = LocalCalarm.current
                LaunchedEffect(palette.isDark) {
                    val bar = palette.background.toArgb()
                    val style = if (palette.isDark) SystemBarStyle.dark(bar) else SystemBarStyle.light(bar, bar)
                    enableEdgeToEdge(statusBarStyle = style, navigationBarStyle = style)
                }
                var now by remember { mutableStateOf(Instant.now()) }
                LaunchedEffect(Unit) {
                    while (true) {
                        delay(1_000 - System.currentTimeMillis() % 1_000)
                        now = Instant.now()
                    }
                }
                var openEventId by rememberSaveable { mutableStateOf<String?>(null) }
                var showSettings by rememberSaveable { mutableStateOf(false) }
                var settingsOnWhatsNew by rememberSaveable { mutableStateOf(false) }
                val whatsNew by viewModel.whatsNew.collectAsStateWithLifecycle()
                var permissionTick by remember { mutableIntStateOf(0) }
                LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
                    permissionTick++
                    viewModel.refresh()
                    viewModel.checkForUpdate()
                }
                val update by viewModel.appUpdate.collectAsStateWithLifecycle()
                val updateHidden by viewModel.updateHidden.collectAsStateWithLifecycle()
                // Declining Play's sheet leaves the banner as it was; only a sheet that broke needs a way out.
                val updateFlow = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) {
                    if (it.resultCode == ActivityResult.RESULT_IN_APP_UPDATE_FAILED) openPlayStore()
                }
                val onUpdate: () -> Unit = {
                    if (update == AppUpdateState.Ready) {
                        viewModel.restartToUpdate(onFailure = {
                            if (!isFinishing && !isDestroyed) {
                                toast("Google Play could not install the update. Try it there.")
                                openPlayStore()
                            }
                        })?.let(::toast)
                    } else {
                        viewModel.startUpdate(updateFlow, ::openPlayStore)
                    }
                }
                val permissions = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
                    permissionTick++
                    viewModel.refresh()
                }
                val setup = setupState(permissionTick)
                val health = ringHealth(permissionTick, state.vibrate, state.vibrateDuringDnd)
                val fix: (SetupStep) -> Unit = { step -> fix(step) { permissions.launch(it) } }
                var unavailable by remember { mutableStateOf(false) }
                LaunchedEffect(pendingEventId, state.loaded, state.events) {
                    val wanted = pendingEventId ?: return@LaunchedEffect
                    if (!state.loaded || state.loading) return@LaunchedEffect
                    if (state.events.any { it.id == wanted }) {
                        showSettings = false
                        openEventId = wanted
                    } else {
                        unavailable = true
                    }
                    pendingEventId = null
                }
                LaunchedEffect(openEventId) { if (openEventId != null) viewModel.markTipDone(Tip.OPEN_EVENT) }
                LaunchedEffect(showSettings) { if (showSettings) viewModel.markTipDone(Tip.SETTINGS) }
                val event = state.events.firstOrNull { it.id == openEventId }
                BackHandler(enabled = event != null) { openEventId = null }
                if (unavailable) {
                    EventUnavailableDialog { unavailable = false }
                }

                AnimatedContent(
                    targetState = event,
                    transitionSpec = {
                        val forward = targetState != null
                        slideInHorizontally { if (forward) it else -it / 3 } togetherWith slideOutHorizontally { if (forward) -it / 3 else it }
                    },
                    contentKey = { it?.id },
                    label = "nav",
                ) { shown ->
                    if (shown == null) {
                        ScheduleScreen(state, setup, now, viewModel, onOpenEvent = { openEventId = it }, onOpenSettings = { settingsOnWhatsNew = false; showSettings = true }, onFix = fix, health = health, onFixHealth = { fixHealth(it) },
                            whatsNew = whatsNew,
                            onOpenWhatsNew = {
                                viewModel.markWhatsNewSeen()
                                settingsOnWhatsNew = true
                                showSettings = true
                            },
                            update = if (updateHidden) AppUpdateState.None else update,
                            onUpdate = onUpdate,
                        )
                    } else {
                        EventScreen(shown, now, viewModel, onBack = { openEventId = null })
                    }
                }
                if (showSettings) {
                    SettingsSheet(state, setup, now, viewModel, onFix = fix, onClose = { showSettings = false }, health = health, onFixHealth = { fixHealth(it) }, startOnWhatsNew = settingsOnWhatsNew, update = update, onUpdate = onUpdate)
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

    /** Read on resume with the setup steps, since the user changes these in system settings. */
    @Composable
    private fun ringHealth(@Suppress("UNUSED_PARAMETER") tick: Int, vibrate: Boolean, vibrateDuringDnd: Boolean): List<RingHealth.Warning> {
        val audio = getSystemService(AudioManager::class.java)
        val power = getSystemService(PowerManager::class.java)
        return RingHealth.warnings(
            RingHealth.Inputs(
                alarmVolume = audio?.getStreamVolume(AudioManager.STREAM_ALARM) ?: 1,
                maxAlarmVolume = audio?.getStreamMaxVolume(AudioManager.STREAM_ALARM) ?: 1,
                dndOn = AlarmRingService.isDoNotDisturbOn(this),
                vibrateInsteadOfRinging = vibrate,
                vibrateDuringDnd = vibrateDuringDnd,
                ignoringBatteryOptimizations = power?.isIgnoringBatteryOptimizations(packageName) ?: true,
                manufacturer = Build.MANUFACTURER.orEmpty(),
            ),
        )
    }

    // Alarm apps are an accepted use of the direct request under Play's battery policy.
    @SuppressLint("BatteryLife")
    private fun fixHealth(fix: RingHealth.Fix) {
        val intents = when (fix) {
            RingHealth.Fix.ALARM_VOLUME -> listOf(Intent(Settings.ACTION_SOUND_SETTINGS))
            RingHealth.Fix.BATTERY -> listOf(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")),
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
            )
        }
        intents.firstOrNull { runCatching { startActivity(it) }.isSuccess }
    }

    private fun toast(text: String) = Toast.makeText(this, text, Toast.LENGTH_LONG).show()

    private fun openPlayStore() {
        // Play may answer after this screen was closed or rebuilt; the new one has its own banner.
        if (isFinishing || isDestroyed) return
        val id = BuildConfig.APPLICATION_ID
        listOf("market://details?id=$id", "https://play.google.com/store/apps/details?id=$id")
            .firstOrNull { runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(it))) }.isSuccess }
    }

    companion object {
        const val EXTRA_OPEN_EVENT = "openEvent"

        /** Opens CALarm on [eventId]'s detail, or on the schedule when there is none. */
        fun openEvent(context: Context, eventId: String?): Intent =
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(EXTRA_OPEN_EVENT, eventId)
    }

    private fun granted(permission: String) =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun fix(step: SetupStep, request: (Array<String>) -> Unit) {
        val packageUri = Uri.parse("package:$packageName")
        when (step) {
            SetupStep.CALENDAR -> request(arrayOf(Manifest.permission.READ_CALENDAR))
            SetupStep.NOTIFICATIONS -> if (Build.VERSION.SDK_INT >= 33) request(arrayOf(Manifest.permission.POST_NOTIFICATIONS))
            SetupStep.EXACT_ALARMS -> if (Build.VERSION.SDK_INT >= 31) startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, packageUri))
            SetupStep.FULL_SCREEN -> if (Build.VERSION.SDK_INT >= 34) startActivity(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, packageUri))
        }
    }
}

enum class SetupStep(val title: String, val detail: String, val action: String) {
    CALENDAR("Calendar access is off", "CALarm reads your calendars to know when to ring.", "Allow calendar access"),
    NOTIFICATIONS("Notifications are off", "Alarms ring through a notification.", "Allow notifications"),
    EXACT_ALARMS("Alarm permission is off", "Without it, Android may ring late or not at all.", "Open Settings"),
    FULL_SCREEN("Full-screen alarms are off", "Lets an alarm take over the lock screen.", "Open Settings"),
}

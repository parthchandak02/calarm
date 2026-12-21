package com.calarmapp.calarm.data

import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import com.calarmapp.calarm.core.AppUpdate
import com.calarmapp.calarm.core.AppUpdateState
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.time.Instant

/**
 * Google Play's in-app updates, flexible flow: Play downloads the new version while CALarm
 * stays usable, and it installs when the user taps Restart. Never the immediate flow, whose
 * full-screen page could sit between someone and their next alarm. A copy that did not come
 * from Play (debug, staging, sideloaded) gets an error from Play and shows nothing.
 */
class AppUpdater(private val manager: AppUpdateManager, private val rules: AppUpdate) {
    private val _state = MutableStateFlow<AppUpdateState>(AppUpdateState.None)
    val state: StateFlow<AppUpdateState> = _state.asStateFlow()

    private val listener = InstallStateUpdatedListener { install ->
        _state.value = state(install.installStatus(), true, install.bytesDownloaded(), install.totalBytesToDownload())
    }

    init {
        manager.registerListener(listener)
    }

    fun close() = manager.unregisterListener(listener)

    /** A failed check is not recorded, so the next time CALarm opens it tries again. */
    fun checkIfDue(now: Instant) {
        if (!rules.isCheckDue(now)) return
        manager.appUpdateInfo.addOnSuccessListener { info ->
            val available = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
            val found = state(info.installStatus(), available, info.bytesDownloaded(), info.totalBytesToDownload())
            _state.value = found
            rules.recordCheck(found, now)
        }
    }

    /** Play's own sheet asks to confirm; [openStore] is the way out when it cannot be shown. */
    fun start(launcher: ActivityResultLauncher<IntentSenderRequest>, openStore: () -> Unit) {
        rules.unhide()
        // An AppUpdateInfo starts one flow only, so each tap asks for a fresh one.
        manager.appUpdateInfo
            .addOnSuccessListener { info ->
                val started = info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE) && runCatching {
                    manager.startUpdateFlowForResult(info, launcher, AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build())
                }.getOrDefault(false)
                if (!started) openStore()
            }
            .addOnFailureListener { openStore() }
    }

    /** Closes CALarm, installs and reopens it; `RescheduleReceiver` re-arms on MY_PACKAGE_REPLACED. */
    fun restart() {
        manager.completeUpdate()
    }

    companion object {
        fun state(installStatus: Int, available: Boolean, downloaded: Long, total: Long): AppUpdateState = when (installStatus) {
            InstallStatus.DOWNLOADED -> AppUpdateState.Ready
            InstallStatus.PENDING, InstallStatus.DOWNLOADING, InstallStatus.INSTALLING ->
                AppUpdateState.Downloading(AppUpdate.percent(downloaded, total))
            InstallStatus.INSTALLED -> AppUpdateState.None
            else -> if (available) AppUpdateState.Available else AppUpdateState.None
        }
    }
}

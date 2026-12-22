package com.calarmapp.calarm.data

import android.content.Context
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.app.ActivityOptionsCompat
import androidx.test.core.app.ApplicationProvider
import com.calarmapp.calarm.core.AppUpdate
import com.calarmapp.calarm.core.AppUpdateState
import com.calarmapp.calarm.core.InMemoryStore
import com.google.android.play.core.appupdate.testing.FakeAppUpdateManager
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallErrorCode
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.Instant

/** The whole Play flow against Google's own fake of the Play Store. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class AppUpdaterTest {
    private val now = Instant.ofEpochSecond(1_800_000_000)
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val play = FakeAppUpdateManager(context)
    private val rules = AppUpdate(InMemoryStore(), installed = 4)
    private val updater = AppUpdater(play, rules)
    private var storeOpened = false
    private var installFailed = false

    private val launcher = object : ActivityResultLauncher<IntentSenderRequest>() {
        override val contract: ActivityResultContract<IntentSenderRequest, *> = ActivityResultContracts.StartIntentSenderForResult()
        override fun launch(input: IntentSenderRequest, options: ActivityOptionsCompat?) = Unit
        override fun unregister() = Unit
    }

    @Before fun installed() = settle()

    private fun settle() = shadowOf(android.os.Looper.getMainLooper()).idle()

    private fun check(at: Instant = now) {
        updater.checkIfDue(at)
        settle()
    }

    private fun start() {
        updater.start(launcher) { storeOpened = true }
        settle()
    }

    @Test fun `nothing shows when up to date`() {
        play.setUpdateNotAvailable()
        check()
        assertEquals(AppUpdateState.None, updater.state.value)
        assertFalse(rules.isCheckDue(now.plusSeconds(60)))
    }

    @Test fun `an update downloads in the background and waits for a restart`() {
        play.setUpdateAvailable(99, AppUpdateType.FLEXIBLE)
        check()
        assertEquals(AppUpdateState.Available, updater.state.value)

        start()
        assertTrue(play.isConfirmationDialogVisible)
        assertFalse(storeOpened)

        play.userAcceptsUpdate()
        play.setTotalBytesToDownload(200)
        play.downloadStarts()
        play.setBytesDownloaded(90)
        settle()
        assertTrue(updater.state.value is AppUpdateState.Downloading)

        play.downloadCompletes()
        settle()
        assertEquals(AppUpdateState.Ready, updater.state.value)

        updater.restart { installFailed = true }
        settle()
        assertTrue(play.isInstallSplashScreenVisible)
    }

    @Test fun `closing the progress banner does not hide the restart`() {
        play.setUpdateAvailable(99, AppUpdateType.FLEXIBLE)
        check()
        start()
        play.userAcceptsUpdate()
        play.downloadStarts()
        settle()
        updater.hideForADay(now)
        assertTrue(updater.hidden.value)
        play.downloadCompletes()
        settle()
        assertFalse(updater.hidden.value)
        updater.hideForADay(now)
        check(now.plusSeconds(60))
        assertTrue(updater.hidden.value)
    }

    @Test fun `an install that cannot start reports it`() {
        play.setUpdateAvailable(99, AppUpdateType.FLEXIBLE)
        check()
        play.setInstallErrorCode(InstallErrorCode.ERROR_INSTALL_NOT_ALLOWED)
        updater.restart { installFailed = true }
        settle()
        assertTrue(installFailed)
    }

    @Test fun `a failed download offers the update again`() {
        play.setUpdateAvailable(99, AppUpdateType.FLEXIBLE)
        check()
        start()
        play.userAcceptsUpdate()
        play.downloadStarts()
        play.downloadFails()
        settle()
        assertEquals(AppUpdateState.Available, updater.state.value)
    }

    @Test fun `opens the Play page when the in-app flow is not allowed`() {
        play.setUpdateAvailable(99, AppUpdateType.IMMEDIATE)
        check()
        start()
        assertTrue(storeOpened)
    }

    @Test fun `a copy not from Play shows nothing and opens the Play page if asked`() {
        play.setInstallErrorCode(InstallErrorCode.ERROR_APP_NOT_OWNED)
        check()
        assertEquals(AppUpdateState.None, updater.state.value)
        assertTrue(rules.isCheckDue(now.plusSeconds(60)))
        start()
        assertTrue(storeOpened)
    }
}

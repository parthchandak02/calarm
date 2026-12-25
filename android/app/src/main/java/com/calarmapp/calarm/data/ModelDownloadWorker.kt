package com.calarmapp.calarm.data

import android.app.ActivityManager
import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkInfo
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import com.calarmapp.calarm.core.ModelDownload
import com.calarmapp.calarm.core.ModelDownloadSnapshot
import com.calarmapp.calarm.core.SmartArmingModelSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

/** Where the smart-arming model lives: app-private, and out of backups since it can be fetched again. */
class SmartArmingModelFiles(context: Context) {
    val dir = File(context.noBackupFilesDir, "smart-arming")
    val model = File(dir, SmartArmingModelSource.FILE_NAME)
    val partial = File(dir, SmartArmingModelSource.FILE_NAME + ".part")
    val cacheDir = File(context.cacheDir, "smart-arming")

    fun isReady(): Boolean = model.isFile

    /** A model an earlier version of CALarm downloaded; this one does not load it. */
    fun hasOutdated(): Boolean = outdated().isNotEmpty()

    fun deleteOutdated() {
        if (outdated().onEach { it.delete() }.isNotEmpty()) cacheDir.deleteRecursively()
    }

    private fun outdated(): List<File> = dir.listFiles().orEmpty().filter { it != model && it != partial }

    fun delete() {
        dir.deleteRecursively()
        cacheDir.deleteRecursively()
    }

    companion object {
        fun totalRam(context: Context): Long {
            val info = ActivityManager.MemoryInfo()
            context.getSystemService(ActivityManager::class.java)?.getMemoryInfo(info) ?: return 0
            return info.totalMem
        }
    }
}

/**
 * Downloads the model once, on Wi-Fi, resuming from what is already on disk after a dropped
 * connection or a stop by the system, and keeps it only if its SHA-256 matches.
 */
class ModelDownloadWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    private val files = SmartArmingModelFiles(context)

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        if (files.isReady()) return@withContext Result.success()
        if (!ModelDownload.isValidSha256(SmartArmingModelSource.SHA256)) return@withContext fail("no checksum for the model in this build")
        files.dir.mkdirs()
        // First, so an update never needs room for two.
        files.deleteOutdated()
        try {
            download()
        } catch (e: IOException) {
            if (runAttemptCount >= MAX_ATTEMPTS) fail("the connection kept dropping") else Result.retry()
        }
    }

    private suspend fun download(): Result {
        var have = if (files.partial.isFile) files.partial.length() else 0L
        val connection = URL(SmartArmingModelSource.URL).openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = 30_000
            connection.readTimeout = 60_000
            ModelDownload.rangeHeader(have)?.let { connection.setRequestProperty("Range", it) }
            val code = connection.responseCode
            val append = when (ModelDownload.onResponse(code, have)) {
                ModelDownload.Next.APPEND -> true
                ModelDownload.Next.RESTART -> false
                ModelDownload.Next.COMPLETE -> return verify()
                ModelDownload.Next.RETRY -> return if (runAttemptCount >= MAX_ATTEMPTS) fail("the server kept failing (HTTP $code)") else Result.retry()
                ModelDownload.Next.FAIL -> return fail("the server refused it (HTTP $code)")
            }
            if (!append) have = 0
            val length = connection.contentLengthLong
            val total = if (length < 0) -1 else have + length
            val needed = (if (total > 0) total else SmartArmingModelSource.APPROX_BYTES) - have
            if (files.dir.usableSpace < needed + FREE_SPACE_MARGIN) return fail("not enough free space")

            var lastReported = -1
            FileOutputStream(files.partial, append).use { out ->
                connection.inputStream.use { input ->
                    val buffer = ByteArray(1 shl 16)
                    while (true) {
                        if (isStopped) return Result.retry()
                        val n = input.read(buffer)
                        if (n < 0) break
                        out.write(buffer, 0, n)
                        have += n
                        val step = (have / PROGRESS_STEP_BYTES).toInt()
                        if (step != lastReported) {
                            lastReported = step
                            setProgress(workDataOf(KEY_BYTES to have, KEY_TOTAL to total))
                        }
                    }
                }
            }
        } finally {
            connection.disconnect()
        }
        return verify()
    }

    private suspend fun verify(): Result {
        setProgress(workDataOf(KEY_BYTES to files.partial.length(), KEY_TOTAL to files.partial.length()))
        val actual = files.partial.inputStream().use(ModelDownload::sha256Hex)
        if (!ModelDownload.matches(SmartArmingModelSource.SHA256, actual)) {
            files.partial.delete()
            return fail("the file did not match its checksum")
        }
        if (!files.partial.renameTo(files.model)) return fail("could not save the file")
        return Result.success()
    }

    private fun fail(reason: String) = Result.failure(workDataOf(KEY_FAILURE to reason))

    companion object {
        private const val NAME = "calarm-smart-arming-model"
        private const val KEY_BYTES = "bytes"
        private const val KEY_TOTAL = "total"
        private const val KEY_FAILURE = "failure"
        private const val MAX_ATTEMPTS = 8
        private const val PROGRESS_STEP_BYTES = 5_000_000L
        private const val FREE_SPACE_MARGIN = 200_000_000L

        fun start(context: Context) {
            val request = OneTimeWorkRequestBuilder<ModelDownloadWorker>()
                .setConstraints(
                    Constraints.Builder()
                        .setRequiredNetworkType(NetworkType.UNMETERED)
                        .setRequiresStorageNotLow(true)
                        .build(),
                )
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build()
            WorkManager.getInstance(context).enqueueUniqueWork(NAME, ExistingWorkPolicy.KEEP, request)
        }

        fun cancel(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(NAME)
        }

        /** The latest attempt, unfinished first, as a plain snapshot. */
        fun observe(context: Context): Flow<ModelDownloadSnapshot?> =
            WorkManager.getInstance(context).getWorkInfosForUniqueWorkFlow(NAME).map { infos ->
                val info = infos.firstOrNull { !it.state.isFinished } ?: infos.lastOrNull() ?: return@map null
                snapshot(info)
            }

        private fun snapshot(info: WorkInfo): ModelDownloadSnapshot {
            val data = if (info.state == WorkInfo.State.RUNNING) info.progress else info.outputData
            return ModelDownloadSnapshot(
                state = info.state.name,
                bytes = data.getLong(KEY_BYTES, 0),
                total = data.getLong(KEY_TOTAL, -1),
                failure = info.outputData.getString(KEY_FAILURE),
            )
        }
    }
}

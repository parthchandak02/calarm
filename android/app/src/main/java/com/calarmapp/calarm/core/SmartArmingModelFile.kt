package com.calarmapp.calarm.core

import java.io.InputStream
import java.security.MessageDigest
import java.util.Locale

/**
 * The model Android's smart arming runs: Gemma 3 1B instruct, int4, as a LiteRT-LM file. It is
 * not in the APK; Settings downloads it once when the user turns smart arming on.
 *
 * Where the file is hosted is still the owner's decision. [URL] is Google's own copy on Hugging
 * Face, which is gated behind the Gemma licence, so an anonymous download is refused (HTTP 401)
 * until the file is re-hosted somewhere public. [SHA256] is blank until that location is chosen
 * and the file hashed; while it is blank no download starts, because a 530 MB file that cannot
 * be checked is never loaded.
 */
object SmartArmingModelSource {
    const val URL = "https://huggingface.co/litert-community/Gemma3-1B-IT/resolve/main/gemma3-1b-it-int4.litertlm"
    const val SHA256 = ""
    const val FILE_NAME = "gemma3-1b-it-int4.litertlm"

    /** 529 MB per the model card; shown before the download starts. */
    const val APPROX_BYTES = 529_000_000L

    /** The model takes about 1 GB while it runs (model card, CPU); below this the setting is not offered. */
    const val MIN_TOTAL_RAM_BYTES = 4L * 1024 * 1024 * 1024
}

/** What Settings shows about the model file. */
sealed interface SmartArmingModelState {
    /** This build has no checksum for the model, so it cannot download one. */
    data object Unconfigured : SmartArmingModelState
    data object Absent : SmartArmingModelState
    /** Queued: waits for Wi-Fi (or retries after a dropped connection), keeping what it has. */
    data class Waiting(val bytes: Long) : SmartArmingModelState
    data class Downloading(val bytes: Long, val total: Long) : SmartArmingModelState
    data object Ready : SmartArmingModelState
    data class Failed(val reason: String) : SmartArmingModelState
}

/** The download worker's last report, stripped of WorkManager types so it can be tested. */
data class ModelDownloadSnapshot(
    /** A `WorkInfo.State` name. */
    val state: String,
    val bytes: Long = 0,
    val total: Long = -1,
    val failure: String? = null,
)

/** Pure rules for downloading and checking the smart-arming model. */
object ModelDownload {
    enum class Next { APPEND, RESTART, COMPLETE, RETRY, FAIL }

    fun isValidSha256(hex: String): Boolean = hex.length == 64 && hex.all { it in '0'..'9' || it.lowercaseChar() in 'a'..'f' }

    fun sha256Hex(input: InputStream): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(1 shl 16)
        while (true) {
            val n = input.read(buffer)
            if (n < 0) break
            digest.update(buffer, 0, n)
        }
        return digest.digest().joinToString("") { String.format(Locale.ROOT, "%02x", it) }
    }

    /** False for a blank or malformed expectation: an unchecked file is never accepted. */
    fun matches(expected: String, actual: String): Boolean =
        isValidSha256(expected) && expected.equals(actual, ignoreCase = true)

    fun rangeHeader(have: Long): String? = if (have > 0) "bytes=$have-" else null

    /** What to do with the server's answer to a request that asked to resume from [have] bytes. */
    fun onResponse(code: Int, have: Long): Next = when {
        code == 206 -> if (have > 0) Next.APPEND else Next.RESTART
        code == 200 -> Next.RESTART
        // Asked for bytes past the end: what is on disk may already be the whole file.
        code == 416 -> if (have > 0) Next.COMPLETE else Next.RETRY
        code == 408 || code == 429 || code in 500..599 -> Next.RETRY
        else -> Next.FAIL
    }

    fun percent(bytes: Long, total: Long): Int? =
        if (total <= 0) null else ((bytes.coerceIn(0, total) * 100) / total).toInt()

    fun state(ready: Boolean, configured: Boolean, work: ModelDownloadSnapshot?): SmartArmingModelState = when {
        ready -> SmartArmingModelState.Ready
        !configured -> SmartArmingModelState.Unconfigured
        work == null -> SmartArmingModelState.Absent
        work.state == "RUNNING" -> SmartArmingModelState.Downloading(work.bytes, work.total)
        work.state == "ENQUEUED" || work.state == "BLOCKED" -> SmartArmingModelState.Waiting(work.bytes)
        work.state == "FAILED" -> SmartArmingModelState.Failed(work.failure ?: "the download stopped")
        // Succeeded with no file (deleted since) or cancelled: nothing on the phone.
        else -> SmartArmingModelState.Absent
    }

    fun describe(state: SmartArmingModelState): String = when (state) {
        SmartArmingModelState.Unconfigured -> "This build has no download location for the model yet, so smart arming cannot start."
        SmartArmingModelState.Absent -> "Model not on this phone. Download it once: about ${mb(SmartArmingModelSource.APPROX_BYTES)} MB, over Wi-Fi."
        is SmartArmingModelState.Waiting ->
            if (state.bytes > 0) "Waiting for Wi-Fi to finish the download (${mb(state.bytes)} of about ${mb(SmartArmingModelSource.APPROX_BYTES)} MB)."
            else "Waiting for Wi-Fi to download the model (about ${mb(SmartArmingModelSource.APPROX_BYTES)} MB)."
        is SmartArmingModelState.Downloading -> {
            val total = if (state.total > 0) state.total else SmartArmingModelSource.APPROX_BYTES
            val pct = percent(state.bytes, total) ?: 0
            "Downloading the model: $pct% (${mb(state.bytes)} of ${mb(total)} MB)."
        }
        SmartArmingModelState.Ready -> "Model on this phone (about ${mb(SmartArmingModelSource.APPROX_BYTES)} MB). It runs after each refresh while CALarm is open."
        is SmartArmingModelState.Failed -> "Download failed: ${state.reason}."
    }

    private fun mb(bytes: Long): Long = bytes / 1_000_000

    fun offered(totalRamBytes: Long): Boolean = totalRamBytes >= SmartArmingModelSource.MIN_TOTAL_RAM_BYTES
}

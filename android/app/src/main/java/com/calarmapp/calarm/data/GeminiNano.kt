package com.calarmapp.calarm.data

import com.calarmapp.calarm.core.SmartArmingModel
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.GenerativeModel
import kotlinx.coroutines.flow.first

/**
 * Gemini Nano through ML Kit's Prompt API, running in AICore on the phone. Only some phones
 * carry it (Pixel 9 and later, recent Galaxy flagships); elsewhere [status] is unavailable and
 * Settings does not offer smart arming. AICore refuses work from an app in the background, so
 * this is only called while the app is on screen.
 */
class GeminiNano : SmartArmingModel {
    enum class Status { AVAILABLE, DOWNLOADABLE, DOWNLOADING, UNAVAILABLE }

    private val model: GenerativeModel by lazy { Generation.getClient() }

    suspend fun status(): Status = try {
        when (model.checkStatus()) {
            FeatureStatus.AVAILABLE -> Status.AVAILABLE
            FeatureStatus.DOWNLOADABLE -> Status.DOWNLOADABLE
            FeatureStatus.DOWNLOADING -> Status.DOWNLOADING
            else -> Status.UNAVAILABLE
        }
    } catch (e: kotlinx.coroutines.CancellationException) {
        throw e
    } catch (e: Exception) {
        // An old AICore, a missing system service or an unlocked bootloader all land here.
        Status.UNAVAILABLE
    }

    /** Starts the model download and waits for it to finish. True once it is on the phone. */
    suspend fun download(): Boolean = try {
        val end = model.download().first { it is DownloadStatus.DownloadCompleted || it is DownloadStatus.DownloadFailed }
        end is DownloadStatus.DownloadCompleted
    } catch (e: kotlinx.coroutines.CancellationException) {
        throw e
    } catch (e: Exception) {
        false
    }

    suspend fun tokenLimit(): Int = try {
        model.getTokenLimit()
    } catch (e: kotlinx.coroutines.CancellationException) {
        throw e
    } catch (e: Exception) {
        DEFAULT_TOKEN_LIMIT
    }

    override suspend fun respond(prompt: String): String =
        model.generateContent(prompt).candidates.firstOrNull()?.text.orEmpty()

    fun close() {
        runCatching { model.close() }
    }

    companion object {
        /** "Typically 4,000 tokens" per ML Kit's Prompt API guide. */
        const val DEFAULT_TOKEN_LIMIT = 4_000
    }
}

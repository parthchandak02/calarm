package com.calarmapp.calarm.data

import com.calarmapp.calarm.core.SmartArming
import com.calarmapp.calarm.core.SmartArmingModel
import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.Contents
import com.google.ai.edge.litertlm.ConversationConfig
import com.google.ai.edge.litertlm.Engine
import com.google.ai.edge.litertlm.EngineConfig
import com.google.ai.edge.litertlm.Message
import com.google.ai.edge.litertlm.MessageCallback
import com.google.ai.edge.litertlm.SamplerConfig
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Gemma 3 1B run on the phone's CPU by LiteRT-LM, so it works on any phone with the RAM,
 * not only those with AICore. Holds about 1 GB while open: open it for one run, then close it.
 */
class GemmaModel private constructor(private val engine: Engine) : SmartArmingModel, AutoCloseable {
    override val hasInstructions: Boolean get() = true

    /** Greedy, like iOS's `.greedy`: the same event always gets the same answer. */
    private val config = ConversationConfig(
        systemInstruction = Contents.of(SmartArming.INSTRUCTIONS),
        samplerConfig = SamplerConfig(topK = 1, topP = 1.0, temperature = 0.0),
        maxOutputToken = MAX_OUTPUT_TOKENS,
    )

    /**
     * A new conversation per event, as on iOS, so one answer cannot sway the next. The native
     * call is not interruptible, so a timeout cancels it through `cancelProcess` and waits
     * briefly for it to stop before closing the conversation.
     */
    override suspend fun respond(prompt: String): String = withContext(Dispatchers.Default) {
        val conversation = engine.createConversation(config)
        val finished = CompletableDeferred<Unit>()
        try {
            suspendCancellableCoroutine<String> { cont ->
                val text = StringBuilder()
                cont.invokeOnCancellation { runCatching { conversation.cancelProcess() } }
                @Suppress("DEPRECATION")
                conversation.sendMessageAsync(prompt, object : MessageCallback {
                    override fun onMessage(message: Message) {
                        synchronized(text) { text.append(message.toString()) }
                    }

                    override fun onDone() {
                        finished.complete(Unit)
                        cont.resume(synchronized(text) { text.toString() })
                    }

                    override fun onError(throwable: Throwable) {
                        finished.complete(Unit)
                        cont.resumeWithException(throwable)
                    }
                })
            }
        } finally {
            withContext(NonCancellable) {
                withTimeoutOrNull(CANCEL_WAIT_MILLIS) { finished.await() }
                runCatching { conversation.close() }
            }
        }
    }

    override fun close() {
        runCatching { engine.close() }
    }

    companion object {
        /** `ARM|` plus a reason of under 8 words; a longer answer is cut, and the parser reads the first line. */
        private const val MAX_OUTPUT_TOKENS = 32
        private const val CANCEL_WAIT_MILLIS = 5_000L

        /**
         * Loads the model, which takes several seconds. Null if the file is missing or the
         * engine refuses it: smart arming then does nothing this run.
         */
        suspend fun open(modelFile: File, cacheDir: File): GemmaModel? = withContext(Dispatchers.Default) {
            if (!modelFile.isFile) return@withContext null
            cacheDir.mkdirs()
            val engine = Engine(EngineConfig(modelPath = modelFile.path, backend = Backend.CPU(), cacheDir = cacheDir.path))
            try {
                engine.initialize()
                GemmaModel(engine)
            } catch (e: CancellationException) {
                runCatching { engine.close() }
                throw e
            } catch (e: Throwable) {
                // Also an UnsatisfiedLinkError from a phone without the native library's ABI.
                runCatching { engine.close() }
                null
            }
        }
    }
}

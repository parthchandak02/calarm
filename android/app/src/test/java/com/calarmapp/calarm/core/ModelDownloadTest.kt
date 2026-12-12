package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ModelDownloadTest {
    private val emptySha = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

    @Test fun sha256OfAStreamIsLowercaseHex() {
        assertEquals(emptySha, ModelDownload.sha256Hex(ByteArray(0).inputStream()))
        assertEquals(
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
            ModelDownload.sha256Hex("abc".toByteArray().inputStream()),
        )
    }

    @Test fun aBlankOrMalformedChecksumAcceptsNothing() {
        assertFalse(ModelDownload.matches("", emptySha))
        assertFalse(ModelDownload.matches("abc", "abc"))
        assertFalse(ModelDownload.matches("z".repeat(64), "z".repeat(64)))
        assertTrue(ModelDownload.matches(emptySha.uppercase(), emptySha))
        assertFalse(ModelDownload.matches(emptySha, "0" + emptySha.drop(1)))
    }

    @Test fun theShippedSourceIsCheckedBeforeAnyDownload() {
        assertTrue(ModelDownload.isValidSha256(SmartArmingModelSource.SHA256))
        assertTrue(SmartArmingModelSource.URL.startsWith("https://"))
        assertTrue(SmartArmingModelSource.URL.endsWith("/" + SmartArmingModelSource.FILE_NAME))
    }

    @Test fun resumesWithARangeFromWhatIsOnDisk() {
        assertNull(ModelDownload.rangeHeader(0))
        assertEquals("bytes=1024-", ModelDownload.rangeHeader(1024))
    }

    @Test fun serverAnswersDecideAppendRestartOrStop() {
        assertEquals(ModelDownload.Next.APPEND, ModelDownload.onResponse(206, 1024))
        assertEquals(ModelDownload.Next.RESTART, ModelDownload.onResponse(200, 1024))
        assertEquals(ModelDownload.Next.RESTART, ModelDownload.onResponse(200, 0))
        assertEquals(ModelDownload.Next.COMPLETE, ModelDownload.onResponse(416, 1024))
        assertEquals(ModelDownload.Next.RETRY, ModelDownload.onResponse(503, 0))
        assertEquals(ModelDownload.Next.RETRY, ModelDownload.onResponse(429, 0))
        // A gated Hugging Face file answers 401 to an anonymous request.
        assertEquals(ModelDownload.Next.FAIL, ModelDownload.onResponse(401, 0))
        assertEquals(ModelDownload.Next.FAIL, ModelDownload.onResponse(404, 0))
    }

    @Test fun percentIsClampedAndUnknownWithoutATotal() {
        assertNull(ModelDownload.percent(10, -1))
        assertEquals(0, ModelDownload.percent(0, 100))
        assertEquals(50, ModelDownload.percent(50, 100))
        assertEquals(100, ModelDownload.percent(150, 100))
    }

    @Test fun stateComesFromTheFileFirstThenTheWorker() {
        assertEquals(SmartArmingModelState.Ready, ModelDownload.state(true, false, ModelDownloadSnapshot("FAILED")))
        assertEquals(SmartArmingModelState.Unconfigured, ModelDownload.state(false, false, null))
        assertEquals(SmartArmingModelState.Absent, ModelDownload.state(false, true, null))
        assertEquals(SmartArmingModelState.Downloading(5, 10), ModelDownload.state(false, true, ModelDownloadSnapshot("RUNNING", 5, 10)))
        assertEquals(SmartArmingModelState.Waiting(5), ModelDownload.state(false, true, ModelDownloadSnapshot("ENQUEUED", 5)))
        assertEquals(SmartArmingModelState.Failed("no space"), ModelDownload.state(false, true, ModelDownloadSnapshot("FAILED", failure = "no space")))
        assertEquals(SmartArmingModelState.Absent, ModelDownload.state(false, true, ModelDownloadSnapshot("SUCCEEDED")))
        assertEquals(SmartArmingModelState.Absent, ModelDownload.state(false, true, ModelDownloadSnapshot("CANCELLED")))
    }

    @Test fun descriptionsShowSizeAndProgress() {
        assertTrue(ModelDownload.describe(SmartArmingModelState.Absent).contains("576 MB"))
        assertEquals(
            "Downloading the model: 25% (132 of 529 MB).",
            ModelDownload.describe(SmartArmingModelState.Downloading(132_250_000, 529_000_000)),
        )
        assertTrue(ModelDownload.describe(SmartArmingModelState.Failed("x")).startsWith("Download failed: x"))
    }

    @Test fun onlyPhonesWithFourGigabytesAreOffered() {
        assertFalse(ModelDownload.offered(3L * 1024 * 1024 * 1024))
        assertTrue(ModelDownload.offered(6L * 1024 * 1024 * 1024))
        assertTrue(ModelDownload.offered(0L).not())
    }
}

package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class AlarmToneTest {
    private val loop = AlarmTone.loop()

    @Test fun loopIsOneSecond() {
        assertEquals(AlarmTone.SAMPLE_RATE, loop.size)
    }

    @Test fun beepsAreLoud() {
        val peak = loop.maxOf { abs(it.toInt()) }
        assertTrue("peak $peak", peak > Short.MAX_VALUE * 0.8)
    }

    @Test fun loopEndsInSilenceSoItRepeatsWithoutAClick() {
        assertEquals(0, loop.first().toInt())
        assertTrue(loop.takeLast(AlarmTone.SAMPLE_RATE / 4).all { it.toInt() == 0 })
    }

    @Test fun twoBeepsWithAGapBetween() {
        val tenth = AlarmTone.SAMPLE_RATE / 10
        val gapMiddle = AlarmTone.SAMPLE_RATE * 240 / 1000
        assertTrue(loop.slice(gapMiddle - 100 until gapMiddle + 100).all { it.toInt() == 0 })
        assertTrue(loop.slice(0 until tenth).any { abs(it.toInt()) > 10_000 })
        assertTrue(loop.slice(gapMiddle + tenth until gapMiddle + 2 * tenth).any { abs(it.toInt()) > 10_000 })
    }
}

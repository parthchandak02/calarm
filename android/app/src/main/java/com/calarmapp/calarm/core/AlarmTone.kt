package com.calarmapp.calarm.core

import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

/**
 * The last-resort alarm sound, generated in the app so it needs no file: when the chosen
 * alarm sound and the system defaults all fail to play (a deleted file, a sound on storage
 * that is still locked after a reboot), the alarm still makes a noise. One second of 16-bit
 * mono PCM that loops: two short beeps, then a pause, like a clock radio.
 */
object AlarmTone {
    const val SAMPLE_RATE = 44_100
    const val FREQUENCY_HZ = 880.0
    private const val BEEP_MILLIS = 180
    private const val GAP_MILLIS = 120
    private const val LOOP_MILLIS = 1_000
    /** A few milliseconds of ramp at each edge, so the beeps do not click. */
    private const val RAMP_MILLIS = 5
    private const val AMPLITUDE = 0.9

    fun loop(sampleRate: Int = SAMPLE_RATE): ShortArray {
        val frames = sampleRate * LOOP_MILLIS / 1000
        val beep = sampleRate * BEEP_MILLIS / 1000
        val gap = sampleRate * GAP_MILLIS / 1000
        val ramp = sampleRate * RAMP_MILLIS / 1000
        val samples = ShortArray(frames)
        for (start in listOf(0, beep + gap)) {
            for (i in 0 until beep) {
                val edge = min(i, beep - 1 - i)
                val envelope = if (edge < ramp) edge.toDouble() / ramp else 1.0
                val value = AMPLITUDE * envelope * sin(2 * PI * FREQUENCY_HZ * i / sampleRate)
                samples[start + i] = (value * Short.MAX_VALUE).toInt().toShort()
            }
        }
        return samples
    }
}

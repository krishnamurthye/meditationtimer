package com.meditation.timer

import kotlin.random.Random

// ---------------------------------------------------------------------------
// Session timing constants — mirror iOS exactly
// ---------------------------------------------------------------------------

internal const val MIN_INTERVAL_SECONDS = 20.0
internal const val MAX_INTERVAL_SECONDS = 70.0
internal const val OPEN_MODE_MAX_SECONDS = 7200.0   // 2-hour cap
internal const val BELL_FREQ_MIN = 174.0f           // Hz — solfeggio low
internal const val BELL_FREQ_MAX = 432.0f           // Hz — Verdi's A
internal const val END_FREQUENCY = 136.0f           // Hz — OM frequency, session end
internal const val BELL_DURATION = 1.0              // seconds
internal const val END_DURATION = 2.5               // seconds

/**
 * Generates the list of cumulative bell offsets (in seconds from session start)
 * using a triangular distribution to bias intervals toward the midpoint of
 * [MIN_INTERVAL_SECONDS]..[MAX_INTERVAL_SECONDS].
 *
 * Mirrors iOS [NotificationScheduler.generateBellOffsets]:
 * ```swift
 * let a = Double.random(in: minInterval...maxInterval)
 * let b = Double.random(in: minInterval...maxInterval)
 * let interval = (a + b) / 2.0
 * ```
 */
public object BellScheduler {

    /**
     * Returns cumulative offsets (seconds) for all bells that fit within [totalSeconds].
     * The final offset is always less than [totalSeconds].
     */
    public fun generateOffsets(totalSeconds: Double): List<Double> {
        val offsets = mutableListOf<Double>()
        var elapsed = 0.0

        while (elapsed < totalSeconds) {
            val a = Random.nextDouble(MIN_INTERVAL_SECONDS, MAX_INTERVAL_SECONDS)
            val b = Random.nextDouble(MIN_INTERVAL_SECONDS, MAX_INTERVAL_SECONDS)
            val interval = (a + b) / 2.0

            elapsed += interval
            if (elapsed >= totalSeconds) break
            offsets.add(elapsed)
        }

        return offsets
    }

    /** Generates offsets for open mode up to the 2-hour cap. */
    public fun generateOpenOffsets(): List<Double> = generateOffsets(OPEN_MODE_MAX_SECONDS)

    /** Returns a random bell frequency in [BELL_FREQ_MIN]..[BELL_FREQ_MAX]. */
    public fun randomBellFrequency(): Float =
        Random.nextDouble(
            BELL_FREQ_MIN.toDouble(),
            BELL_FREQ_MAX.toDouble(),
        ).toFloat()
}

package com.meditation.timer

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin

// ---------------------------------------------------------------------------
// Audio constants — mirror the iOS app exactly
// ---------------------------------------------------------------------------

internal const val SAMPLE_RATE = 44100
private const val AMPLITUDE = 0.22f
private const val HARMONIC_RATIO = 0.3f
private const val ENVELOPE_RATE = 1.2   // exp(-t * 1.2 / duration)

// PI is not a compile-time constant so we use a val, not const
private val TWO_PI = (2.0 * PI).toFloat()

/**
 * Generates and plays synthesised sine-wave bell tones on Android using [AudioTrack].
 *
 * Mirrors the iOS [TonePlayer] behaviour:
 * - Fundamental sine wave at the given frequency
 * - Soft second harmonic (octave above) at 30 % volume for warmth
 * - Exponential decay envelope with rate 1.2/duration
 * - Overall amplitude 0.22 — ear-friendly and calm
 *
 * All heavy work runs on [Dispatchers.IO] so the main thread is never blocked.
 */
public class TonePlayer {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var currentJob: Job? = null

    /**
     * Plays a sine-wave bell tone at [frequency] Hz for [durationSeconds] seconds.
     * Any tone currently playing is stopped first (mirrors AVAudioPlayerNode .interrupts).
     */
    public fun play(frequency: Float, durationSeconds: Double) {
        currentJob?.cancel()
        currentJob = scope.launch {
            playBlocking(frequency, durationSeconds)
        }
    }

    /** Stops any in-progress tone immediately. */
    public fun stop() {
        currentJob?.cancel()
        currentJob = null
    }

    /** Releases all resources. Call when the owner is destroyed. */
    public fun release() {
        stop()
    }

    // ------------------------------------------------------------------
    // Internal implementation
    // ------------------------------------------------------------------

    private fun playBlocking(frequency: Float, durationSeconds: Double) {
        val totalFrames = (SAMPLE_RATE * durationSeconds).toInt()

        // Build the PCM buffer on the calling (IO) thread
        val samples = buildSineBuffer(frequency, durationSeconds, totalFrames)

        val minBufSize = AudioTrack.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_FLOAT,
        )
        val bufferSizeBytes = maxOf(minBufSize, totalFrames * Float.SIZE_BYTES)

        val audioTrack = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(SAMPLE_RATE)
                    .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(bufferSizeBytes)
            .setTransferMode(AudioTrack.MODE_STATIC)
            .build()

        audioTrack.write(samples, 0, totalFrames, AudioTrack.WRITE_BLOCKING)
        audioTrack.play()

        // Block the IO thread for the tone duration.
        // Thread.sleep is interruptible, so coroutine cancellation (which sends an
        // interrupt to the underlying thread) will unblock this immediately.
        val playbackDurationMs = (durationSeconds * 1_000).toLong()
        try {
            Thread.sleep(playbackDurationMs + 50L) // small tail margin
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        } finally {
            audioTrack.stop()
            audioTrack.release()
        }
    }

    /**
     * Synthesises the PCM buffer for a single bell strike.
     *
     * Formula per sample at time t (seconds):
     * ```
     * envelope  = exp(-t * 1.2 / duration)
     * signal    = (sin(2π·f·t) + sin(2π·f·2·t)·0.3) · envelope · 0.22
     * ```
     */
    private fun buildSineBuffer(
        frequency: Float,
        durationSeconds: Double,
        totalFrames: Int,
    ): FloatArray {
        val buffer = FloatArray(totalFrames)
        val invSampleRate = 1.0f / SAMPLE_RATE.toFloat()
        val envelopeCoeff = (ENVELOPE_RATE / durationSeconds).toFloat()

        for (frame in 0 until totalFrames) {
            val t = frame * invSampleRate
            val envelope = exp(-t * envelopeCoeff)
            val fundamental = sin((TWO_PI * frequency * t).toDouble()).toFloat()
            val harmonic = sin((TWO_PI * frequency * 2.0f * t).toDouble()).toFloat() * HARMONIC_RATIO
            buffer[frame] = (fundamental + harmonic) * envelope * AMPLITUDE
        }

        return buffer
    }
}

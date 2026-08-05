package com.meditation.timer

import android.os.VibrationEffect
import android.os.Vibrator
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

// ---------------------------------------------------------------------------
// UI state model
// ---------------------------------------------------------------------------

/** Mirrors the two modes in the iOS [SessionMode] enum. */
public enum class SessionMode { TIMED, OPEN }

/**
 * Immutable snapshot of everything the UI needs to render.
 *
 * @property isRunning        Whether a session is actively running.
 * @property sessionMode      [SessionMode.TIMED] or [SessionMode.OPEN].
 * @property selectedMinutes  Duration for timed mode (10 / 20 / 30 / 45 / 60).
 * @property remainingSeconds Countdown value shown in timed mode.
 * @property elapsedSeconds   Count-up value shown in open mode.
 * @property bellPulse        True for ~500 ms after each bell to dim the timer text.
 * @property soundEnabled     Whether bell / end tones are played.
 * @property vibrationEnabled Whether the device vibrates on each bell.
 */
public data class MeditationUiState(
    val isRunning: Boolean = false,
    val sessionMode: SessionMode = SessionMode.TIMED,
    val selectedMinutes: Int = 10,
    val remainingSeconds: Int = 0,
    val elapsedSeconds: Int = 0,
    val bellPulse: Boolean = false,
    val soundEnabled: Boolean = true,
    val vibrationEnabled: Boolean = false,
)

// ---------------------------------------------------------------------------
// ViewModel
// ---------------------------------------------------------------------------

/**
 * Drives the meditation timer session lifecycle.
 *
 * All coroutines are launched in [viewModelScope] so they are automatically
 * cancelled when the ViewModel is cleared (structured concurrency).
 *
 * Audio output is delegated to [TonePlayer]; haptic feedback is delivered
 * through the injected [Vibrator].
 */
public class MeditationViewModel(
    private val vibrator: Vibrator,
) : ViewModel() {

    private val tonePlayer = TonePlayer()

    private val _uiState = MutableStateFlow(MeditationUiState())
    public val uiState: StateFlow<MeditationUiState> = _uiState.asStateFlow()

    // The single active session job — cancelling this cancels all child tasks.
    private var sessionJob: Job? = null

    // ------------------------------------------------------------------
    // User-initiated events
    // ------------------------------------------------------------------

    public fun setSessionMode(mode: SessionMode) {
        if (_uiState.value.isRunning) return
        _uiState.update { it.copy(sessionMode = mode) }
    }

    public fun setSelectedMinutes(minutes: Int) {
        if (_uiState.value.isRunning) return
        _uiState.update { it.copy(selectedMinutes = minutes) }
    }

    public fun setSoundEnabled(enabled: Boolean) {
        _uiState.update { it.copy(soundEnabled = enabled) }
    }

    public fun setVibrationEnabled(enabled: Boolean) {
        _uiState.update { it.copy(vibrationEnabled = enabled) }
    }

    public fun previewBell() {
        if (_uiState.value.soundEnabled) {
            tonePlayer.play(BellScheduler.randomBellFrequency(), BELL_DURATION)
        }
    }

    public fun startSession() {
        val state = _uiState.value
        if (state.isRunning) return

        sessionJob?.cancel()

        _uiState.update {
            it.copy(
                isRunning = true,
                elapsedSeconds = 0,
                remainingSeconds = if (state.sessionMode == SessionMode.TIMED) {
                    state.selectedMinutes * 60
                } else {
                    0
                },
            )
        }

        sessionJob = when (state.sessionMode) {
            SessionMode.TIMED -> launchTimedSession(state.selectedMinutes * 60)
            SessionMode.OPEN -> launchOpenSession()
        }
    }

    public fun stopSession() {
        sessionJob?.cancel()
        sessionJob = null
        tonePlayer.stop()
        _uiState.update { it.copy(isRunning = false, bellPulse = false) }
    }

    override fun onCleared() {
        super.onCleared()
        sessionJob?.cancel()
        tonePlayer.release()
    }

    // ------------------------------------------------------------------
    // Session runners
    // ------------------------------------------------------------------

    /**
     * Runs a timed session.
     *
     * Mirrors the iOS [runTimedSession] by:
     * 1. Pre-generating all bell offsets.
     * 2. Running a countdown clock concurrently with a bell-dispatcher loop.
     */
    private fun launchTimedSession(totalSeconds: Int): Job = viewModelScope.launch {
        val bellOffsets = BellScheduler.generateOffsets(totalSeconds.toDouble())
        val sessionStartMs = System.currentTimeMillis()

        // Launch countdown and bell dispatcher as sibling coroutines within
        // this scope — if the parent job is cancelled both children stop.
        val countdownJob = launch { tickCountdown(totalSeconds) }
        val bellJob = launch { dispatchBells(bellOffsets, sessionStartMs) }

        countdownJob.join()
        bellJob.cancel() // bells after timer end are irrelevant

        if (isActive) {
            // Session completed naturally
            _uiState.update { it.copy(isRunning = false) }
            signalEnd()
        }
    }

    /**
     * Runs an open (unlimited) session.
     *
     * Mirrors iOS [runOpenSession]: count up, fire bells at pre-computed offsets.
     */
    private fun launchOpenSession(): Job = viewModelScope.launch {
        val bellOffsets = BellScheduler.generateOpenOffsets()
        val sessionStartMs = System.currentTimeMillis()

        val countUpJob = launch { tickCountUp() }
        val bellJob = launch { dispatchBells(bellOffsets, sessionStartMs) }

        // Open mode runs until the user stops or all 2-hour bells are exhausted.
        bellJob.join()
        countUpJob.cancel()

        if (isActive) {
            _uiState.update { it.copy(isRunning = false) }
        }
    }

    // ------------------------------------------------------------------
    // Clock tickers
    // ------------------------------------------------------------------

    private suspend fun tickCountdown(totalSeconds: Int) {
        for (remaining in totalSeconds downTo 0) {
            if (!currentCoroutineContext().isActive) return
            _uiState.update { it.copy(remainingSeconds = remaining) }
            if (remaining == 0) break
            delay(1_000L)
        }
    }

    private suspend fun tickCountUp() {
        while (currentCoroutineContext().isActive) {
            delay(1_000L)
            if (!currentCoroutineContext().isActive) return
            _uiState.update { it.copy(elapsedSeconds = it.elapsedSeconds + 1) }
        }
    }

    // ------------------------------------------------------------------
    // Bell dispatcher
    // ------------------------------------------------------------------

    /**
     * Sleeps until each pre-computed offset then fires the in-app bell signal.
     *
     * Mirrors the iOS approach of computing [waitTime] = offset - elapsed to
     * correct for any drift accumulated since the session started.
     */
    private suspend fun dispatchBells(offsets: List<Double>, sessionStartMs: Long) {
        for (offsetSeconds in offsets) {
            if (!currentCoroutineContext().isActive) return

            val elapsedMs = System.currentTimeMillis() - sessionStartMs
            val waitMs = (offsetSeconds * 1_000).toLong() - elapsedMs

            if (waitMs > 0) {
                delay(waitMs)
            }

            if (!currentCoroutineContext().isActive) return
            signalBell()
        }
    }

    // ------------------------------------------------------------------
    // Signals
    // ------------------------------------------------------------------

    private fun signalBell() {
        triggerBellPulse()

        val state = _uiState.value
        if (state.soundEnabled) {
            tonePlayer.play(BellScheduler.randomBellFrequency(), BELL_DURATION)
        }
        if (state.vibrationEnabled) {
            vibrateLight()
        }
    }

    private fun signalEnd() {
        val state = _uiState.value
        if (state.soundEnabled) {
            tonePlayer.play(END_FREQUENCY, END_DURATION)
        }
        if (state.vibrationEnabled) {
            vibrateHeavy()
        }
    }

    private fun triggerBellPulse() {
        _uiState.update { it.copy(bellPulse = true) }
        viewModelScope.launch {
            delay(500L)
            _uiState.update { it.copy(bellPulse = false) }
        }
    }

    // ------------------------------------------------------------------
    // Haptics
    // ------------------------------------------------------------------

    @Suppress("DEPRECATION")
    private fun vibrateLight() {
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            vibrator.vibrate(
                VibrationEffect.createOneShot(80L, VibrationEffect.DEFAULT_AMPLITUDE)
            )
        } else {
            vibrator.vibrate(80L)
        }
    }

    @Suppress("DEPRECATION")
    private fun vibrateHeavy() {
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            vibrator.vibrate(
                VibrationEffect.createOneShot(300L, VibrationEffect.DEFAULT_AMPLITUDE)
            )
        } else {
            vibrator.vibrate(300L)
        }
    }
}

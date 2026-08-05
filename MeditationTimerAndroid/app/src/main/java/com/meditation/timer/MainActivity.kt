package com.meditation.timer

import android.content.Context
import android.os.Bundle
import android.os.Vibrator
import android.os.VibratorManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel

/**
 * Single-activity entry point for the Meditation Timer app.
 *
 * Responsibilities:
 * - Enable edge-to-edge display (mirrors iOS ignoresSafeArea black background).
 * - Provide the system [Vibrator] to the [MeditationViewModel] factory.
 * - Host the Compose [MeditationScreen].
 * - Start / stop the [MeditationForegroundService] in sync with session state.
 */
public class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        val vibrator = resolveVibrator()

        setContent {
            val viewModel: MeditationViewModel = viewModel(
                factory = MeditationViewModelFactory(vibrator),
            )

            // Observe running state to manage the foreground service lifecycle
            val state by viewModel.uiState.collectAsStateWithLifecycle()
            val context = this
            LaunchedEffect(state.isRunning) {
                if (state.isRunning) {
                    MeditationForegroundService.startForSession(context)
                } else {
                    MeditationForegroundService.stop(context)
                }
            }

            Surface(
                modifier = Modifier.fillMaxSize(),
                color = Color.Black,
            ) {
                MeditationScreen(viewModel = viewModel)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun resolveVibrator(): Vibrator =
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
            val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            manager.defaultVibrator
        } else {
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
}

// ---------------------------------------------------------------------------
// ViewModel factory
// ---------------------------------------------------------------------------

/**
 * Provides the [Vibrator] dependency to [MeditationViewModel].
 *
 * Using a dedicated factory avoids the need for a DI framework while keeping
 * the ViewModel unit-testable.
 */
private class MeditationViewModelFactory(
    private val vibrator: Vibrator,
) : ViewModelProvider.Factory {
    @Suppress("UNCHECKED_CAST")
    override fun <T : ViewModel> create(modelClass: Class<T>): T {
        require(modelClass == MeditationViewModel::class.java) {
            "Unknown ViewModel: ${modelClass.name}"
        }
        return MeditationViewModel(vibrator) as T
    }
}

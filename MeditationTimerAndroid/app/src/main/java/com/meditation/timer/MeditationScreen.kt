package com.meditation.timer

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle

// ---------------------------------------------------------------------------
// Brand colours — mirrors iOS teal / red palette
// ---------------------------------------------------------------------------

private val TealStart = Color(0xFF33CCCC)   // teal accent (start button, toggles)
private val TealStop = Color(0xFFCC4D4D)    // red-ish (stop button)
private val TealGlow = Color(0x6633CCCC)    // glow shadow for start button
private val StopGlow = Color(0x66CC4D4D)    // glow shadow for stop button
private val LabelAlpha = Color.White.copy(alpha = 0.85f)
private val SubtleAlpha = Color.White.copy(alpha = 0.40f)
private val MutedAlpha = Color.White.copy(alpha = 0.50f)

private val TIMED_DURATIONS = listOf(10, 20, 30, 45, 60)

// ---------------------------------------------------------------------------
// Root composable
// ---------------------------------------------------------------------------

/**
 * Full-screen Meditation Timer UI.
 *
 * Observes [MeditationViewModel] state and forwards user gestures back via
 * the ViewModel's event functions. Mirrors the SwiftUI [ContentView] layout:
 *
 * ```
 * VStack {
 *   Title "Meditate"
 *   [Mode picker + Duration picker] (hidden while running)
 *   [Timer display] (shown while running)
 *   Start / Stop circular button
 *   Sound toggle + Vibration toggle
 *   [Preview button] (hidden while running)
 * }
 * ```
 */
@Composable
public fun MeditationScreen(viewModel: MeditationViewModel) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 32.dp, vertical = 48.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(48.dp),
        ) {

            // ------ Title -----------------------------------------------
            Text(
                text = "Meditate",
                fontSize = 36.sp,
                fontWeight = FontWeight.Thin,
                color = LabelAlpha,
                letterSpacing = 0.5.sp,
            )

            // ------ Pickers (hidden while running) -----------------------
            AnimatedVisibility(
                visible = !state.isRunning,
                enter = fadeIn(tween(350)) + scaleIn(tween(350), initialScale = 0.95f),
                exit = fadeOut(tween(350)) + scaleOut(tween(350), targetScale = 0.95f),
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(20.dp),
                ) {
                    ModePickerSection(
                        selectedMode = state.sessionMode,
                        onModeSelected = viewModel::setSessionMode,
                    )

                    AnimatedVisibility(
                        visible = state.sessionMode == SessionMode.TIMED,
                        enter = fadeIn(tween(300)),
                        exit = fadeOut(tween(300)),
                    ) {
                        DurationPickerSection(
                            selectedMinutes = state.selectedMinutes,
                            onDurationSelected = viewModel::setSelectedMinutes,
                        )
                    }
                }
            }

            // ------ Timer display (shown while running) ------------------
            AnimatedVisibility(
                visible = state.isRunning,
                enter = fadeIn(tween(350)) + scaleIn(tween(350), initialScale = 1.05f),
                exit = fadeOut(tween(350)),
            ) {
                val timerSeconds = if (state.sessionMode == SessionMode.TIMED) {
                    state.remainingSeconds
                } else {
                    state.elapsedSeconds
                }
                val pulseAlpha by animateFloatAsState(
                    targetValue = if (state.bellPulse) 0.4f else 0.9f,
                    animationSpec = tween(durationMillis = 400),
                    label = "bellPulseAlpha",
                )
                Text(
                    text = formatTime(timerSeconds),
                    fontSize = 72.sp,
                    fontWeight = FontWeight.ExtraLight,
                    color = Color.White.copy(alpha = pulseAlpha),
                    textAlign = TextAlign.Center,
                    fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace,
                )
            }

            // ------ Start / Stop button ----------------------------------
            StartStopButton(
                isRunning = state.isRunning,
                onStart = viewModel::startSession,
                onStop = viewModel::stopSession,
            )

            // ------ Toggles + Preview -----------------------------------
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                ToggleRow(
                    icon = { Icon(Icons.Filled.Notifications, contentDescription = "Sound", tint = MutedAlpha, modifier = Modifier.size(18.dp)) },
                    label = "Sound",
                    checked = state.soundEnabled,
                    onCheckedChange = viewModel::setSoundEnabled,
                )
                ToggleRow(
                    icon = { Icon(Icons.Filled.TouchApp, contentDescription = "Vibration", tint = MutedAlpha, modifier = Modifier.size(18.dp)) },
                    label = "Vibration",
                    checked = state.vibrationEnabled,
                    onCheckedChange = viewModel::setVibrationEnabled,
                )

                AnimatedVisibility(
                    visible = !state.isRunning,
                    enter = fadeIn(tween(300)),
                    exit = fadeOut(tween(300)),
                ) {
                    PreviewButton(onClick = viewModel::previewBell)
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Sub-composables
// ---------------------------------------------------------------------------

@Composable
private fun ModePickerSection(
    selectedMode: SessionMode,
    onModeSelected: (SessionMode) -> Unit,
) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        SectionLabel("Mode")

        SingleChoiceSegmentedButtonRow(modifier = Modifier.width(220.dp)) {
            SessionMode.entries.forEachIndexed { index, mode ->
                SegmentedButton(
                    selected = selectedMode == mode,
                    onClick = { onModeSelected(mode) },
                    shape = SegmentedButtonDefaults.itemShape(index, SessionMode.entries.size),
                    colors = SegmentedButtonDefaults.colors(
                        activeContainerColor = TealStart.copy(alpha = 0.25f),
                        activeContentColor = TealStart,
                        activeBorderColor = TealStart,
                        inactiveContainerColor = Color.Transparent,
                        inactiveContentColor = SubtleAlpha,
                        inactiveBorderColor = SubtleAlpha,
                    ),
                ) {
                    Text(
                        text = mode.name.lowercase().replaceFirstChar { it.uppercase() },
                        fontSize = 14.sp,
                    )
                }
            }
        }
    }
}

@Composable
private fun DurationPickerSection(
    selectedMinutes: Int,
    onDurationSelected: (Int) -> Unit,
) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        SectionLabel("Duration")

        SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
            TIMED_DURATIONS.forEachIndexed { index, minutes ->
                SegmentedButton(
                    selected = selectedMinutes == minutes,
                    onClick = { onDurationSelected(minutes) },
                    shape = SegmentedButtonDefaults.itemShape(index, TIMED_DURATIONS.size),
                    colors = SegmentedButtonDefaults.colors(
                        activeContainerColor = TealStart.copy(alpha = 0.25f),
                        activeContentColor = TealStart,
                        activeBorderColor = TealStart,
                        inactiveContainerColor = Color.Transparent,
                        inactiveContentColor = SubtleAlpha,
                        inactiveBorderColor = SubtleAlpha,
                    ),
                ) {
                    Text(text = "$minutes", fontSize = 14.sp)
                }
            }
        }
    }
}

@Composable
private fun StartStopButton(
    isRunning: Boolean,
    onStart: () -> Unit,
    onStop: () -> Unit,
) {
    val buttonColor by animateColorAsState(
        targetValue = if (isRunning) TealStop else TealStart,
        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
        label = "buttonColor",
    )
    val glowColor by animateColorAsState(
        targetValue = if (isRunning) StopGlow else TealGlow,
        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
        label = "glowColor",
    )

    Button(
        onClick = if (isRunning) onStop else onStart,
        modifier = Modifier
            .size(120.dp)
            .shadow(
                elevation = 24.dp,
                shape = CircleShape,
                ambientColor = glowColor,
                spotColor = glowColor,
            )
            .clip(CircleShape),
        colors = ButtonDefaults.buttonColors(containerColor = buttonColor.copy(alpha = 0.85f)),
        shape = CircleShape,
    ) {
        Text(
            text = if (isRunning) "Stop" else "Start",
            fontSize = 22.sp,
            fontWeight = FontWeight.Medium,
            color = Color.White,
        )
    }
}

@Composable
private fun ToggleRow(
    icon: @Composable () -> Unit,
    label: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        icon()
        Text(
            text = label,
            fontSize = 14.sp,
            color = MutedAlpha,
        )
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(
                checkedThumbColor = Color.White,
                checkedTrackColor = TealStart,
                uncheckedThumbColor = Color.White.copy(alpha = 0.6f),
                uncheckedTrackColor = Color.White.copy(alpha = 0.15f),
                uncheckedBorderColor = Color.White.copy(alpha = 0.15f),
            ),
        )
    }
}

@Composable
private fun PreviewButton(onClick: () -> Unit) {
    TextButton(
        onClick = onClick,
        modifier = Modifier.padding(top = 4.dp),
    ) {
        Icon(
            imageVector = Icons.Filled.PlayArrow,
            contentDescription = null,
            tint = SubtleAlpha,
            modifier = Modifier.size(18.dp),
        )
        Spacer(Modifier.width(6.dp))
        Text(
            text = "Preview",
            fontSize = 14.sp,
            color = SubtleAlpha,
        )
    }
}

@Composable
private fun SectionLabel(text: String) {
    Text(
        text = text.uppercase(),
        fontSize = 12.sp,
        fontWeight = FontWeight.Normal,
        color = SubtleAlpha,
        letterSpacing = 2.sp,
    )
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/**
 * Formats a raw second count as "MM:SS", matching the iOS [timeString] helper.
 */
private fun formatTime(totalSeconds: Int): String {
    val minutes = totalSeconds / 60
    val seconds = totalSeconds % 60
    return "%02d:%02d".format(minutes, seconds)
}

import SwiftUI
import AVFoundation
import UserNotifications
import UIKit

// MARK: - Constants

private let minInterval: Double = 20       // minimum seconds between bells
private let maxInterval: Double = 70       // maximum seconds between bells
private let openModeMaxSeconds: Double = 7200  // 2 hour cap for open mode
private let bellFreqMin: Float = 174.0     // Hz — solfeggio low (grounding)
private let bellFreqMax: Float = 432.0     // Hz — Verdi's A (nature's tuning)
private let endFrequency: Float = 136.0    // Hz — C#3, OM frequency, session end
private let bellDuration: Double = 1.0     // seconds — short chime
private let endDuration: Double = 2.5      // seconds — longer for session end
private let sampleRate: Double = 44100.0

// Notification category identifiers
private let bellCategoryID = "MEDITATION_BELL"
private let endCategoryID = "MEDITATION_END"

// MARK: - Audio Engine

/// Generates a sine wave tone that fades out, suitable for meditation bells.
final class TonePlayer {
    private var audioEngine = AVAudioEngine()
    private var playerNode = AVAudioPlayerNode()
    private var silenceNode = AVAudioPlayerNode()
    private var isSetUp = false

    private func setUp() {
        guard !isSetUp else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        audioEngine.attach(playerNode)
        audioEngine.attach(silenceNode)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: format)
        audioEngine.connect(silenceNode, to: audioEngine.mainMixerNode, format: format)
        try? audioEngine.start()
        isSetUp = true
    }

    /// Keeps audio session alive in background with a silent loop.
    func startSilence() {
        setUp()
        let frameCount = AVAudioFrameCount(sampleRate * 1.0)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount
        silenceNode.stop()
        silenceNode.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        silenceNode.play()
    }

    func stopSilence() {
        silenceNode.stop()
    }

    /// Plays a sine wave at `frequency` Hz that fades to silence over `duration` seconds.
    func play(frequency: Float, duration: Double) {
        setUp()
        if !audioEngine.isRunning {
            try? audioEngine.start()
        }

        let frameCount = AVAudioFrameCount(sampleRate * duration)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        let channelData = buffer.floatChannelData![0]
        let twoPi = Float.pi * 2

        for frame in 0..<Int(frameCount) {
            let t = Float(frame) / Float(sampleRate)
            // Soft envelope: gradual fade (1.2/duration rate) — no sharp attack
            let envelope = exp(-t * Float(1.2 / duration))
            // Fundamental + soft second harmonic (octave above, 30% volume) for warmth
            let fundamental = sin(twoPi * frequency * t)
            let harmonic = sin(twoPi * frequency * 2.0 * t) * 0.3
            // Gentle but present (0.22) — ear-friendly, calm
            channelData[frame] = (fundamental + harmonic) * envelope * 0.22
        }

        playerNode.stop()
        playerNode.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        playerNode.play()
    }
}

// MARK: - Notification Scheduler

/// Pre-generates all reminder times and schedules local notifications.
/// This ensures bells fire even when the app is backgrounded or screen is locked.
struct NotificationScheduler {

    /// Request notification permission. Call once on app launch.
    static func requestPermission() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, error in
            if let error { print("Notification permission error: \(error)") }
        }
    }

    /// Generate random intervals that fill `totalSeconds`, returning cumulative offsets.
    /// Each interval is biased toward 60–120s (triangular distribution).
    static func generateBellOffsets(totalSeconds: Double) -> [Double] {
        var offsets: [Double] = []
        var elapsed: Double = 0

        while elapsed < totalSeconds {
            let a = Double.random(in: minInterval...maxInterval)
            let b = Double.random(in: minInterval...maxInterval)
            let interval = (a + b) / 2.0

            elapsed += interval
            if elapsed >= totalSeconds { break }
            offsets.append(elapsed)
        }
        return offsets
    }

    /// Generate bell offsets for open mode, up to the 2-hour cap.
    static func generateOpenBellOffsets() -> [Double] {
        return generateBellOffsets(totalSeconds: openModeMaxSeconds)
    }

    /// Schedule all notifications for a timed session.
    /// Returns the bell offsets used (for in-app foreground playback).
    static func scheduleTimedSession(totalSeconds: Double) -> [Double] {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let bellOffsets = generateBellOffsets(totalSeconds: totalSeconds)

        // Schedule bell notifications
        for (i, offset) in bellOffsets.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "🔔"
            content.body = "Breathe"
            content.sound = nil
            content.categoryIdentifier = bellCategoryID

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: offset, repeats: false)
            let request = UNNotificationRequest(identifier: "bell-\(i)", content: content, trigger: trigger)
            center.add(request)
        }

        // Schedule session-end notification
        let endContent = UNMutableNotificationContent()
        endContent.title = "Session Complete"
        endContent.body = "Your meditation session has ended."
        endContent.sound = UNNotificationSound.default
        endContent.categoryIdentifier = endCategoryID

        let endTrigger = UNTimeIntervalNotificationTrigger(timeInterval: totalSeconds, repeats: false)
        let endRequest = UNNotificationRequest(identifier: "session-end", content: endContent, trigger: endTrigger)
        center.add(endRequest)

        return bellOffsets
    }

    /// Schedule all notifications for open mode (up to 2-hour cap).
    static func scheduleOpenSession() -> [Double] {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let bellOffsets = generateOpenBellOffsets()

        for (i, offset) in bellOffsets.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "🔔"
            content.body = "Breathe"
            content.sound = nil
            content.categoryIdentifier = bellCategoryID

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: offset, repeats: false)
            let request = UNNotificationRequest(identifier: "open-bell-\(i)", content: content, trigger: trigger)
            center.add(request)
        }

        return bellOffsets
    }

    /// Clear all pending meditation notifications.
    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }
}

// MARK: - Notification Delegate

/// Suppresses notification banners when app is in foreground (we handle it in-app instead).
class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Don't show banner/sound when app is foreground — in-app bell handles it
        completionHandler([])
    }
}

// MARK: - Session Mode

enum SessionMode: String, CaseIterable {
    case timed = "Timed"
    case open = "Open"
}

// MARK: - Content View

struct ContentView: View {
    // Session configuration
    @State private var sessionMode: SessionMode = .timed
    @State private var selectedMinutes: Int = 10
    @State private var soundEnabled: Bool = true
    @State private var vibrationEnabled: Bool = false

    // Runtime state
    @State private var isRunning: Bool = false
    @State private var remainingSeconds: Int = 0
    @State private var elapsedSeconds: Int = 0
    @State private var bellPulse: Bool = false
    @State private var sessionTask: Task<Void, Never>? = nil

    // Audio
    @State private var tonePlayer = TonePlayer()

    // Haptic generator
    private let haptic = UIImpactFeedbackGenerator(style: .soft)

    // Notification delegate
    @State private var notificationDelegate = NotificationDelegate()

    // Siri shared state
    private var meditationState = MeditationState.shared

    // MARK: Body

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 48) {

                // Title
                Text("Meditate")
                    .font(.system(size: 36, weight: .thin, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))

                // Mode & duration pickers — hidden while session is active
                if !isRunning {
                    VStack(spacing: 20) {
                        VStack(spacing: 8) {
                            Text("Mode")
                                .font(.system(size: 14, weight: .regular, design: .rounded))
                                .foregroundStyle(.white.opacity(0.4))
                                .tracking(2)
                                .textCase(.uppercase)

                            Picker("Mode", selection: $sessionMode) {
                                ForEach(SessionMode.allCases, id: \.self) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 200)
                        }

                        if sessionMode == .timed {
                            VStack(spacing: 8) {
                                Text("Duration")
                                    .font(.system(size: 14, weight: .regular, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.4))
                                    .tracking(2)
                                    .textCase(.uppercase)

                                Picker("Duration", selection: $selectedMinutes) {
                                    Text("10").tag(10)
                                    Text("20").tag(20)
                                    Text("30").tag(30)
                                    Text("45").tag(45)
                                    Text("60").tag(60)
                                }
                                .pickerStyle(.segmented)
                                .tint(Color(red: 0.2, green: 0.8, blue: 0.8))
                                .frame(maxWidth: 320)
                            }
                            .transition(.opacity)
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
                }

                // Time display
                if isRunning {
                    Text(sessionMode == .timed ? timeString(remainingSeconds) : timeString(elapsedSeconds))
                        .font(.system(size: 72, weight: .ultraLight, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: sessionMode == .timed))
                        .opacity(bellPulse ? 0.4 : 1.0)
                        .animation(.easeInOut(duration: 0.4), value: bellPulse)
                        .transition(.opacity.combined(with: .scale(scale: 1.05)))
                }

                // Start / Stop button
                Button(action: isRunning ? stopSession : startSession) {
                    ZStack {
                        Circle()
                            .fill(isRunning
                                  ? Color(red: 0.8, green: 0.3, blue: 0.3).opacity(0.85)
                                  : Color(red: 0.2, green: 0.75, blue: 0.75).opacity(0.85))
                            .frame(width: 120, height: 120)
                            .shadow(color: isRunning
                                    ? Color(red: 0.8, green: 0.3, blue: 0.3).opacity(0.4)
                                    : Color(red: 0.2, green: 0.75, blue: 0.75).opacity(0.4),
                                    radius: 24, x: 0, y: 0)

                        Text(isRunning ? "Stop" : "Start")
                            .font(.system(size: 22, weight: .medium, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
                .animation(.spring(duration: 0.4), value: isRunning)

                // Sound & Vibration toggles + preview
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.5))
                        Toggle("Sound", isOn: $soundEnabled)
                            .font(.system(size: 14, weight: .regular, design: .rounded))
                            .foregroundStyle(.white.opacity(0.5))
                            .tint(Color(red: 0.2, green: 0.75, blue: 0.75))
                            .fixedSize()
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.5))
                        Toggle("Vibration", isOn: $vibrationEnabled)
                            .font(.system(size: 14, weight: .regular, design: .rounded))
                            .foregroundStyle(.white.opacity(0.5))
                            .tint(Color(red: 0.2, green: 0.75, blue: 0.75))
                            .fixedSize()
                    }

                    // Preview button — tap to hear the bell
                    if !isRunning {
                        Button {
                            let freq = Float.random(in: bellFreqMin...bellFreqMax)
                            tonePlayer.play(frequency: freq, duration: bellDuration)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.circle")
                                Text("Preview")
                            }
                            .font(.system(size: 14, weight: .regular, design: .rounded))
                            .foregroundStyle(.white.opacity(0.4))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                }
            }
            .padding(32)
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.35), value: isRunning)
        .onAppear {
            // Set up notification delegate to suppress banners when foreground
            UNUserNotificationCenter.current().delegate = notificationDelegate
            // Request notification permission
            NotificationScheduler.requestPermission()
        }
        .onDisappear {
            sessionTask?.cancel()
            NotificationScheduler.cancelAll()
        }
        .onChange(of: meditationState.pendingStart) {
            handleSiriRequest()
        }
        .onChange(of: meditationState.pendingMinutes) {
            handleSiriRequest()
        }
    }

    // MARK: - Session Control

    private func startSession() {
        guard !isRunning else { return }
        sessionTask?.cancel()
        NotificationScheduler.cancelAll()

        elapsedSeconds = 0
        isRunning = true
        tonePlayer.startSilence()

        if sessionMode == .timed {
            let totalSeconds = selectedMinutes * 60
            remainingSeconds = totalSeconds

            // Pre-generate all bell times and schedule notifications
            let bellOffsets = NotificationScheduler.scheduleTimedSession(totalSeconds: Double(totalSeconds))

            sessionTask = Task {
                await runTimedSession(totalSeconds: totalSeconds, bellOffsets: bellOffsets)
            }
        } else {
            // Open mode: pre-schedule all notifications up to 2-hour cap
            let bellOffsets = NotificationScheduler.scheduleOpenSession()

            sessionTask = Task {
                await runOpenSession(bellOffsets: bellOffsets)
            }
        }
    }

    /// Handle a start/stop request from Siri
    private func handleSiriRequest() {
        // Stop sentinel
        if meditationState.pendingMinutes == -1 {
            meditationState.pendingMinutes = nil
            if isRunning { stopSession() }
            return
        }

        guard let mode = meditationState.pendingStart else { return }

        // Stop any existing session first
        if isRunning { stopSession() }

        sessionMode = mode
        if let mins = meditationState.pendingMinutes {
            // Snap to nearest valid duration
            let valid = [10, 20, 30, 45, 60]
            selectedMinutes = valid.min(by: { abs($0 - mins) < abs($1 - mins) }) ?? mins
        }

        // Clear the request
        meditationState.pendingStart = nil
        meditationState.pendingMinutes = nil

        // Start
        startSession()
    }

    private func stopSession() {
        sessionTask?.cancel()
        sessionTask = nil
        tonePlayer.stopSilence()
        NotificationScheduler.cancelAll()
        isRunning = false
        bellPulse = false
    }

    // MARK: - Timed Session

    /// Runs a timed session with pre-computed bell offsets.
    /// In foreground: plays in-app bell/haptic at each offset.
    /// In background: notifications handle it (already scheduled).
    private func runTimedSession(totalSeconds: Int, bellOffsets: [Double]) async {
        let sessionStart = Date()

        await withTaskGroup(of: Void.self) { group in
            // Countdown clock
            group.addTask { await tickCountdown(totalSeconds: totalSeconds) }

            // In-app bell signals at pre-computed offsets
            group.addTask {
                for offset in bellOffsets {
                    guard !Task.isCancelled else { return }

                    // Sleep until this bell's scheduled time
                    let elapsed = Date().timeIntervalSince(sessionStart)
                    let waitTime = offset - elapsed
                    if waitTime > 0 {
                        do {
                            try await Task.sleep(for: .seconds(waitTime))
                        } catch {
                            return
                        }
                    }

                    guard !Task.isCancelled else { return }
                    await signalBell()
                }
            }
        }

        guard !Task.isCancelled else { return }
        await MainActor.run {
            tonePlayer.stopSilence()
            isRunning = false
            sessionTask = nil
        }
        await signalEnd()
    }

    private func tickCountdown(totalSeconds: Int) async {
        for second in stride(from: totalSeconds, through: 0, by: -1) {
            guard !Task.isCancelled else { return }
            await MainActor.run { remainingSeconds = second }
            if second == 0 { break }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    // MARK: - Open Session

    /// Open session: runs until Stop or 2-hour cap.
    /// All notifications are pre-scheduled; in-app bells fire at same offsets.
    private func runOpenSession(bellOffsets: [Double]) async {
        let sessionStart = Date()

        await withTaskGroup(of: Void.self) { group in
            group.addTask { await tickCountUp() }

            group.addTask {
                for offset in bellOffsets {
                    guard !Task.isCancelled else { return }

                    let elapsed = Date().timeIntervalSince(sessionStart)
                    let waitTime = offset - elapsed
                    if waitTime > 0 {
                        do {
                            try await Task.sleep(for: .seconds(waitTime))
                        } catch {
                            return
                        }
                    }

                    guard !Task.isCancelled else { return }
                    await signalBell()
                }
            }
        }
    }

    private func tickCountUp() async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await MainActor.run { elapsedSeconds += 1 }
        }
    }

    // MARK: - Signals

    private func signalBell() async {
        await MainActor.run {
            triggerBellPulse()
            if soundEnabled {
                let freq = Float.random(in: bellFreqMin...bellFreqMax)
                tonePlayer.play(frequency: freq, duration: bellDuration)
            }
            if vibrationEnabled {
                haptic.impactOccurred()
            }
        }
    }

    private func signalEnd() async {
        await MainActor.run {
            if soundEnabled {
                tonePlayer.play(frequency: endFrequency, duration: endDuration)
            }
            if vibrationEnabled {
                let heavy = UIImpactFeedbackGenerator(style: .heavy)
                heavy.impactOccurred()
            }
        }
    }

    private func triggerBellPulse() {
        bellPulse = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            bellPulse = false
        }
    }

    // MARK: - Helpers

    private func timeString(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%02d:%02d", m, s)
    }
}

// MARK: - Preview

#Preview {
    ContentView()
}

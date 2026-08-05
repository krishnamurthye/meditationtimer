import AppIntents
import SwiftUI

// MARK: - Shared State

/// Shared between Siri intents and the UI so an intent can trigger a session start.
@Observable
final class MeditationState {
    static let shared = MeditationState()

    var pendingStart: SessionMode? = nil
    var pendingMinutes: Int? = nil

    private init() {}

    func requestStart(mode: SessionMode, minutes: Int? = nil) {
        pendingMinutes = minutes
        pendingStart = mode
    }
}

// MARK: - Duration Enum for Siri

enum MeditationDuration: Int, AppEnum {
    case ten = 10
    case twenty = 20
    case thirty = 30
    case fortyFive = 45
    case sixty = 60

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Duration")

    static var caseDisplayRepresentations: [MeditationDuration: DisplayRepresentation] = [
        .ten: "10 minutes",
        .twenty: "20 minutes",
        .thirty: "30 minutes",
        .fortyFive: "45 minutes",
        .sixty: "60 minutes"
    ]
}

// MARK: - Start Meditation Intent

struct StartMeditationIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Meditation"
    static var description = IntentDescription("Start a meditation session with random bell reminders.")
    static var openAppWhenRun = true

    @Parameter(title: "Duration", default: .twenty)
    var duration: MeditationDuration

    static var parameterSummary: some ParameterSummary {
        Summary("Start a \(\.$duration) meditation")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let mins = duration.rawValue
        await MainActor.run {
            MeditationState.shared.requestStart(mode: .timed, minutes: mins)
        }
        return .result(dialog: "Starting \(mins) minute meditation.")
    }
}

// MARK: - Start Open Meditation Intent

struct StartOpenMeditationIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Open Meditation"
    static var description = IntentDescription("Start an open-ended meditation session with no time limit.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            MeditationState.shared.requestStart(mode: .open)
        }
        return .result(dialog: "Starting open meditation.")
    }
}

// MARK: - Stop Meditation Intent

struct StopMeditationIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop Meditation"
    static var description = IntentDescription("Stop the current meditation session.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            MeditationState.shared.pendingStart = nil
            MeditationState.shared.pendingMinutes = -1
        }
        return .result(dialog: "Meditation stopped.")
    }
}

// MARK: - App Shortcuts Provider

struct MeditationShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartMeditationIntent(),
            phrases: [
                "Start meditation in \(.applicationName)",
                "Start \(\.$duration) meditation in \(.applicationName)",
                "Meditate for \(\.$duration) with \(.applicationName)",
                "Begin meditation in \(.applicationName)"
            ],
            shortTitle: "Start Meditation",
            systemImageName: "brain.head.profile"
        )
        AppShortcut(
            intent: StartOpenMeditationIntent(),
            phrases: [
                "Start open meditation in \(.applicationName)",
                "Open meditation in \(.applicationName)"
            ],
            shortTitle: "Open Meditation",
            systemImageName: "infinity"
        )
        AppShortcut(
            intent: StopMeditationIntent(),
            phrases: [
                "Stop meditation in \(.applicationName)",
                "End meditation in \(.applicationName)"
            ],
            shortTitle: "Stop Meditation",
            systemImageName: "stop.circle"
        )
    }
}

import SwiftUI

/// Single-surface root view. A state machine replaces the old tab navigation.
struct StreamView: View {
    enum SurfaceState {
        case idle
        case recording
        case transcribing
        case classifying
        case reviewing(ClassificationResult)
        case focus
        case journal
        case settings

        var label: String {
            switch self {
            case .idle: "idle"
            case .recording: "recording"
            case .transcribing: "transcribing"
            case .classifying: "classifying"
            case .reviewing: "reviewing"
            case .focus: "focus"
            case .journal: "journal"
            case .settings: "settings"
            }
        }
    }

    @State private var surfaceState: SurfaceState = .idle
    private var timerService = FocusTimerService.shared

    var body: some View {
        ZStack {
            content
                .id(surfaceState.label)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
        }
        .animation(.easeInOut(duration: 0.25), value: surfaceState.label)
        .tint(AppColors.focusBlue)
        .onChange(of: timerService.isFocusing, initial: true) { _, focusing in
            if focusing {
                surfaceState = .focus
            } else if case .focus = surfaceState {
                surfaceState = .idle
            }
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch surfaceState {
        case .idle: IdleView(surfaceState: $surfaceState)
        case .recording: placeholder
        case .transcribing: placeholder
        case .classifying: placeholder
        case .reviewing: placeholder
        case .focus: placeholder
        case .journal: placeholder
        case .settings: placeholder
        }
    }

    private var placeholder: some View {
        Text("State: \(surfaceState.label)")
    }

    // MARK: - Deep Links

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "river" else { return }

        switch url.host {
        case "pomodoro":
            switch url.pathComponents.dropFirst().first {
            case "start":
                timerService.startTimer()
            case "pause":
                timerService.pauseTimer()
            case "skip":
                timerService.skipPhase()
            default:
                break
            }
        case "dump":
            surfaceState = .recording
        default:
            break
        }
    }
}

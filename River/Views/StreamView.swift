import SwiftUI
import SwiftData

/// Single-surface root view. A state machine replaces the old tab navigation.
struct StreamView: View {
    enum SurfaceState {
        case idle
        case recording
        case transcribing
        case classifying
        case reviewing(ClassificationResult, transcript: String)
        case confirming(tasks: Int, thoughts: Int)
        case focus
        case journal
        case unblocking
        case planning

        var label: String {
            switch self {
            case .idle: "idle"
            case .recording: "recording"
            case .transcribing: "transcribing"
            case .classifying: "classifying"
            case .reviewing: "reviewing"
            case .confirming: "confirming"
            case .focus: "focus"
            case .journal: "journal"
            case .unblocking: "unblocking"
            case .planning: "planning"
            }
        }
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var surfaceState: SurfaceState = .idle
    @State private var showSettings = false
    @State private var showProUpgrade = false
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]
    @State private var errorMessage: String?
    private var timerService = FocusTimerService.shared

    var body: some View {
        ZStack {
            content
                .id(surfaceState.label)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
        }
        .animation(.easeInOut(duration: 0.25), value: surfaceState.label)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showProUpgrade) {
            ProUpgradeView()
        }
        .tint(AppColors.focusBlue)
        .onChange(of: timerService.isFocusing, initial: true) { _, focusing in
            if focusing {
                surfaceState = .focus
            } else if case .focus = surfaceState {
                surfaceState = .idle
            }
        }
        .onAppear { Task { await processPendingThoughts() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await processPendingThoughts() } }
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch surfaceState {
        case .idle:
            IdleView(surfaceState: $surfaceState, onSubmitText: { text in
                Task { await classify(text: text) }
            }, onOpenSettings: {
                showSettings = true
            })
        case .recording:
            RecordingView(
                onFinished: { url in Task { await processAudio(url: url) } },
                onCancel: { surfaceState = .idle },
                onError: { message in fail(message) }
            )
        case .transcribing:
            processingView(title: "Listening...")
        case .classifying:
            processingView(title: "Sorting your thoughts", subtitle: "finding where everything goes")
        case .reviewing(let result, let transcript):
            ReviewView(
                result: result,
                transcript: transcript,
                onSaved: { tasks, thoughts in surfaceState = .confirming(tasks: tasks, thoughts: thoughts) },
                onDiscard: { surfaceState = .idle }
            )
        case .confirming(let tasks, let thoughts):
            ConfirmationView(taskCount: tasks, thoughtCount: thoughts) { surfaceState = .idle }
        case .focus: FocusView(onClose: { surfaceState = .idle })
        case .journal: JournalStreamView(onClose: { surfaceState = .idle })
        case .unblocking:
            UnblockView(
                onClose: { surfaceState = .idle },
                onFinished: { tasks, thoughts in surfaceState = .confirming(tasks: tasks, thoughts: thoughts) }
            )
        case .planning:
            PlanningView(
                onClose: { surfaceState = .idle },
                onFinished: { tasks, thoughts in surfaceState = .confirming(tasks: tasks, thoughts: thoughts) }
            )
        }
    }

    private var placeholder: some View {
        Text("State: \(surfaceState.label)")
    }

    private func processingView(title: String, subtitle: String? = nil) -> some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(spacing: 8) {
                Spacer()
                Text(title)
                    .font(AppFonts.display(size: 28))
                    .foregroundStyle(AppColors.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                }
                WaveformView(state: .processing)
                    .padding(.vertical, 12)
                Spacer()
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Capture Pipeline

    /// recording -> transcribing -> classifying -> reviewing
    private func processAudio(url: URL) async {
        surfaceState = .transcribing
        do {
            let transcript = try await AIPlanningService.shared.transcribe(audioFileURL: url)
            try? FileManager.default.removeItem(at: url)
            await classify(text: transcript)
        } catch {
            try? FileManager.default.removeItem(at: url)
            fail(message(for: error))
        }
    }

    /// Shared by the voice path and the typed-text path (IdleView onSubmitText).
    private func classify(text: String) async {
        surfaceState = .classifying
        do {
            let result = try await AIPlanningService.shared.classifyDump(
                brainDump: text,
                context: makePlanningContext()
            )
            surfaceState = .reviewing(result, transcript: text)
        } catch {
            fail(message(for: error))
        }
    }

    // MARK: - Pending Thoughts (Siri / Shortcuts / Action Button)

    /// Sorts thoughts queued by `DumpThoughtIntent`. Pro users get AI classification;
    /// otherwise each thought is saved as a plain task. Failed classifications are re-queued.
    private func processPendingThoughts() async {
        let pending = PendingThoughtStore.drain()
        guard !pending.isEmpty else { return }

        var nextOrder = (openTasks.map(\.sortOrder).max() ?? 0) + 1
        for thought in pending {
            if PurchaseManager.shared.isPro {
                do {
                    let result = try await AIPlanningService.shared.classifyDump(
                        brainDump: thought.text,
                        context: makePlanningContext()
                    )
                    for proposed in result.tasks where !proposed.title.trimmingCharacters(in: .whitespaces).isEmpty {
                        modelContext.insert(FocusTask(from: proposed, sortOrder: nextOrder))
                        nextOrder += 1
                    }
                    for entry in result.journalEntries {
                        modelContext.insert(JournalEntry(text: entry.text, type: entry.type))
                    }
                } catch {
                    var retry = thought
                    retry.retryCount += 1
                    if retry.retryCount >= 3 {
                        // Give up on classification; save as a plain task so nothing is lost.
                        modelContext.insert(FocusTask(title: thought.text, sortOrder: nextOrder))
                        nextOrder += 1
                    } else {
                        PendingThoughtStore.enqueue(retry)
                    }
                }
            } else {
                modelContext.insert(FocusTask(title: thought.text, sortOrder: nextOrder))
                nextOrder += 1
            }
        }
        try? modelContext.save()
    }

    private func fail(_ message: String) {
        errorMessage = message
        surfaceState = .idle
    }

    private func message(for error: Error) -> String {
        if let planError = error as? AIPlanningService.PlanningError {
            return planError.errorDescription ?? "Something went wrong. Please try again."
        }
        return "Something went wrong. Please try again."
    }

    private func makePlanningContext() -> PlanningContext {
        PlanningContext.current(openTaskCount: openTasks.count)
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
            if PurchaseManager.shared.isPro {
                surfaceState = .recording
            } else {
                showProUpgrade = true
            }
        case "plan":
            if PurchaseManager.shared.isPro {
                surfaceState = .planning
            } else {
                showProUpgrade = true
            }
        default:
            break
        }
    }
}

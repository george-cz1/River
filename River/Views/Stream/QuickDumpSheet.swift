import SwiftUI
import SwiftData

/// Minimal capture sheet shown over the focus surface. Runs the same
/// transcribe -> classify -> review pipeline without leaving focus; the timer keeps running.
struct QuickDumpSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(PurchaseManager.self) private var purchaseManager
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]

    private enum Phase {
        case input
        case recording
        case working
        case saved(StreamCaptures.Receipt)
        case reviewing(ClassificationResult, transcript: String)
    }

    @State private var phase: Phase = .input
    @State private var text = ""
    @State private var errorMessage: String?
    @FocusState private var textFocused: Bool

    private static let draftKey = "quickDumpDraft"

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            switch phase {
            case .input: inputView
            case .recording:
                RecordingView(
                    onFinished: { url in Task { await processAudio(url: url) } },
                    onCancel: { phase = .input },
                    onError: { fail($0) }
                )
            case .working:
                WaveformView(state: .processing)
            case .saved(let receipt):
                ConfirmationView(saved: receipt) { dismiss() }
            case .reviewing(let result, let transcript):
                ReviewView(
                    result: result,
                    transcript: transcript,
                    onSaved: { phase = .saved($0) },
                    onDiscard: { dismiss() }
                )
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            if text.isEmpty, let draft = UserDefaults.standard.string(forKey: Self.draftKey) {
                text = draft
            }
        }
        .onDisappear { saveDraft() }
        .alert("Something went wrong", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var inputView: some View {
        VStack(spacing: 20) {
            HStack {
                Text("Capture a thought")
                    .font(AppFonts.display(size: 22))
                    .foregroundStyle(AppColors.textPrimary)
                Spacer()
                Button("Close") { dismiss() }
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
            Text("Your timer keeps running.")
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 12) {
                TextField("What's on your mind?", text: $text, axis: .vertical)
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textPrimary)
                    .focused($textFocused)
                    .lineLimit(1...5)
                    .submitLabel(.done)
                    .onSubmit { submit() }

                Button {
                    if purchaseManager.isPro {
                        textFocused = false
                        phase = .recording
                    }
                } label: {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(purchaseManager.isPro ? AppColors.accentForeground : AppColors.textMuted)
                        .frame(width: 44, height: 44)
                        .background(purchaseManager.isPro ? AppColors.accent : AppColors.surface)
                        .clipShape(Circle())
                }
                .disabled(!purchaseManager.isPro)
                .accessibilityLabel("Record")

                Button { submit() } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(trimmed.isEmpty ? AppColors.divider : AppColors.accent)
                }
                .disabled(trimmed.isEmpty)
                .accessibilityLabel("Save thought")
            }
            .padding(16)
            .background(AppColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20))

            Spacer()
        }
        .padding(24)
        .onAppear { textFocused = true }
    }

    // MARK: - Actions

    private func saveDraft() {
        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.draftKey)
        } else {
            UserDefaults.standard.set(text, forKey: Self.draftKey)
        }
    }

    private func submit() {
        guard !trimmed.isEmpty else { return }
        let value = trimmed
        textFocused = false
        if purchaseManager.isPro {
            // Keep `text` until classification succeeds so a failure can be retried.
            Task { await classify(text: value) }
        } else {
            let task = FocusTask(title: value, sortOrder: openTasks.count)
            modelContext.insert(task)
            do {
                try modelContext.save()
                text = ""
                phase = .saved(.init(tasks: [task.id]))
            } catch {
                modelContext.delete(task)
                fail("Couldn’t save. Please try again.")
            }
        }
    }

    private func processAudio(url: URL) async {
        phase = .working
        do {
            let transcript = try await AIPlanningService.shared.transcribe(audioFileURL: url)
            try? FileManager.default.removeItem(at: url)
            text = transcript  // preserved if classification fails
            await classify(text: transcript)
        } catch {
            try? FileManager.default.removeItem(at: url)
            fail(message(for: error))
        }
    }

    private func classify(text input: String) async {
        phase = .working
        do {
            let result = try await AIPlanningService.shared.classifyDump(
                brainDump: input,
                context: makePlanningContext()
            )
            let inputText = input
            text = ""
            phase = .reviewing(result, transcript: inputText)
        } catch {
            fail(message(for: error))
        }
    }

    private func fail(_ message: String) {
        errorMessage = message
        phase = .input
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
}

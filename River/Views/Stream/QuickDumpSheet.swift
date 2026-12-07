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
        case working(String)
        case reviewing(ClassificationResult)
    }

    @State private var phase: Phase = .input
    @State private var text = ""
    @State private var errorMessage: String?
    @FocusState private var textFocused: Bool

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
            case .working(let label):
                VStack(spacing: 16) {
                    ProgressView()
                    Text(label)
                        .font(AppFonts.body)
                        .foregroundStyle(AppColors.textSecondary)
                }
            case .reviewing(let result):
                ReviewView(
                    result: result,
                    onSaved: { _, _ in dismiss() },
                    onDiscard: { dismiss() }
                )
            }
        }
        .presentationDetents([.medium, .large])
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
                Text("Quick dump")
                    .font(AppFonts.headline)
                    .foregroundStyle(AppColors.textPrimary)
                Spacer()
                Button("Close") { dismiss() }
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
            Text("Get it out of your head. Your timer keeps running.")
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
                        .foregroundStyle(purchaseManager.isPro ? AppColors.sage : AppColors.border)
                        .frame(width: 40, height: 40)
                        .background(AppColors.sageSoft)
                        .clipShape(Circle())
                }
                .disabled(!purchaseManager.isPro)
                .accessibilityLabel("Record")

                Button { submit() } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(trimmed.isEmpty ? AppColors.border : AppColors.sage)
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

    private func submit() {
        guard !trimmed.isEmpty else { return }
        let value = trimmed
        text = ""
        textFocused = false
        if purchaseManager.isPro {
            Task { await classify(text: value) }
        } else {
            modelContext.insert(FocusTask(title: value, sortOrder: openTasks.count))
            dismiss()
        }
    }

    private func processAudio(url: URL) async {
        phase = .working("Listening...")
        do {
            let transcript = try await AIPlanningService.shared.transcribe(audioFileURL: url)
            try? FileManager.default.removeItem(at: url)
            await classify(text: transcript)
        } catch {
            try? FileManager.default.removeItem(at: url)
            fail(message(for: error))
        }
    }

    private func classify(text: String) async {
        phase = .working("Sorting your thoughts...")
        do {
            let result = try await AIPlanningService.shared.classifyDump(
                brainDump: text,
                context: makePlanningContext()
            )
            phase = .reviewing(result)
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
        let hour = Calendar.current.component(.hour, from: Date())
        let timeOfDay: String
        switch hour {
        case 5..<12: timeOfDay = "morning"
        case 12..<17: timeOfDay = "afternoon"
        default: timeOfDay = "evening"
        }
        return PlanningContext(existingTaskCount: openTasks.count, timeOfDay: timeOfDay)
    }
}

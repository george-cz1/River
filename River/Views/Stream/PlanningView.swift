import SwiftUI
import SwiftData

struct PlanningView: View {
    let onClose: () -> Void
    let onFinished: (_ tasks: Int, _ thoughts: Int) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]

    @State private var thread: [String] = []
    @State private var currentQuestion: String?
    @State private var answer = ""
    @State private var isWorking = false
    @State private var isRecording = false
    @State private var isTranscribing = false
    @State private var taskCount = 0
    @State private var thoughtCount = 0
    @State private var errorMessage: String?
    @State private var fetchFailed = false
    @State private var finishRequested = false
    @State private var memoryContext: PlanningRitualService.MemoryContext?
    @State private var recordingService = AudioRecordingService()
    @FocusState private var inputFocused: Bool

    private var canSend: Bool {
        !isWorking && !isRecording && !isTranscribing && currentQuestion != nil
            && !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var exchangeCount: Int {
        thread.filter { $0.hasPrefix("A:") }.count
    }

    private var waveformState: WaveformState {
        if isRecording { return .listening }
        if isWorking || isTranscribing { return .processing }
        return .idle
    }

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar

                // --- Top half: AI question area ---
                Spacer(minLength: 0)
                aiArea
                Spacer(minLength: 0)

                // --- Center: Waveform divider ---
                WaveformView(state: waveformState, audioLevel: isRecording ? recordingService.normalizedLevel : 0)
                    .frame(height: 60)
                    .padding(.horizontal, -24)

                // --- Bottom half: User response area ---
                Spacer(minLength: 0)
                userArea
                Spacer(minLength: 0)

                micAndInput
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .task { await fetchFirstQuestion() }
        .onChange(of: recordingFinishedURL) { _, url in
            guard let url else { return }
            Task { await handleRecordingFinished(url: url) }
        }
        .onChange(of: recordingFailure) { _, message in
            guard let message else { return }
            errorMessage = "Recording failed: \(message)"
            isRecording = false
        }
    }

    // MARK: - Recording state helpers

    private var recordingFinishedURL: URL? {
        if case .finished(let url) = recordingService.state { return url }
        return nil
    }

    private var recordingFailure: String? {
        if case .failed(let error) = recordingService.state { return error.localizedDescription }
        return nil
    }

    // MARK: - Subviews

    private var topBar: some View {
        HStack {
            Button { onClose() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(AppColors.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close")
            Spacer()
            if exchangeCount > 0 {
                Text("Planning")
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textMuted)
            }
            Spacer()
            Button("Done") { finish() }
                .font(AppFonts.body)
                .foregroundStyle(AppColors.accent)
        }
    }

    private var aiArea: some View {
        VStack(spacing: 12) {
            if exchangeCount == 0 && !isWorking {
                Text("Good \(planningContext().timeOfDay)")
                    .font(AppFonts.display(size: 28))
                    .foregroundStyle(AppColors.textPrimary)
                    .transition(.opacity)
            }

            if let question = currentQuestion {
                Text(question)
                    .font(AppFonts.display(size: 22))
                    .foregroundStyle(AppColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
                    .id(question)
            }

            if fetchFailed, !isWorking {
                VStack(spacing: 12) {
                    Text(errorMessage ?? "Something went wrong. Please try again.")
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("Retry") { retry() }
                        .font(AppFonts.body)
                        .foregroundStyle(AppColors.accent)
                }
            }

            if taskCount > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 12))
                    Text("\(taskCount) task\(taskCount == 1 ? "" : "s") captured")
                        .font(AppFonts.caption)
                }
                .foregroundStyle(AppColors.accent.opacity(0.7))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: currentQuestion)
    }

    private var userArea: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(Array(thread.enumerated()), id: \.offset) { _, line in
                    HStack {
                        if line.hasPrefix("A:") { Spacer() }
                        Text(String(line.dropFirst(3)))
                            .font(AppFonts.caption)
                            .foregroundStyle(line.hasPrefix("Q:") ? AppColors.textSecondary.opacity(0.6) : AppColors.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(line.hasPrefix("A:") ? AppColors.surface : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        if line.hasPrefix("Q:") { Spacer() }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.bottom)
        .frame(maxHeight: 140)
    }

    private var micAndInput: some View {
        VStack(spacing: 12) {
            if isRecording {
                HStack {
                    Text(formatElapsed(recordingService.elapsedSeconds))
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .monospacedDigit()
                    Spacer()
                    Button("Cancel") {
                        recordingService.cancel()
                        isRecording = false
                    }
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
                }
            }

            if isTranscribing {
                Text("Listening...")
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }

            HStack(spacing: 12) {
                TextField("Type your answer", text: $answer, axis: .vertical)
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textPrimary)
                    .focused($inputFocused)
                    .submitLabel(.send)
                    .onSubmit { submit() }
                    .lineLimit(1...4)
                    .disabled(currentQuestion == nil || isRecording || isTranscribing)

                if canSend {
                    Button { submit() } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(AppColors.accent)
                    }
                    .accessibilityLabel("Send answer")
                } else {
                    Button { isRecording ? stopRecording() : startRecording() } label: {
                        Circle()
                            .fill(isRecording ? AppColors.accent : AppColors.accent)
                            .frame(width: 36, height: 36)
                            .overlay {
                                if isRecording {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(AppColors.accentForeground)
                                        .frame(width: 14, height: 14)
                                } else {
                                    Image(systemName: "mic.fill")
                                        .font(.system(size: 14, weight: .regular))
                                        .foregroundStyle(AppColors.accentForeground)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(currentQuestion == nil || isWorking || isTranscribing)
                    .accessibilityLabel(isRecording ? "Stop recording" : "Start recording")
                }
            }
            .padding(16)
            .background(AppColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
    }

    // MARK: - Recording

    private func startRecording() {
        Task {
            let granted = await recordingService.requestPermission()
            guard granted else {
                errorMessage = "Microphone access is required. Enable it in Settings."
                return
            }
            do {
                try recordingService.startRecording()
                isRecording = true
            } catch {
                errorMessage = "Could not start recording: \(error.localizedDescription)"
            }
        }
    }

    private func stopRecording() {
        recordingService.stopRecording()
        isRecording = false
    }

    private func handleRecordingFinished(url: URL) async {
        isTranscribing = true
        do {
            let transcript = try await AIPlanningService.shared.transcribe(audioFileURL: url)
            try? FileManager.default.removeItem(at: url)
            isTranscribing = false
            answer = transcript
            submit()
        } catch {
            try? FileManager.default.removeItem(at: url)
            isTranscribing = false
            errorMessage = "Transcription failed. Please try again."
        }
    }

    // MARK: - Flow

    private func planningContext() -> PlanningContext {
        PlanningContext.current(openTaskCount: openTasks.count)
    }

    private enum NextStep {
        case question(String, tasks: [PlanningTaskExtract])
        case done(tasks: [PlanningTaskExtract])
        case failed
    }

    private func fetchNext() async -> NextStep {
        guard let memory = memoryContext else { return .failed }
        do {
            let data = try await fetchPlanningResponse(memory: memory)
            return parsePlanningResponse(data)
        } catch {
            errorMessage = message(for: error)
            return .failed
        }
    }

    private func fetchPlanningResponse(memory: PlanningRitualService.MemoryContext) async throws -> Data {
        let contextSummary = PlanningRitualService.shared.formatContextSummary(memory)
        let ctx = planningContext()
        let prompt = PlanningPromptBuilder.planningRitualPrompt(
            thread: thread,
            memorySummary: contextSummary,
            context: ctx
        )
        return try await AIPlanningService.shared.callClaudeRaw(
            brainDump: thread.joined(separator: "\n"),
            context: ctx,
            systemPrompt: prompt
        )
    }

    private func parsePlanningResponse(_ data: Data) -> NextStep {
        if let response = try? JSONDecoder().decode(PlanningResponse.self, from: data) {
            let question = response.question.trimmingCharacters(in: .whitespacesAndNewlines)
            let tasks = response.tasks ?? []
            if question.range(of: PlanningPromptBuilder.planningDoneMarker, options: .caseInsensitive) != nil {
                return .done(tasks: tasks)
            }
            return question.isEmpty ? .failed : .question(question, tasks: tasks)
        }
        guard let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            return .failed
        }
        let isDone = text.range(of: PlanningPromptBuilder.planningDoneMarker, options: .caseInsensitive) != nil
        return isDone ? .done(tasks: []) : .question(text, tasks: [])
    }

    private func apply(_ step: NextStep) -> Bool {
        switch step {
        case .question(let q, let tasks):
            saveTasks(tasks)
            currentQuestion = q
            inputFocused = true
            return false
        case .done(let tasks):
            saveTasks(tasks)
            return true
        case .failed:
            if errorMessage == nil { errorMessage = "Something went wrong. Please try again." }
            fetchFailed = true
            return false
        }
    }

    private func fetchFirstQuestion() async {
        guard currentQuestion == nil, thread.isEmpty, !isWorking else { return }
        memoryContext = PlanningRitualService.shared.buildMemoryContext(modelContext: modelContext)
        await loadNext()
    }

    private func retry() {
        Task { await loadNext() }
    }

    private func loadNext() async {
        fetchFailed = false
        errorMessage = nil
        isWorking = true
        let step = await fetchNext()
        isWorking = false
        if apply(step) || finishRequested { performFinish() }
    }

    private func submit() {
        guard canSend, let question = currentQuestion else { return }
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        answer = ""
        thread.append("Q: \(question)")
        thread.append("A: \(text)")
        currentQuestion = nil
        fetchFailed = false
        errorMessage = nil
        isWorking = true

        Task {
            modelContext.insert(JournalEntry(text: text, type: .reflection))
            thoughtCount += 1
            try? modelContext.save()

            let step = await fetchNext()
            isWorking = false
            if apply(step) || finishRequested { performFinish() }
        }
    }

    private func saveTasks(_ tasks: [PlanningTaskExtract]) {
        guard !tasks.isEmpty else { return }
        var nextOrder = (openTasks.map(\.sortOrder).max() ?? 0) + 1
        for task in tasks where !task.title.trimmingCharacters(in: .whitespaces).isEmpty {
            let focus = FocusTask(title: task.title, sortOrder: nextOrder)
            focus.estimatedMinutes = task.estimatedMinutes ?? 0
            focus.aiCategory = task.category
            focus.isAIGenerated = true
            modelContext.insert(focus)
            nextOrder += 1
            taskCount += 1
        }
        try? modelContext.save()
    }

    private func finish() {
        if isWorking {
            finishRequested = true
        } else {
            performFinish()
        }
    }

    private func performFinish() {
        finishRequested = false
        if taskCount + thoughtCount == 0 {
            onClose()
        } else {
            onFinished(taskCount, thoughtCount)
        }
    }

    private func message(for error: Error) -> String {
        (error as? AIPlanningService.PlanningError)?.errorDescription ?? "Something went wrong. Please try again."
    }

    private func formatElapsed(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Response Types

private struct PlanningResponse: Decodable {
    let question: String
    let tasks: [PlanningTaskExtract]?
}

private struct PlanningTaskExtract: Decodable {
    let title: String
    let estimatedMinutes: Int?
    let category: String?
}

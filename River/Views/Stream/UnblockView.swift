import SwiftUI
import SwiftData

/// Unblock Mode: the AI asks one short question at a time; each answer is classified into the stream.
struct UnblockView: View {
    let onClose: () -> Void
    let onFinished: (StreamCaptures.Receipt) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]

    @State private var thread: [String] = []
    @State private var currentQuestion: String?
    @State private var answer = ""
    @State private var isWorking = false
    @State private var saved = StreamCaptures.Receipt()
    @State private var saveFailed = false
    @State private var errorMessage: String?
    @State private var fetchFailed = false
    @State private var finishRequested = false
    @FocusState private var inputFocused: Bool

    private var canSend: Bool {
        !isWorking && currentQuestion != nil
            && !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                conversation
                Spacer(minLength: 0)
                inputBar
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .task { await fetchFirstQuestion() }
        .alert("Couldn’t save that answer. Please send it again.", isPresented: $saveFailed) {}
    }

    // MARK: - Subviews

    private var topBar: some View {
        HStack {
            Button { finish() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(AppColors.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close")
            Spacer()
            Button("Done") { finish() }
                .font(AppFonts.body)
                .foregroundStyle(AppColors.accent)
        }
    }

    private var conversation: some View {
        VStack(spacing: 20) {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Array(thread.enumerated()), id: \.offset) { _, line in
                        Text(String(line.dropFirst(3)))
                            .font(AppFonts.caption)
                            .foregroundStyle(AppColors.textSecondary.opacity(line.hasPrefix("Q:") ? 0.6 : 0.9))
                            .italic(line.hasPrefix("A:"))
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .frame(maxHeight: 140)

            if let question = currentQuestion {
                Text(question)
                    .font(AppFonts.display(size: 22))
                    .foregroundStyle(AppColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
                    .id(question)
            }

            if isWorking {
                ProgressView().tint(AppColors.accent)
            }

            if fetchFailed, !isWorking {
                VStack(spacing: 12) {
                    Text(errorMessage ?? "I couldn’t get the next question. Try again.")
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("Try again") { retry() }
                        .font(AppFonts.body)
                        .foregroundStyle(AppColors.accent)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: currentQuestion)
    }

    private var inputBar: some View {
        HStack(spacing: 12) {
            TextField("Type your answer", text: $answer, axis: .vertical)
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textPrimary)
                .focused($inputFocused)
                .submitLabel(.send)
                .onSubmit { submit() }
                .lineLimit(1...4)
                .disabled(currentQuestion == nil)

            Button { submit() } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(canSend ? AppColors.accent : AppColors.divider)
            }
            .disabled(!canSend)
            .accessibilityLabel("Send answer")
        }
        .padding(16)
        .background(AppColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Flow

    private func context() -> PlanningContext {
        PlanningContext.current(openTaskCount: openTasks.count)
    }

    private enum NextStep {
        case question(String)
        case done
        case failed
    }

    private func fetchNext() async -> NextStep {
        do {
            let next = try await AIPlanningService.shared.unblockQuestion(thread: thread, context: context())
            let trimmed = next.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.range(of: PlanningPromptBuilder.unblockDoneMarker, options: .caseInsensitive) != nil {
                return .done
            }
            return trimmed.isEmpty ? .failed : .question(trimmed)
        } catch {
            errorMessage = message(for: error)
            return .failed
        }
    }

    /// Applies a fetch result. Returns true when the session should end.
    private func apply(_ step: NextStep) -> Bool {
        switch step {
        case .question(let q):
            currentQuestion = q
            inputFocused = true
            return false
        case .done:
            if thread.isEmpty {
                currentQuestion = "What's on your mind?"
                inputFocused = true
                return false
            }
            return true
        case .failed:
            if errorMessage == nil { errorMessage = "I couldn’t get the next question. Try again." }
            fetchFailed = true
            return false
        }
    }

    private func fetchFirstQuestion() async {
        guard currentQuestion == nil, thread.isEmpty, !isWorking else { return }
        await loadNext()
    }

    /// Retry after a failed fetch (first question or mid-session). The view stays put; Done still
    /// saves whatever has been captured.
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
            // Classify the answer into the stream while the next question is fetched.
            async let classification = classifyAndSave(text)
            let step = await fetchNext()
            guard await classification else {
                isWorking = false
                finishRequested = false
                thread.removeLast(2)
                currentQuestion = question
                answer = text
                saveFailed = true
                return
            }
            isWorking = false
            if apply(step) || finishRequested { performFinish() }
        }
    }

    /// Classifies one answer and inserts the resulting tasks and journal entries. On failure the
    /// answer is saved as a reflection so nothing the user said is lost.
    private func classifyAndSave(_ text: String) async -> Bool {
        let result = try? await AIPlanningService.shared.classifyDump(brainDump: text, context: context())
        var tasks: [FocusTask] = []
        var notes: [JournalEntry] = []
        let base = (openTasks.map(\.sortOrder).max() ?? 0) + 1
        if let result {
            for proposed in result.tasks where !proposed.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                tasks.append(FocusTask(from: proposed, sortOrder: base + tasks.count))
            }
            for title in result.deferred where !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                tasks.append(FocusTask(title: title, sortOrder: base + tasks.count))
            }
            for entry in result.journalEntries {
                let note = JournalEntry(text: entry.text, type: entry.type)
                note.metadata = entry.metadata
                notes.append(note)
            }
        }
        if tasks.isEmpty && notes.isEmpty {
            notes.append(JournalEntry(text: text, type: .reflection))
        }
        for task in tasks { modelContext.insert(task) }
        for note in notes { modelContext.insert(note) }
        do {
            try modelContext.save()
            saved.tasks.append(contentsOf: tasks.map(\.id))
            saved.notes.append(contentsOf: notes.map(\.id))
            return true
        } catch {
            for task in tasks { modelContext.delete(task) }
            for note in notes { modelContext.delete(note) }
            return false
        }
    }

    /// Done tapped: finish now, or as soon as in-flight work completes.
    private func finish() {
        if isWorking {
            finishRequested = true
        } else {
            performFinish()
        }
    }

    private func performFinish() {
        finishRequested = false
        if saved.isEmpty {
            onClose()
        } else {
            onFinished(saved)
        }
    }

    private func message(for error: Error) -> String {
        (error as? AIPlanningService.PlanningError)?.errorDescription ?? "I couldn’t get the next question. Try again."
    }
}

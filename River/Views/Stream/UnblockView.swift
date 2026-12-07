import SwiftUI
import SwiftData

/// Unblock Mode: the AI asks one short question at a time; each answer is classified into the stream.
struct UnblockView: View {
    let onClose: () -> Void
    let onFinished: (_ tasks: Int, _ thoughts: Int) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]

    @State private var thread: [String] = []
    @State private var currentQuestion: String?
    @State private var answer = ""
    @State private var isWorking = false
    @State private var taskCount = 0
    @State private var thoughtCount = 0
    @State private var errorMessage: String?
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
        .alert("Something went wrong", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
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
            Button("Done") { finish() }
                .font(AppFonts.body)
                .foregroundStyle(AppColors.sage)
                .disabled(isWorking)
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
                    .font(AppFonts.timerDisplay(size: 32))
                    .foregroundStyle(AppColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
                    .id(question)
            }

            if isWorking {
                ProgressView().tint(AppColors.sage)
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
                    .foregroundStyle(canSend ? AppColors.sage : AppColors.border)
            }
            .disabled(!canSend)
            .accessibilityLabel("Send answer")
        }
        .padding(16)
        .background(AppColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }

    // MARK: - Flow

    private func context() -> PlanningContext {
        PlanningContext.current(openTaskCount: openTasks.count)
    }

    private func fetchFirstQuestion() async {
        guard currentQuestion == nil, thread.isEmpty else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let q = try await AIPlanningService.shared.unblockQuestion(thread: [], context: context())
            currentQuestion = q == PlanningPromptBuilder.unblockDoneMarker ? "What's on your mind?" : q
            inputFocused = true
        } catch {
            errorMessage = message(for: error)
            onClose()
        }
    }

    private func submit() {
        guard canSend, let question = currentQuestion else { return }
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        answer = ""
        thread.append("Q: \(question)")
        thread.append("A: \(text)")
        currentQuestion = nil
        isWorking = true

        let snapshot = thread
        Task {
            // Classify the answer into the stream while the next question is fetched.
            async let classification: Void = classifyAndSave(text)
            var next: String?
            do {
                next = try await AIPlanningService.shared.unblockQuestion(thread: snapshot, context: context())
            } catch {
                errorMessage = message(for: error)
            }
            await classification
            isWorking = false

            if let next, next != PlanningPromptBuilder.unblockDoneMarker, !next.isEmpty {
                currentQuestion = next
                inputFocused = true
            } else {
                finish()
            }
        }
    }

    /// Classifies one answer and inserts the resulting tasks and journal entries. On failure the
    /// answer is saved as a reflection so nothing the user said is lost.
    private func classifyAndSave(_ text: String) async {
        do {
            let result = try await AIPlanningService.shared.classifyDump(brainDump: text, context: context())
            var nextOrder = (openTasks.map(\.sortOrder).max() ?? 0) + 1
            for proposed in result.tasks where !proposed.title.trimmingCharacters(in: .whitespaces).isEmpty {
                modelContext.insert(FocusTask(from: proposed, sortOrder: nextOrder))
                nextOrder += 1
                taskCount += 1
            }
            for entry in result.journalEntries {
                modelContext.insert(JournalEntry(text: entry.text, type: entry.type))
                thoughtCount += 1
            }
        } catch {
            modelContext.insert(JournalEntry(text: text, type: .reflection))
            thoughtCount += 1
        }
        try? modelContext.save()
    }

    private func finish() {
        guard !isWorking else { return }
        if taskCount + thoughtCount == 0 {
            onClose()
        } else {
            onFinished(taskCount, thoughtCount)
        }
    }

    private func message(for error: Error) -> String {
        (error as? AIPlanningService.PlanningError)?.errorDescription ?? "Something went wrong. Please try again."
    }
}

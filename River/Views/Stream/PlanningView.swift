import SwiftUI
import SwiftData

/// Kept by Stream across interruptions and tab switches. Only the current
/// question is presented in Stream. Journal owns persisted answers.
@MainActor @Observable
final class PlanningSession {
    #if DEBUG
    private(set) var trace: UUID?
    private var submittedTrace: UUID?
    #endif
    private let modelContext: ModelContext
    private let selection: String
    private var answerGeneration: String?
    private(set) var thread: [String] = []
    private(set) var newTitles: [String] = []
    private(set) var currentQuestion: String?
    private(set) var isWorking = false
    private(set) var isTranscribing = false
    private(set) var saved = StreamCaptures.Receipt()
    private(set) var errorMessage: String?
    private(set) var fetchFailed = false
    private(set) var closed = false
    private(set) var retryAudio: URL?
    var answer = ""
    private let store = DayPlanStore.shared
    private let day = DayPlan.DateKey()
    private var lastSignature = ""
    private(set) var rows: [DayPlan.Row] = []
    private(set) var draft: DayPlan.Draft?
    private(set) var reviewing = false
    private(set) var notice: String?
    private(set) var acceptedFirst: UUID?
    var reviewTitle: String {
        if let minutes = hints.minutes { return "Review my \(minutes)-minute plan" }
        return "Review today’s plan"
    }
    private(set) var started = false
    private var hints = DayPlan.Hints()

    static let availability = "How much time do you have for tasks today?"

    var hasLocalWork: Bool { !rows.isEmpty }
    var canReview: Bool { !closed && !isWorking && !isTranscribing && retryAudio == nil && answer.isEmpty }
    var storageIssue: Bool { store.failed }
    var expired: Bool { day != DayPlan.DateKey() }

    func start() {
        guard !started else { return }
        started = true
        store.expire()
        do {
            try refreshRows()
            if let checkpoint = store.state.checkpoint, checkpoint.date == day {
                try restore(checkpoint)
            } else if !rows.isEmpty {
                currentQuestion = Self.availability
                checkpoint()
            } else {
                requestQuestion()
            }
        } catch {
            errorMessage = "I couldn’t check your plan. Try again."
            started = false
            fetchFailed = true
        }
    }

    private func refreshRows() throws {
        let open = try openTasks()
        rows = DayPlan.rows(open, selection: selection)
        if Set(open.map(\.id)).count != open.count {
            throw PlanIssue.duplicate
        }
    }
    private enum PlanIssue: Error { case duplicate }

    private func history(_ ids: [UUID]) throws -> [String]? {
        guard !ids.isEmpty else { return [] }
        let answers = try modelContext.fetch(FetchDescriptor<JournalEntry>(predicate: #Predicate { ids.contains($0.id) }))
        guard answers.count == ids.count, Set(answers.map(\.id)).count == ids.count else { return nil }
        let byID = Dictionary(uniqueKeysWithValues: answers.map { ($0.id, $0) })
        var restored = [String]()
        for id in ids {
            guard let entry = byID[id], let question = entry.planningQuestion,
                  entry.useForPlanning != false, entry.memoryCorrection == nil,
                  entry.memoryExpiresAt.map({ $0 > Date() }) ?? true else { return nil }
            restored += ["Q: " + question, "A: " + entry.text]
        }
        return restored
    }

    private func signature(_ payload: String) throws -> String {
        // Ignore wall-clock seconds, but include context, privacy choices and all task revisions.
        var json = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] ?? [:]
        json.removeValue(forKey: "now")
        let data = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        return DayPlan.digest([data.base64EncodedString(), LearningConsent.current ?? ""] +
                              rows.map { $0.id.uuidString + $0.revision })
    }

    private func restore(_ cp: DayPlanStore.Checkpoint) throws {
        let restored = try history(cp.notes)
        if let restored {
            thread = restored
            saved.notes = cp.notes
            let openIDs = Set(rows.map(\.id))
            saved.tasks = cp.tasks.filter { openIDs.contains($0) }
        }
        let stamp = try signature(payload())
        currentQuestion = cp.question
        answer = cp.answer
        hints = cp.hints ?? DayPlan.Hints()
        draft = cp.draft
        reviewing = cp.review
        lastSignature = stamp
        if restored == nil || stamp != cp.signature {
            resetQuestion()
        } else if currentQuestion == nil && !reviewing {
            fetchFailed = true
            errorMessage = "Your place is saved. Get the next question when you’re ready."
        }
        checkpoint()
    }

    private func resetQuestion() {
        notice = answer.isEmpty ? "Things changed. Let’s check what still fits." :
            "Things changed. Check your draft before sending it."
        currentQuestion = Self.availability
        if !answer.isEmpty { currentQuestion = "What would you like to plan now?" }
        reviewing = false
        draft = nil
        hints = DayPlan.Hints()
        fetchFailed = false
        errorMessage = nil
    }

    func revalidate() {
        guard started, !closed, !isWorking, !isTranscribing else { return }
        do {
            try refreshRows()
            guard !expired else {
                notice = "It’s a new day. Finish this conversation to start a fresh plan."
                return
            }
            let restored = try history(saved.notes)
            if restored != thread {
                thread = []
                saved.notes = []
                saved.tasks = []
                saved.suggestions = [:]
                resetQuestion()
            }
            let stamp = try signature(payload())
            if !lastSignature.isEmpty && stamp != lastSignature { resetQuestion() }
            lastSignature = stamp
            checkpoint()
        } catch { errorMessage = "I couldn’t check your tasks. Try again." }
    }

    func checkpoint() {
        guard started, !closed, !expired else { return }
        if lastSignature.isEmpty {
            do { lastSignature = try signature(payload()) }
            catch { errorMessage = "I couldn’t save your place."; return }
        }
        store.save(.init(date: day, notes: saved.notes, tasks: saved.tasks,
                         question: currentQuestion, answer: answer, draft: draft,
                         review: reviewing, signature: lastSignature, hints: hints))
    }

    func finish() {
        guard !isWorking, !isTranscribing, retryAudio == nil else { return }
        guard store.save(nil) else { errorMessage = "I couldn’t close the draft. Try again."; return }
        closed = true
    }

    func review() {
        guard canReview else { return }
        do {
            try refreshRows()
            guard !expired else { revalidate(); return }
            if draft?.isCurrent(rows) == false { draft = nil }
            if draft == nil, let minutes = hints.minutes, minutes <= DayPlan.remaining() {
                draft = DayPlan.propose(rows, minutes: minutes, hints: hints)
            }
            reviewing = true
            checkpoint()
        } catch { errorMessage = "I couldn’t check the whole list. Try again." }
    }

    func resumeQuestions() {
        reviewing = false
        if currentQuestion == nil && !fetchFailed { currentQuestion = "What else needs time today?" }
        checkpoint()
    }

    func propose(_ minutes: Int) {
        guard !expired, !isWorking, !isTranscribing else { return }
        do {
            try refreshRows()
            guard minutes > 0, minutes <= DayPlan.remaining() else {
                notice = "There’s less time left today. Choose a shorter window."
                return
            }
            hints.minutes = minutes
            draft = DayPlan.propose(rows, minutes: minutes, hints: hints)
            reviewing = true
            notice = nil
            currentQuestion = "What else needs time today?"
            answer = ""
            checkpoint()
        } catch { errorMessage = "I couldn’t check the whole list. Try again." }
    }

    func toggle(_ row: DayPlan.Row) {
        draft?.toggle(row)
        if draft?.choices.contains(DayPlan.Choice(row)) == true { hints.later.remove(row.id) }
        else { hints.later.insert(row.id) }
        checkpoint()
    }

    func changeTime() {
        draft = nil
        notice = nil
        checkpoint()
    }

    func accept(confirmedUnknown: Bool) {
        guard let draft else { return }
        guard !expired else { revalidate(); return }
        do {
            try refreshRows()
            guard draft.isCurrent(rows) else {
                self.draft = nil
                notice = "Your list changed. Check the new tasks before choosing a plan."
                checkpoint()
                return
            }
            let selected = draft.selected(in: rows)
            guard confirmedUnknown || selected.allSatisfy({ draft.workMinutes($0) > 0 }) else {
                notice = "Check that you have time for the tasks without estimates."
                return
            }
            guard !selected.isEmpty, selected.count == draft.choices.count,
                  draft.total(selected) <= min(draft.minutes, DayPlan.remaining()) else {
                notice = "That’s more than the time available. Move something to later."
                return
            }
            guard store.accept(draft) else { errorMessage = "I couldn’t save this plan. Try again."; return }
            #if DEBUG
            ConversationHistory.shared.update(trace) { $0.saved.append("Accepted plan · " + selected.map(\.title).joined(separator: ", ")) }
            #endif
            acceptedFirst = selected.first?.id
            closed = true
        } catch { errorMessage = "I couldn’t check the whole list. Try again." }
    }


    init(context: ModelContext, selection: String) {
        self.modelContext = context
        self.selection = selection
    }

    private func openTasks() throws -> [FocusTask] {
        try modelContext.fetch(FetchDescriptor<FocusTask>(predicate: #Predicate { !$0.isCompleted }))
    }

    var canAnswer: Bool {
        currentQuestion != nil && !expired && !reviewing && !closed && !isWorking && !isTranscribing
    }

    private var exchangeCount: Int { saved.notes.count }

    func transcribe(_ url: URL, duration: Double? = nil) {
        guard canAnswer else { return }
        retryAudio = url
        isTranscribing = true
        errorMessage = nil
        Task {
            #if DEBUG
            let voice = ConversationHistory.shared.begin("Planning · Voice", duration: duration)
            let began = Date()
            #endif
            defer { isTranscribing = false }
            do {
                #if DEBUG
                let text = try await ConversationHistory.$current.withValue(voice) {
                    try await AIPlanningService.shared.transcribe(audioFileURL: url)
                }
                #else
                let text = try await AIPlanningService.shared.transcribe(audioFileURL: url)
                #endif
                #if DEBUG
                ConversationHistory.shared.update(voice) {
                    $0.input = text
                    $0.transcriptionSeconds = Date().timeIntervalSince(began)
                }
                #endif
                guard !closed else { return }
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    errorMessage = "I couldn’t hear an answer. Retry or discard this recording."
                    return
                }
                if StreamPolicy.needsReview(text, seconds: duration) {
                    answer = text
                    errorMessage = "Check the words before sending your answer."
                    retryAudio = nil
                    try? FileManager.default.removeItem(at: url)
                    #if DEBUG
                    ConversationHistory.shared.finish(voice, "Needs review")
                    #endif
                    return
                }
                discardAudio()
                answer = text
                isTranscribing = false
                #if DEBUG
                submittedTrace = voice
                #endif
                submit()
            } catch {
                #if DEBUG
                ConversationHistory.shared.finish(voice, "Transcription failed")
                #endif
                errorMessage = message(for: error)
            }
        }
    }

    func discardAudio() {
        if let retryAudio { try? FileManager.default.removeItem(at: retryAudio) }
        retryAudio = nil
        errorMessage = nil
    }

    func requestQuestion() {
        if !started { start(); return }
        guard !isWorking, !closed, !expired, currentQuestion == nil else { return }
        fetchFailed = false
        errorMessage = nil
        newTitles = []
        isWorking = true
        Task {
            #if DEBUG
            let attempt = submittedTrace ?? ConversationHistory.shared.begin("Planning", input: thread.last.map { String($0.dropFirst(3)) } ?? "")
            submittedTrace = nil
            trace = attempt
            let step = await ConversationHistory.$current.withValue(attempt) { await fetchNext() }
            defer {
                ConversationHistory.shared.finish(attempt, errorMessage ?? (fetchFailed ? "Failed" : "Processed"))
            }
            #else
            let step = await fetchNext()
            #endif
            isWorking = false
            guard !closed else { return }
            if apply(step) {
                if !rows.isEmpty {
                    review()
                } else { finish() }
            }
            if !closed {
                do {
                    try refreshRows()
                    lastSignature = try signature(payload())
                    checkpoint()
                } catch { errorMessage = "I couldn’t save your place." }
            }
        }
    }
    private enum NextStep {
        case question(String, tasks: [PlanningTaskExtract])
        case done(tasks: [PlanningTaskExtract])
        case failed
    }

    private func fetchNext() async -> NextStep {
        do {
            let generation = LearningConsent.current
            let learning = generation != nil && generation == answerGeneration
            let data = try await fetchPlanningResponse(learning: learning)
            guard !closed, !Task.isCancelled, generation == LearningConsent.current else { return .failed }
            let step = parsePlanningResponse(data)
            if case .failed = step { return step }
            if learning, let generation, let id = saved.notes.last,
               let note = try modelContext.fetch(FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.id == id })).first,
               thread.last == "A: " + note.text,
               let match = ConversationMemory.suggestion(
                    ConversationMemory.decode(ThoughtClassificationService.stripCodeFences(data)),
                    source: note.text, note: note) {
                if match.automatic {
                    note.learn(match, generation: generation, captured: note.createdAt)
                    do { try modelContext.save() }
                    catch {
                        note.learnedGeneration = nil
                        note.learnedQuote = nil
                        note.learnedKind = nil
                        note.learnedUntil = nil
                    }
                } else {
                    saved.suggestions[id] = match
                }
            }
            return step
        } catch {
            errorMessage = message(for: error)
            return .failed
        }
    }

    private func payload() throws -> String {
        try PlanningRitualService.payload(
            in: modelContext, openTasks: openTasks(), selection: selection,
            sessionEntries: Set(saved.notes), thread: thread,
            alerts: TaskReminders.shared.pending.merging(TaskReminders.shared.checks) { first, last in
                first > Date() ? first : last
            }
        )
    }

    private func fetchPlanningResponse(learning: Bool) async throws -> Data {
        try refreshRows()
        guard try history(saved.notes) == thread else {
            errorMessage = "Your notes changed. Open your plan again."
            throw PlanIssue.duplicate
        }
        let request = try payload()
        let stamp = try signature(request)
        let ctx = PlanningContext.current(openTaskCount: rows.count)
        let response = try await AIPlanningService.shared.callClaudeRaw(
            brainDump: request, context: ctx,
            systemPrompt: PlanningPromptBuilder.planningRitualPrompt(exchangeCount: exchangeCount, context: ctx)
                + (learning ? ConversationMemory.answerPrompt : "")
        )
        try refreshRows()
        guard !expired, try history(saved.notes) == thread, try signature(payload()) == stamp else {
            throw PlanIssue.duplicate
        }
        return response
    }

    private func parsePlanningResponse(_ data: Data) -> NextStep {
        let cleaned = ThoughtClassificationService.stripCodeFences(data)
        guard let response = try? JSONDecoder().decode(PlanningResponse.self, from: cleaned) else { return .failed }
        let question = response.question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return .failed }
        if let latest = thread.last, latest.hasPrefix("A: ") {
            let previous = hints
            hints.apply(time: response.freeTime, start: response.startWith, deferTask: response.leaveForLater, workTime: response.workTime,
                        answer: String(latest.dropFirst(3)), rows: rows)
            if previous != hints { draft = nil }
        }
        let tasks = thread.isEmpty ? [] : response.tasks ?? []
        if question == PlanningPromptBuilder.planningDoneMarker {
            return .done(tasks: tasks)
        }
        return .question(question, tasks: tasks)
    }

    private func apply(_ step: NextStep) -> Bool {
        switch step {
        case .question(let q, let tasks):
            guard saveTasks(tasks) else { return false }
            currentQuestion = q
            return false
        case .done(let tasks):
            guard saveTasks(tasks) else { return false }
            return true
        case .failed:
            if errorMessage == nil { errorMessage = "I couldn’t get the next question. Try again." }
            fetchFailed = true
            return false
        }
    }

    func submit() {
        guard canAnswer, retryAudio == nil, let question = currentQuestion else { return }
        // An edit in Settings or a sync can invalidate the question while it is visible.
        do {
            try refreshRows()
            if try history(saved.notes) != thread || signature(payload()) != lastSignature {
                revalidate()
                return
            }
        } catch { errorMessage = "I couldn’t check your plan. Your draft is still here."; return }
        let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !closed else { return }
        if currentQuestion == Self.availability, let minutes = DayPlan.budget(text) {
            propose(minutes)
            #if DEBUG
            trace = submittedTrace ?? ConversationHistory.shared.begin("Planning · Time", input: text)
            submittedTrace = nil
            ConversationHistory.shared.finish(trace, notice ?? errorMessage ?? "Local draft")
            #endif
            return
        }
        let entry = JournalEntry(text: text, type: .reflection)
        entry.planningQuestion = question
        modelContext.insert(entry)
        do { try modelContext.save() }
        catch {
            modelContext.delete(entry)
            errorMessage = "Couldn’t save your answer. Please send it again."
            return
        }
        #if DEBUG
        if submittedTrace == nil { submittedTrace = ConversationHistory.shared.begin("Planning · Text", input: text) }
        ConversationHistory.shared.update(submittedTrace) { $0.saved.append("Thoughts · " + text) }
        #endif
        answerGeneration = LearningConsent.current
        saved.notes.append(entry.id)
        answer = ""
        thread.append("Q: \(question)")
        thread.append("A: \(text)")
        currentQuestion = nil
        lastSignature = ""
        checkpoint()
        requestQuestion()
    }

    private func saveTasks(_ tasks: [PlanningTaskExtract]) -> Bool {
        guard !tasks.isEmpty else { return true }
        func key(_ title: String) -> String {
            title.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
        }
        guard let openTasks = try? openTasks() else {
            errorMessage = "Couldn’t check your tasks. Your answer is saved."
            fetchFailed = true
            return false
        }
        var known = Set(openTasks.map { key($0.title) })
        var nextOrder = (openTasks.map(\.sortOrder).max() ?? 0) + 1
        var inserted: [FocusTask] = []
        for task in tasks {
            let title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = key(title)
            guard !normalized.isEmpty, known.insert(normalized).inserted else { continue }
            let focus = FocusTask(title: title, sortOrder: nextOrder)
            focus.estimatedMinutes = max(0, task.estimatedMinutes ?? 0)
            focus.aiCategory = task.category
            focus.isAIGenerated = true
            modelContext.insert(focus)
            inserted.append(focus)
            nextOrder += 1
        }
        do {
            try modelContext.save()
            saved.tasks.append(contentsOf: inserted.map(\.id))
            newTitles = inserted.map(\.title)
            #if DEBUG
            ConversationHistory.shared.update(trace) { $0.saved += inserted.map { "Flow · " + $0.title } }
            #endif
            return true
        } catch {
            for task in inserted { modelContext.delete(task) }
            errorMessage = "Your answer is saved. Couldn’t save tasks to Flow."
            fetchFailed = true
            return false
        }
    }

    private func message(for error: Error) -> String {
        if error is PlanIssue { return "Your list or notes changed. Check them before trying again." }
        return (error as? AIPlanningService.PlanningError)?.errorDescription ?? "I couldn’t get the next question. Try again."
    }

}

struct PlanningTurn: View {
    let plan: PlanningSession
    @AppStorage(LearningConsent.nameKey) private var name = ""
    @State private var expanded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 15) {
                if let notice = plan.notice { Text(notice).font(.subheadline) }
                if plan.storageIssue { Text("I couldn’t save your place on this phone.").font(.footnote) }
                if plan.reviewing {
                    DayPlanReview(plan: plan)
                        #if DEBUG
                        .onAppear {
                            let rows = plan.draft?.selected(in: plan.rows).map(\.title) ?? []
                            ConversationHistory.shared.shown(plan.trace, ["Plan review"] + rows)
                        }
                        #endif
                } else {
                    if plan.thread.isEmpty && !plan.isWorking && !plan.fetchFailed {
                        Text(PlanningContext.current(openTaskCount: 0).greeting + (name.isEmpty ? "" : ", " + name))
                            .foregroundStyle(.secondary)
                    }
                    if let latest = plan.thread.last, latest.hasPrefix("A: ") {
                        SubmittedWords(words: String(latest.dropFirst(3)))
                            .multilineTextAlignment(.leading).id(latest)
                    }
                    if let question = plan.currentQuestion {
                        Text(question).font(AppFonts.display(size: 24))
                            .accessibilityAddTraits(.isHeader)
                            #if DEBUG
                            .onChange(of: question, initial: true) { _, value in
                                ConversationHistory.shared.shown(plan.trace, [value])
                            }
                            #endif
                    }
                    if plan.canReview && plan.hasLocalWork && !plan.expired {
                        if plan.currentQuestion == PlanningSession.availability {
                            DayPlanTimes(plan: plan)
                        } else {
                            Button(plan.reviewTitle) { plan.review() }.frame(minHeight: 44)
                        }
                    }
                }
                if let message = plan.errorMessage {
                    Text(message).font(.subheadline).foregroundStyle(.secondary)
                    if plan.fetchFailed && !plan.reviewing {
                        Button("Try again") { plan.requestQuestion() }.frame(minHeight: 44)
                    } else if let url = plan.retryAudio, !plan.isTranscribing {
                        HStack(spacing: 22) {
                            Button("Retry this recording") { plan.transcribe(url) }
                            Button("Discard recording") { plan.discardAudio() }
                        }.frame(minHeight: 44)
                    }
                }
                if !plan.newTitles.isEmpty && !plan.reviewing {
                    Label("Added to Flow", systemImage: "list.bullet").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(plan.newTitles, id: \.self) { title in Text(title).font(.subheadline) }
                }
                if !plan.thread.isEmpty {
                    DisclosureGroup("Earlier replies", isExpanded: $expanded) {
                        ForEach(Array(plan.thread.enumerated()), id: \.offset) { _, line in
                            Text(String(line.dropFirst(3)))
                                .foregroundStyle(line.hasPrefix("Q:") ? AppColors.textSecondary : AppColors.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 6)
                        }
                    }
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                    .onChange(of: plan.currentQuestion) { _, _ in expanded = false }
                }

            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(26)
        }
        .defaultScrollAnchor(plan.reviewing ? .top : .center)
        .id(plan.reviewing)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }
}
// MARK: - Response Types

private struct PlanningResponse: Decodable {
    let question: String
    let tasks: [PlanningTaskExtract]?
    let freeTime: String?
    let workTime: String?
    let startWith: String?
    let leaveForLater: String?
}

private struct PlanningTaskExtract: Decodable {
    let title: String
    let estimatedMinutes: Int?
    let category: String?
}

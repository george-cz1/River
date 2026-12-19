#if DEBUG
import SwiftUI

/// A manual replay, separate from the Stream request and any import path.
struct RecallReviewView: View {
    private let memory = StreamMemory.shared
    let token: UUID
    let before: Date?
    let excluding: UUID?
    @State private var words: String
    @State private var review: RecallReview?
    @State private var verdict: RecallReview.Verdict?
    @State private var error: String?
    @State private var running = false
    @State private var pending: Task<Void, Never>?
    @State private var attempt = UUID()

    init(token: UUID, words: String = "", before: Date? = nil, excluding: UUID? = nil) {
        self.token = token
        self.before = before
        self.excluding = excluding
        _words = State(initialValue: words)
    }

    var body: some View {
        List {
            if memory.generation != token || memory.storageError {
                Text("Stream memory is unavailable.")
            } else {
                Section {
                    TextField("Try a message", text: $words, axis: .vertical)
                        .lineLimit(2...8)
                        .disabled(running || review != nil)
                    if review == nil {
                        Button("Find possible memories", action: prepare)
                            .disabled(running || words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || words.count > 512)
                    } else {
                        Button("Start again") { reset() }
                    }
                } header: { Text("On this device") } footer: {
                    Text(words.count > 512 ? "Shorten the message to 512 characters." :
                        "This uses saved Stream excerpts only. It won’t change the conversation, memories or tasks.")
                }
                if let review, review.valid(in: memory) {
                    if let verdict { outcome(verdict, review) }
                    if !review.sources.isEmpty {
                        Section {
                            ForEach(review.payload.candidates.indices, id: \.self) { index in
                                let candidate = review.payload.candidates[index]
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(verbatim: "\(candidate.ref) · \(candidate.kind) · \(candidate.daysAgo)d ago" +
                                        (candidate.unresolved ? " · unresolved" : "") +
                                        (review.baseline.contains(review.sources[index]) ? " · current recall" : ""))
                                        .font(.caption).foregroundStyle(.secondary)
                                    Text(verbatim: candidate.words)
                                }
                            }
                        } header: { Text("Possible memories") } footer: {
                            Text(review.payload.competingSubjects ?
                                "Several subjects fit. Luna may ask or leave this unlinked." :
                                "Current recall shows matches from a fresh search without conversation history.")
                        }
                        if verdict == nil && !running {
                            Section {
                                Button("Send to Luna for review") { send(review) }
                            } footer: {
                                Text("One paid AI request sends this message and the listed excerpts with their labels and age. Nothing is sent until you tap.")
                            }
                        }
                    }
                }
                if running {
                    ProgressView(review == nil ? "Looking on this device" : "Checking with Luna")
                    Button("Cancel") { reset() }
                }
                if let error { Text(verbatim: error).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Test memory recall")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: memory.revision) { reset(); words = "" }
        .onDisappear { reset(); words = "" }
        .task(id: review?.expires) {
            guard let expiry = review?.expires, expiry != .distantFuture else { return }
            do { try await Task.sleep(for: .seconds(max(0.05, expiry.timeIntervalSinceNow))) }
            catch { return }
            guard !Task.isCancelled else { return }
            reset()
            error = "An excerpt expired. Run the search again."
        }
    }

    @ViewBuilder private func outcome(_ answer: RecallReview.Verdict, _ review: RecallReview) -> some View {
        Section {
            switch answer {
            case .skip:
                Text(review.sources.isEmpty ? "No candidates. No AI request was needed." : "Leave this unlinked.")
            case .ask(let question):
                Text(verbatim: question)
                Text("No memory selected.").font(.footnote).foregroundStyle(.secondary)
            case .use(let ids):
                ForEach(ids, id: \.self) { id in
                    if let i = review.sources.firstIndex(of: id) {
                        Text(verbatim: review.payload.candidates[i].words)
                    }
                }
            }
        } header: {
            Text(review.sources.isEmpty ? "Local result" : "Luna’s suggestion")
        }
    }

    private func reset() {
        attempt = UUID()
        pending?.cancel()
        pending = nil
        running = false
        error = nil
        verdict = nil
        review = nil
    }

    private func prepare() {
        guard !running else { return }
        reset()
        running = true
        let key = attempt
        pending = Task {
            defer { if key == attempt { running = false; pending = nil } }
            do {
                let value = try await RecallReview.prepare(words, memory: memory, token: token,
                                                           before: before, excluding: excluding)
                guard key == attempt else { return }
                review = value
                if value.sources.isEmpty { verdict = .skip }
            } catch {
                if key == attempt { self.error = "This message isn’t eligible for memory review. Nothing was sent." }
            }
        }
    }

    private func send(_ review: RecallReview) {
        guard !running, verdict == nil else { return }
        running = true
        error = nil
        let key = attempt
        pending = Task {
            defer { if key == attempt { running = false; pending = nil } }
            do {
                let answer = try await review.evaluate(in: memory) { prompt, input in
                    try await ConversationHistory.$current.withValue(nil) {
                        try await AIPlanningService.shared.callClaudeRaw(brainDump: input,
                            context: .current(openTaskCount: 0), systemPrompt: prompt)
                    }
                }
                guard key == attempt else { return }
                verdict = answer
            } catch {
                guard key == attempt else { return }
                self.error = (error as? AIPlanningService.PlanningError)?.errorDescription ??
                    "No usable suggestion came back. Nothing changed."
            }
        }
    }
}
#endif

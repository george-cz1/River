import Foundation
import NaturalLanguage
import Observation

/// Candidate scores are cosine similarities, not probabilities.
/// Never mix vector spaces or keep user embeddings between turns.
actor SemanticRecall {
    struct Match: Sendable, Equatable, Identifiable {
        let id: UUID
        let score: Double
    }
    enum Result: Sendable, Equatable {
        case unavailable
        case noCandidates
        case ranked([Match], compared: Int)
    }

    private var lastModel: (language: NLLanguage, embedding: NLEmbedding)?

    static func cosine(_ a: [Double], _ b: [Double]) -> Double? {
        guard a.count == b.count else { return nil }
        var dot = 0.0, aa = 0.0, bb = 0.0
        for i in a.indices {
            dot += a[i] * b[i]
            aa += a[i] * a[i]
            bb += b[i] * b[i]
        }
        guard aa > 0, bb > 0 else { return nil }
        let value = dot / (aa.squareRoot() * bb.squareRoot())
        return value.isFinite ? min(1, max(-1, value)) : nil
    }

    func compare(_ text: String, entries: [StreamMemory.Entry]) -> (Result, SubjectRecall.Result) {
        let semantic = rank(text, entries: entries)
        return (semantic, SubjectRecall.resolve(text, entries: entries, semantic: semantic))
    }

    func rank(_ query: String, entries: [StreamMemory.Entry]) -> Result {
        guard !entries.isEmpty else { return .noCandidates }
        guard !Task.isCancelled, let language = NLLanguageRecognizer.dominantLanguage(for: query),
              language != .undetermined else { return .unavailable }
        if lastModel?.language != language {
            guard let model = NLEmbedding.sentenceEmbedding(for: language) else { return .unavailable }
            lastModel = (language, model)
        }
        guard let model = lastModel?.embedding, let vector = model.vector(for: query) else { return .unavailable }
        var matches = [Match]()
        for entry in entries {
            guard !Task.isCancelled else { return .unavailable }
            guard NLLanguageRecognizer.dominantLanguage(for: entry.words) == language,
                  let candidate = model.vector(for: entry.words),
                  let score = Self.cosine(vector, candidate) else { continue }
            matches.append(Match(id: entry.id, score: score))
        }
        guard !matches.isEmpty else { return .unavailable }
        // Inspect both nearest neighbours even when weak, to measure false positives.
        return .ranked(Array(matches.sorted { $0.score > $1.score }.prefix(2)), compared: matches.count)
    }
}

@MainActor @Observable
final class RecallComparison {
    struct Snapshot {
        let current: [UUID]
        let semantic: SemanticRecall.Result
        let subjects: SubjectRecall.Result
        let eligible: Int
        let milliseconds: Int
        var outcome: String?
        var selected: [UUID] = []
        // Ephemeral diagnostics contain IDs and signal names, never a second transcript.
        var shortlist: [UUID] = []
        var reasons: [UUID: [String]] = [:]
        var selectorMilliseconds: Int?
        var usedDialogue = false
    }

    #if DEBUG
    private(set) var latest: Snapshot?
    private let engine = SemanticRecall()
    @ObservationIgnored private var pending: Task<Void, Never>?

    func clear() {
        pending?.cancel()
        pending = nil
        latest = nil
    }

    func start(query: String, eligible: [StreamMemory.Entry], current: [UUID]) {
        clear()
        let text = String(query.prefix(512))
        let engine = self.engine
        pending = Task(priority: .utility) { [weak self] in
            guard !Task.isCancelled else { return }
            let start = ContinuousClock.now
            let (result, subjects) = await engine.compare(text, entries: eligible)
            guard !Task.isCancelled else { return }
            let duration = start.duration(to: .now).components
            self?.latest = Snapshot(current: current, semantic: result, subjects: subjects, eligible: eligible.count,
                milliseconds: Int(duration.seconds * 1000 + duration.attoseconds / 1_000_000_000_000_000))
            self?.pending = nil
        }
    }

    func record(_ snapshot: Snapshot, outcome: String, selected: [UUID]) {
        clear()
        latest = snapshot
        latest?.outcome = outcome
        latest?.selected = selected
    }

    func waitForComparison() async { await pending?.value }
    #endif
}

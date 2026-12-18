import Foundation

// MARK: - Result Types

struct ProposedTask: Identifiable, Sendable {
    let id: UUID
    var title: String
    var estimatedMinutes: Int
    var category: TaskCategory
    var rationale: String
    /// True when the task likely contains several distinct steps (used by on-demand breakdown).
    var isMultiStep: Bool = false
    var timingPhrase: String? = nil
}

struct ClassifiedThought: Identifiable, Sendable {
    let id: UUID
    let text: String
    let type: ThoughtType
    let metadata: String?
}

struct ClassificationResult: Sendable {
    let tasks: [ProposedTask]
    let journalEntries: [ClassifiedThought]
    let acknowledged: String?
    let deferredCount: Int
    var work: [TaskWork] = []
    var deferred: [String] = []
    var needsReview = false
    var candidates: [ConversationMemory] = []

    init(tasks: [ProposedTask], journalEntries: [ClassifiedThought], acknowledged: String?, deferredCount: Int = 0) {
        self.tasks = tasks
        self.journalEntries = journalEntries
        self.acknowledged = acknowledged
        self.deferredCount = deferredCount
    }
}

// MARK: - Parser

enum ThoughtClassificationService {
    enum ParseError: Error { case invalidJSON }

    static func parse(data: Data, source: String? = nil) throws -> ClassificationResult {
        let cleaned = stripCodeFences(data)
        let decoded: RawResponse
        do {
            decoded = try JSONDecoder().decode(RawResponse.self, from: cleaned)
        } catch {
            throw ParseError.invalidJSON
        }

        let tasks = (decoded.tasks ?? []).map { raw in
            ProposedTask(
                id: UUID(),
                title: raw.title,
                estimatedMinutes: TaskWork.minutes(raw.estimatedMinutes, phrase: raw.effortPhrase, source: raw.source, message: source),
                category: TaskCategory(rawValue: raw.category ?? "") ?? .admin,
                rationale: raw.rationale ?? "",
                isMultiStep: raw.isMultiStep ?? false,
                timingPhrase: validatedTiming(raw.timingPhrase, in: source)
            )
        }

        let rawThoughts = decoded.thoughts ?? decoded.journal ?? []
        let thoughts = rawThoughts.map { raw in
            ClassifiedThought(
                id: UUID(),
                text: raw.text,
                type: ThoughtType(fromAILabel: raw.type ?? "") ?? .reflection,
                metadata: raw.metadata
            )
        }

        let acknowledged = decoded.acknowledged.flatMap { $0.isEmpty ? nil : $0 }
        var result = ClassificationResult(
            tasks: tasks,
            journalEntries: thoughts,
            acknowledged: acknowledged,
            deferredCount: decoded.deferred?.count ?? 0
        )
        result.work = (decoded.tasks ?? []).map { raw in
            // Be conservative even if the model forgot to identify a spoken duration.
            let hasDuration = (raw.source ?? source ?? "").lowercased().firstMatch(
                of: #/\b(minutes?|mins?|hours?|hrs?)\b/#) != nil
            return TaskWork(after: raw.after, waitingFor: raw.waitingFor,
                            modelEstimate: raw.effortPhrase == nil && !hasDuration)
        }
        result.needsReview = decoded.needsReview == true
        result.candidates = ConversationMemory.decode(cleaned)
        result.deferred = decoded.deferred ?? []
        return result
    }

    private static func validatedTiming(_ phrase: String?, in source: String?) -> String? {
        guard let source, let phrase = phrase?.trimmingCharacters(in: .whitespacesAndNewlines),
              (2...96).contains(phrase.count),
              let match = source.range(of: phrase, options: .caseInsensitive) else { return nil }
        return String(source[match])
    }

    /// Removes ```json ... ``` fences and any prose outside the outermost braces.
    static func stripCodeFences(_ data: Data) -> Data {
        guard var text = String(data: data, encoding: .utf8) else { return data }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewline)...])
            }
            if let closing = text.range(of: "```", options: .backwards) {
                text = String(text[..<closing.lowerBound])
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open <= close {
            text = String(text[open...close])
        }
        return Data(text.utf8)
    }

    // MARK: Raw decoding

    private struct RawResponse: Decodable {
        struct RawTask: Decodable {
            let title: String
            let estimatedMinutes: Int?
            let source: String?
            let effortPhrase: String?
            let after: [String]?
            let waitingFor: String?

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                title = try c.decode(String.self, forKey: .title)
                estimatedMinutes = try? c.decode(Int.self, forKey: .estimatedMinutes)
                source = try? c.decode(String.self, forKey: .source)
                effortPhrase = try? c.decode(String.self, forKey: .effortPhrase)
                after = try? c.decode([String].self, forKey: .after)
                waitingFor = try? c.decode(String.self, forKey: .waitingFor)
                category = try? c.decode(String.self, forKey: .category)
                rationale = try? c.decode(String.self, forKey: .rationale)
                isMultiStep = try? c.decode(Bool.self, forKey: .isMultiStep)
                timingPhrase = try? c.decode(String.self, forKey: .timingPhrase)
            }

            enum CodingKeys: String, CodingKey {
                case title, estimatedMinutes, source, effortPhrase, after, waitingFor, category, rationale, isMultiStep, timingPhrase
            }
            let category: String?
            let rationale: String?
            let isMultiStep: Bool?
            let timingPhrase: String?
        }
        struct RawThought: Decodable {
            let text: String
            let type: String?
            let metadata: String?

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                text = try c.decode(String.self, forKey: .text)
                type = try c.decodeIfPresent(String.self, forKey: .type)
                // Metadata may arrive as a string or as a JSON object (e.g. {"date": "..."}).
                if let s = try? c.decodeIfPresent(String.self, forKey: .metadata) {
                    metadata = s
                } else if let obj = try? c.decodeIfPresent([String: String].self, forKey: .metadata),
                          let d = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) {
                    metadata = String(data: d, encoding: .utf8)
                } else {
                    metadata = nil
                }
            }
            private enum CodingKeys: String, CodingKey { case text, type, metadata }
        }
        let tasks: [RawTask]?
        let thoughts: [RawThought]?
        let journal: [RawThought]?
        let deferred: [String]?
        let needsReview: Bool?
        let acknowledged: String?
    }
}

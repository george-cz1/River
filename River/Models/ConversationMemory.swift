import Foundation

/// A device's consent is a generation, not just a flag. A queued recording from a
/// previous generation must never be mined after turning learning back on.
enum LearningConsent {
    static let key = "river.learning.generation"
    static let profileKey = "river.planning.profile"
    static let nameKey = "river.profile.preferredName"
    static let declined = "off"

    static var current: String? {
        let value = UserDefaults.standard.string(forKey: key) ?? ""
        return UUID(uuidString: value) == nil ? nil : value
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: nameKey)
        UserDefaults.standard.removeObject(forKey: profileKey)
    }
}

/// Only user words can be evidence. A proposal cannot create a task, schedule an
/// alert or promote itself into confirmed memory.
struct ConversationMemory: Decodable, Sendable {
    let kind: String
    let evidence: String
    let subject: String

    private struct Envelope: Decodable {
        let memoryVersion: Int
        let candidates: [ConversationMemory]
    }

    static func decode(_ data: Data) -> [Self] {
        guard let response = try? JSONDecoder().decode(Envelope.self, from: data),
              response.memoryVersion == 1, response.candidates.count <= 3 else { return [] }
        return response.candidates
    }

    static let instructions = """

    Add top-level "memoryVersion":1 and "candidates":[] to the same JSON.
    Propose up to three current, explicit self-statements about work, preferences, projects,
    regular activities or intentions. Each item is {"subject":"self","kind":"Role"|"Preference"|"Project"|"Routine"|"Intention","evidence":"exact complete first-person sentence"}.
    Use Routine for stated recurring activities, including sleep and work hours. Use Preference
    for preferred focus times and Intention for desired changes. Keep weekday and weekend
    statements separate. A trial or one-off event is never a routine.
    Exclude sensitive or private details, third parties, quotations, negatives, past,
    conditional, temporary, hypothetical or uncertain claims. Never infer identity.
    """

    static var capturePrompt: String {
        instructions + "\nSkip these fields for edit, review or plan. Only message is evidence. For a newly stated regular schedule or work preference, return each supporting sentence verbatim as a separate reflection in thoughts. Never file a question or a passing exception. Do not extract vague intentions like testing something to see if it works. Never duplicate tasks."
    }
    static var answerPrompt: String {
        instructions + "\nUse only the newest A: answer as evidence, never questions, context or earlier turns."
    }

    static func normalized(_ value: String) -> String {
        value.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".! "))
    }

    // Keep broad free-form claims out of automatic retrieval. Exact, familiar
    // statements have a short lifetime. Other supported details need a tap.
    private static func automatic(_ text: String, kind: MemoryKind) -> Bool {
        switch kind {
        case .role:
            return text.wholeMatch(of: #/i(?:'m| am) (?:a |an )?(?:startup |product |software |independent |graphic |freelance )?(?:founder|co-founder|developer|engineer|manager|designer|consultant|student|teacher|writer|entrepreneur|freelancer)/#) != nil
        case .preference, .routine:
            guard let rhythm = DailyRhythm.read(text) else { return false }
            return rhythm.preference == (kind == .preference)
        default: return false
        }
    }

    struct Suggestion {
        let kind: MemoryKind
        let quote: String
        let automatic: Bool
    }

    static func suggestion(_ candidates: [Self], source: String, note: JournalEntry) -> Suggestion? {
        // Only a complete, supported sentence may bypass a missing model label.
        if let rhythm = DailyRhythm.read(note.text),
           let verified = Self(kind: rhythm.preference ? "Preference" : "Routine",
                               evidence: note.text, subject: "self").validate(source: source, note: note) {
            return verified
        }
        return candidates.compactMap { $0.validate(source: source, note: note) }.first
    }

    func validate(source: String, note: JournalEntry) -> Suggestion? {
        guard note.useForPlanning == nil, note.userOverriddenType == nil,
              [.idea, .reflection, .decision].contains(note.resolvedType),
              let proposal = validatedStatement(in: source),
              note.text.range(of: proposal.quote.trimmingCharacters(in: CharacterSet(charactersIn: ".!")),
                              options: [.caseInsensitive]) != nil else { return nil }
        // A mixed planning answer can only supply a narrow automatic match.
        let whole = Self.normalized(note.text) == Self.normalized(proposal.quote)
        guard whole || (note.planningQuestion != nil && proposal.automatic) else { return nil }
        return proposal
    }

    // Evidence is a property of the utterance. A Journal row is only needed
    // when deciding whether a specific note can be used for planning.
    func validatedStatement(in source: String) -> Suggestion? {
        let input = Self.normalized(source)
        guard subject == "self", let kind = MemoryKind(rawValue: kind), kind != .context,
              (4...180).contains(evidence.count),
              !source.contains("“"), !source.contains("\""),
              input.firstMatch(of: #/\b(?:(?:don't|do not|never) (?:remember|save|store|learn)|forget (?:this|that|about)|keep (?:it|this|that) private)\b/#) == nil else { return nil }
        let quote = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = Self.normalized(quote)
        guard DailyRhythm.read(text) != nil || text.hasPrefix("i ") || text.hasPrefix("i'm ") || text.hasPrefix("i'd "),
              text.wholeMatch(of: #/[^.!?\n]+/#) != nil,
              text.firstMatch(of: #/\b(?:not|never|no|don't|can't|won't|was|used to|if|maybe|might|today|tomorrow|yesterday|this week|this month|this morning|this evening|sometimes|only|except|but)\b/#) == nil,
              source.components(separatedBy: CharacterSet(charactersIn: ".!\n")).contains(where: { Self.normalized($0) == text }) else { return nil }
        if kind == .routine || kind == .preference {
            guard text.firstMatch(of: #/\b(?:want|hope|plan|wish|trying|starting|experiment|intend|would like|should|aim|will)\b/#) == nil else { return nil }
        }
        return Suggestion(kind: kind, quote: quote, automatic: Self.automatic(text, kind: kind))
    }

    static func excerpts(_ data: Data, source: String) -> [(kind: String, words: String)] {
        decode(data).compactMap { item in
            guard let fact = item.validatedStatement(in: source),
                  source.contains(fact.quote) else { return nil }
            switch fact.kind {
            case .intention: return ("goal", fact.quote)
            case .project, .role, .routine, .preference: return (fact.kind.rawValue.lowercased(), fact.quote)
            case .context: return nil
            }
        }
    }
}

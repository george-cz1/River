import Foundation
import SwiftData
import CryptoKit
import NaturalLanguage

/// Presentation categories don't change the classifier schema or create tasks.
enum ThoughtCategory: String, CaseIterable, Sendable, Identifiable {
    case idea, decision, worry, bug, design, reflection, gratitude, venting, reminder, task
    var id: Self { self }
    var title: String {
        switch self {
        case .design: "Design feedback"
        case .bug: "Bug"
        default: rawValue.capitalized
        }
    }
    var plural: String {
        switch self {
        case .worry: "Worries"
        case .design, .gratitude, .venting: title
        default: title + "s"
        }
    }
    static func inferred(_ base: String, words: String) -> Self {
        let original = Self(rawValue: base) ?? .reflection
        guard original == .reflection || original == .idea else { return original }
        let s = words.lowercased().replacingOccurrences(of: "’", with: "'")
        if s.firstMatch(of: #/\b(bugs?|glitch(es)?|crash(es|ed|ing)?|freez(es|ing)|froze|frozen|stopped working|doesn't (load|open|respond|work)|not working|error message|broken link)\b/#) != nil { return .bug }
        if s.firstMatch(of: #/\b(user interface|ui|ux|layout|typography|typeface|font size|whitespace|spacing|contrast|button size)\b/#) != nil { return .design }
        return original
    }
}

/// All extraction is local. Inputs are immutable snapshots, never live SwiftData models.
struct ThoughtIndex: Sendable {
    struct Source: Equatable, Sendable {
        let id: UUID
        let text: String
        let type: String
        let parent: UUID?
        let manual: [String]?
        let category: String?
        let overridden: Bool
    }
    struct Placement: Sendable {
        let subjects: [String]
        let kind: ThoughtCategory
        let quiet: Bool
        var reason: String? = nil
    }
    var placements: [UUID: Placement] = [:]
    static let loose = "Other thoughts"

    static func key(_ label: String) -> String {
        label.folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    static func quiet(_ text: String, kind: ThoughtCategory) -> Bool {
        kind == .worry || kind == .venting ||
        text.lowercased().firstMatch(of: #/\b(private|confidential|secret|just for me|off the record|password|diagnosis|medication|salary|bank account|therapist)\b/#) != nil
    }
}

actor ThoughtOrganizer {
    private struct Terms {
        var names = [String: String]()
        var nouns = [String: String]()
    }
    private let tagger = NLTagger(tagSchemes: [.nameTypeOrLexicalClass])
    private var cache = [UUID: (String, Terms)]()
    private let ignored = Set("""
    today tomorrow yesterday month year day minute week night time morning afternoon evening idea thought thing stuff
    one something everything anything anyone someone way bit lot kind part need work people person place end start
    plan question note problem issue bug app project task name home example point action date thing moment
    another because before without should would could through nothing already someone something actually working doing again stopped started
    the and but when what how where why can will was were with this that for from should let try just please really
    monday tuesday wednesday thursday friday saturday sunday yes okay thanks please
    """.split(whereSeparator: \.isWhitespace).map(String.init))

    private func extract(_ text: String) -> Terms {
        tagger.string = text
        defer { tagger.string = nil }
        var result = Terms()
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameTypeOrLexicalClass,
                             options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, range in
            let raw = String(text[range])
            let value = ThoughtIndex.key(raw)
            guard (3...42).contains(raw.count), raw.contains(where: \.isLetter), !ignored.contains(value) else { return true }
            let proper = tag == .personalName || tag == .organizationName || tag == .placeName
            let noun = tag == .noun || (tag == .verb && value.hasSuffix("ing"))
            let previous = text[..<range.lowerBound].last(where: { !$0.isWhitespace })
            let midSentence = previous.map { !".!?。！？".contains($0) } ?? false
            if proper || (noun && midSentence && raw.first?.isUppercase == true) {
                result.names[value] = raw
            }
            if noun || proper { result.nouns[value] = raw.prefix(1).uppercased() + raw.dropFirst() }
            return true
        }
        // Lexical assets vary by device and language. Retain visible name cues
        // and long, repeated terms even if the tagger returns no noun labels.
        for match in text.matches(of: #/\b\p{L}{3,42}\b/#) {
            let word = String(match.output)
            let key = ThoughtIndex.key(word)
            guard !ignored.contains(key) else { continue }
            let preceding = text[..<match.range.lowerBound].last { !$0.isWhitespace }
            if word.first?.isUppercase == true, word.dropFirst().contains(where: \.isLowercase),
               let preceding, !".!?。！？".contains(preceding) {
                result.names[key] = word
                result.nouns[key] = word
            } else if word.count >= 7 && !key.hasSuffix("ing") && !key.hasSuffix("ed") {
                result.nouns[key] = word.prefix(1).uppercased() + word.dropFirst()
            }
        }
        return result
    }

    // A bare action, failure or date is poor evidence of project identity.
    private let generic: Set<String> = [
        "screen", "button", "design", "feature", "meeting", "message", "version",
        "launch", "release", "report", "testing", "problem", "error", "crash",
        "broken", "freeze", "freezing", "froze", "fix", "client", "deadline", "website",
        "budget", "proposal", "working", "feedback", "page", "file", "document",
        "another", "getting", "happening", "building", "update", "stopped", "recording"
    ]

    private func clues(_ terms: Terms) -> Set<String> {
        Set(terms.nouns.keys.flatMap { StreamMemory.subjectTerms($0) })
            .subtracting(generic).subtracting(ignored)
    }

    func organize(_ notes: [ThoughtIndex.Source], projects: [StreamMemory.Entry] = [],
                  now: Date = .now) throws -> ThoughtIndex {
        var terms = [UUID: Terms]()
        var names = [String: String]()
        var counts = [String: Int]()
        var owners = [String: Set<String>]()
        var output = ThoughtIndex()
        var kinds = [UUID: ThoughtCategory]()
        for note in notes {
            try Task.checkCancellation()
            let kind = note.category.flatMap(ThoughtCategory.init) ?? (note.overridden ?
                ThoughtCategory(rawValue: note.type) ?? .reflection : nil) ?? .inferred(note.type, words: note.text)
            kinds[note.id] = kind
            guard !ThoughtIndex.quiet(note.text, kind: kind) else { continue }
            let text = String(note.text.prefix(850))
            let info: Terms
            if let existing = cache[note.id], existing.0 == text { info = existing.1 }
            else { info = extract(text); cache[note.id] = (text, info) }
            terms[note.id] = info
            if note.manual == nil {
                for (key, name) in info.names { names[key] = name }
            }
            for key in info.nouns.keys { counts[key, default: 0] += 1 }
        }
        cache = cache.filter { terms[$0.key] != nil }
        // Only a direct mention can teach a connection. Corrections stay specific.
        // Inferred placements never teach a second hop.
        var display = names
        var local = [String: Set<String>]()
        for note in notes {
            guard let info = terms[note.id], StreamMemory.permitsMemory(note.text) else { continue }
            guard note.manual == nil else { continue }
            let references = Set(info.nouns.keys.filter { names[$0] != nil })
            guard !references.isEmpty else { continue }
            for key in clues(info) where names[key] == nil {
                owners[key, default: []].formUnion(references)
                local[key, default: []].formUnion(references)
            }
        }
        // Unselected projects may veto a collision, but never supply a label.
        var selected = [UUID: [String: Set<String>]]()
        var paraphrases = [UUID: String]()
        for project in projects where project.kind == .project && project.date <= now &&
            project.expires > now && StreamMemory.permitsMemory(project.words) {
            try Task.checkCancellation()
            let info = extract(project.words)
            let references = Set(info.names.keys)
            guard !references.isEmpty else { continue }
            for (key, name) in info.names where display[key] == nil { display[key] = name }
            let tokens = StreamMemory.subjectTerms(project.words)
            for key in clues(info) where !references.contains(key) {
                owners[key, default: []].formUnion(references)
                guard references.count == 1 else { continue }
                for id in project.thoughtReferences ?? [] where terms[id] != nil {
                    selected[id, default: [:]][key, default: []].formUnion(references)
                    if let offset = project.paraphrases?[id], tokens.indices.contains(offset), tokens[offset] == key {
                        paraphrases[id] = key
                    }
                }
            }
        }
        // Resolve roots before continuations. An explicit correction always wins.
        for note in notes.reversed() {
            try Task.checkCancellation()
            let kind = kinds[note.id] ?? .reflection
            let quiet = ThoughtIndex.quiet(note.text, kind: kind)
            var labels = [String]()
            var reason: String?
            if let manual = note.manual { labels = manual }
            else if let parent = note.parent, let original = output.placements[parent], !original.subjects.isEmpty {
                labels = original.subjects
            } else if let info = terms[note.id] {
                func priority(_ a: String, _ b: String) -> Bool {
                    let l = counts[a, default: 0], r = counts[b, default: 0]
                    return l == r ? a < b : l > r
                }
                let keys = info.nouns.keys.sorted(by: priority)
                let explicit = keys.filter { names[$0] != nil && (counts[$0, default: 0] > 1 || info.names[$0] != nil) }
                var evidence = clues(info).filter { local[$0] != nil || selected[note.id]?[$0] != nil }
                if let clue = paraphrases[note.id] { evidence.insert(clue) }
                let inferred = Set(evidence.flatMap { Array(owners[$0] ?? []) })
                if !explicit.isEmpty { labels = explicit.prefix(2).compactMap { names[$0] } }
                else if inferred.count == 1, let key = inferred.first, let name = display[key],
                        StreamMemory.permitsMemory(note.text),
                        let clue = evidence.sorted().first(where: {
                            local[$0]?.contains(key) == true || selected[note.id]?[$0]?.contains(key) == true
                        }) {
                    labels = [name]
                    if paraphrases[note.id] == clue {
                        reason = "This sounds related to “\(clue)” in your earlier conversation about \(name)."
                    } else {
                        reason = local[clue]?.contains(key) == true
                        ? "Another thought connects “\(clue)” with \(name)."
                        : "You mentioned “\(clue)” while talking about \(name) in Stream."
                    }
                }
                else if inferred.isEmpty, let key = keys.first(where: { counts[$0, default: 0] > 1 }), let label = info.nouns[key] {
                    labels = [label]
                }
            }
            output.placements[note.id] = .init(subjects: labels, kind: kind, quiet: quiet, reason: reason)
        }
        return output
    }
}

/// Explicit links carry a subject, never a copy of the thought. A correction or
/// removal is reflected on the next read. Inferred names remain local suggestions.
struct SharedSubjects {
    private let sources: [UUID: JournalEntry]

    init(_ entries: [JournalEntry]) {
        sources = Dictionary(grouping: entries, by: \.id).compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    static func load(_ tasks: [FocusTask], in context: ModelContext) throws -> Self {
        let ids = Array(Set(tasks.compactMap(\.sourceThoughtID)))
        guard !ids.isEmpty else { return Self([]) }
        let query = FetchDescriptor<JournalEntry>(predicate: #Predicate { ids.contains($0.id) })
        return Self(try context.fetch(query))
    }

    static func visible(_ note: JournalEntry) -> [String] {
        let kind = note.thoughtCategory.flatMap(ThoughtCategory.init) ??
            ThoughtCategory(rawValue: note.resolvedType.rawValue) ?? .reflection
        guard !ThoughtIndex.quiet(note.text, kind: kind) else { return [] }
        return (note.thoughtSubjects ?? []).filter { !$0.isEmpty && $0 != ThoughtIndex.loose }
    }

    // Explicit continuation displays exactly what will accompany the excerpt.
    // Only a digest is queued. A later edit must never silently expand a retry.
    static func continuation(_ note: JournalEntry) -> String? {
        guard note.useForPlanning != false, StreamMemory.permitsMemory(note.text) else { return nil }
        let value = visible(note).filter { $0.count <= 60 && StreamMemory.permitsMemory($0) }
            .prefix(2).joined(separator: " · ")
        return value.isEmpty ? nil : value
    }

    static func fingerprint(_ note: JournalEntry) -> Data? {
        continuation(note).map { Data(SHA256.hash(data: Data($0.utf8))) }
    }

    static func approvedSubject(_ note: JournalEntry, fingerprint approved: Data?) -> String? {
        guard let approved, approved == fingerprint(note) else { return nil }
        return continuation(note)
    }

    enum Purpose { case stream, planning }

    // An automatic lookup can use a label only when the person actually used it
    // in this turn. No journal text or unmentioned labels enter a request.
    func match(_ task: FocusTask, message: String, purpose: Purpose, at date: Date) -> String? {
        guard !task.isCompleted, task.excludedFromPlanning != true,
              let id = task.sourceThoughtID, let note = sources[id],
              note.useForPlanning != false, note.createdAt <= date,
              StreamMemory.permitsMemory(message), StreamMemory.permitsMemory(note.text),
              StreamMemory.permitsMemory(task.title) else { return nil }
        if purpose == .planning && !(note.useForPlanning == true && note.planningEligible(at: date)) { return nil }
        let words = ThoughtIndex.key(message)
        for label in Self.visible(note) where (3...60).contains(label.count) && StreamMemory.permitsMemory(label) {
            let key = ThoughtIndex.key(label)
            guard key.filter({ $0.isLetter || $0.isNumber }).count >= 3 else { continue }
            let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: key) + "(?![\\p{L}\\p{N}])"
            if words.range(of: pattern, options: .regularExpression) != nil { return key }
        }
        return nil
    }

    // A shared capture is weak evidence, useful only for browsing when
    // there is exactly one thought. It never authorizes context retrieval.
    static func linked(_ tasks: [FocusTask], to notes: [JournalEntry], among entries: [JournalEntry]) -> [FocusTask] {
        let ids = Set(notes.map(\.id))
        let captures = Dictionary(grouping: entries, by: \.streamCaptureID)
        return tasks.filter { task in
            if let source = task.sourceThoughtID { return ids.contains(source) }
            guard let capture = task.streamCaptureID, let group = captures[capture], group.count == 1,
                  let note = group.first else { return false }
            return ids.contains(note.id)
        }
    }
}

import Foundation
import CryptoKit
import Observation

/// Stream permission is independent of planning permissions. Only bounded excerpts
/// are kept, with River's words in a separate field. No audio or transcript archive.
@MainActor @Observable
final class StreamMemory {
    static let shared = StreamMemory()
    #if DEBUG
    let comparison = RecallComparison()

    func compareRecall(_ message: String, token: UUID?, excluding: Set<UUID>, current: [UUID], now: Date) {
        guard let token, token == generation, !storageError, Self.permitsMemory(message) else {
            comparison.clear()
            return
        }
        let eligible = activeEntries(at: now).filter { $0.date <= now && $0.expires > now && !excluding.contains($0.id) }
        comparison.start(query: message, eligible: eligible, current: current)
    }
    #endif
    private static let key = "river.stream.memory.generation"
    private static let lastMessageKey = "river.stream.memory.lastMessage"
    private let defaults: UserDefaults
    private let file: URL
    private(set) var generation: UUID?
    private var temporary: [Entry] = []
    private(set) var approved: [Entry] = []
    var entries: [Entry] { activeEntries(at: .now) }

    func activeEntries(at now: Date) -> [Entry] {
        guard generation != nil else { return [] }
        let all = temporary + approved
        let baseIDs = Set(all.filter { $0.overrides == nil && $0.expires > now }.map(\.id))
        let valid = all.filter { item in
            guard let id = item.overrides else { return true }
            return item.date <= now && now < item.expires && baseIDs.contains(id)
        }
        let hidden = Set(valid.compactMap(\.overrides))
        return valid.filter { !hidden.contains($0.id) }
    }
    var approvedFacts: [Introduction.Fact] {
        approved.map { .init(kind: $0.kind.rawValue, text: $0.words) }
    }
    private(set) var storageError = false
    private(set) var revision = UUID()

    enum Kind: String, Codable, CaseIterable {
        case role, preference, routine, project, idea, decision, goal, discussion
    }

    struct Entry: Codable, Identifiable, Equatable {
        let id: UUID
        let date: Date
        let kind: Kind
        var words: String
        var question: String?
        // Local references only. They expire and disappear with the original excerpt.
        var thoughtReferences: [UUID]?
        // Offset into this excerpt's own tokens, never user text or a generated name.
        var paraphrases: [UUID: Int]?
        var fromProfile: Bool?
        var overrides: UUID?
        var until: Date?
        // Additional excerpts from one turn have independent editable IDs.
        var captureID: UUID?
        var expires: Date { until ?? (fromProfile == true ? .distantFuture : date.addingTimeInterval(30 * 86400)) }
    }

    // Store only offsets and tags next to the editable profile. A torn write, reset
    // or an older client changing the text invalidates the entire index.
    private static let indexKey = "river.planning.profile.index.v1"
    private struct ProfileIndex: Codable {
        struct Tag: Codable {
            let id: UUID
            let date: Date
            let kind: Kind
            let range: NSRange
            let references: [UUID]?
            let paraphrases: [UUID: Int]?
        }
        let fingerprint: Data
        let tags: [Tag]
    }

    private func loadProfile() {
        guard let text = defaults.string(forKey: Introduction.profileKey),
              let data = defaults.data(forKey: Self.indexKey),
              let index = try? JSONDecoder().decode(ProfileIndex.self, from: data),
              index.fingerprint == Data(SHA256.hash(data: Data(text.utf8))) else { return }
        approved = index.tags.compactMap { tag in
            guard let range = Range(tag.range, in: text) else { return nil }
            let words = String(text[range])
            guard Self.permitsMemory(words) else { return nil }
            return Entry(id: tag.id, date: tag.date, kind: tag.kind, words: words,
                         thoughtReferences: tag.references, paraphrases: tag.paraphrases, fromProfile: true)
        }
    }

    private func indexProfile(_ text: String, items: [Entry]) {
        let index = ProfileIndex(fingerprint: Data(SHA256.hash(data: Data(text.utf8))),
            tags: items.compactMap { entry in
                guard let range = text.range(of: entry.words) else { return nil }
                return .init(id: entry.id, date: entry.date, kind: entry.kind,
                             range: NSRange(range, in: text), references: entry.thoughtReferences,
                             paraphrases: entry.paraphrases)
            })
        if items.isEmpty { defaults.removeObject(forKey: Self.indexKey) }
        else { defaults.set(try? JSONEncoder().encode(index), forKey: Self.indexKey) }
        approved = items
        revision = UUID()
        #if DEBUG
        comparison.clear()
        #endif
    }

    func saveProfile(_ text: String, facts: [Introduction.Fact], now: Date = .now) {
        guard text.count <= Introduction.profileLimit else { return }
        invalidateDialogue()
        var seen = Set<String>()
        var items = [Entry]()
        for fact in facts where fact.appears(in: text) && Self.permitsMemory(fact.text) {
            guard let kind = Kind(rawValue: fact.kind), seen.insert(fact.text).inserted else { continue }
            let old = approved.first { $0.kind == kind && $0.words == fact.text }
            items.append(old ?? Entry(id: UUID(), date: now, kind: kind, words: fact.text, fromProfile: true))
        }
        if text.isEmpty { defaults.removeObject(forKey: Introduction.profileKey) }
        else { defaults.set(text, forKey: Introduction.profileKey) }
        indexProfile(text, items: items)
        if generation != nil && !storageError {
            let keys = Set(items.map { DailyRhythm.normalized($0.words) })
            let keep = temporary.filter { item in
                !keys.contains(DailyRhythm.normalized(item.words)) &&
                    !items.contains { Self.rhythm($0) != nil && Self.rhythm($0) == Self.rhythm(item) }
            }
            if keep != temporary { write(keep) }
            prune(now: now)
        }
    }

    // Preserve all approved prose (including edits and older untagged profiles)
    // while giving planning the same distinctions as recall, without sending it twice.
    var planningProfile: String? { profile(at: .now, tagged: true) }

    // A selected fact is already present verbatim in memories. When a project is
    // resolved, keep competing projects out of the background profile for this turn.
    func streamProfile(selected: Set<UUID>, at now: Date) -> String {
        guard generation != nil, !storageError else { return "" }
        let scoped = activeEntries(at: now).contains {
            $0.kind == .project && $0.expires > now && selected.contains($0.id)
        }
        let omit = Set(approved.filter { selected.contains($0.id) || (scoped && $0.kind == .project) }.map(\.id))
        return profile(at: now, omitting: omit.union(selected)) ?? ""
    }

    func profile(at now: Date, tagged: Bool = false, omitting: Set<UUID> = []) -> String? {
        var text = defaults.string(forKey: Introduction.profileKey) ?? ""
        guard generation != nil else { return text.isEmpty ? nil : text }
        let exceptions = activeEntries(at: now).filter { $0.overrides != nil }
        for entry in approved {
            guard let range = text.range(of: entry.words) else { continue }
            if omitting.contains(entry.id) || exceptions.contains(where: { $0.overrides == entry.id }) {
                text.removeSubrange(range)
            } else if tagged {
                text.insert(contentsOf: "[\(entry.kind.rawValue)] ", at: range.lowerBound)
            }
        }
        for item in exceptions.prefix(6) where !omitting.contains(item.id) {
            text += " [Temporary until \(item.expires.formatted(date: .abbreviated, time: .shortened))] " + item.words
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    func suspendedUntil(at now: Date) -> [String: Date] {
        var result: [String: Date] = [:]
        let all = approved + temporary
        for entry in activeEntries(at: now) {
            guard let id = entry.overrides, let base = all.first(where: { $0.id == id }) else { continue }
            result[DailyRhythm.normalized(base.words)] = entry.expires
        }
        return result
    }

    // Only an established, parseable routine with a stated time can affect availability.
    func scheduleRoutines(excluding existing: [String], includingSuspended: Bool = false) -> [String] {
        guard generation != nil else { return [] }
        let known = Set(existing.compactMap { DailyRhythm.read($0)?.activity })
        let source = includingSuspended ? approved : entries.filter { $0.fromProfile == true }
        return source.compactMap { item in
            guard item.kind == .routine, let pattern = DailyRhythm.read(item.words),
                  !known.contains(pattern.activity), DailyRhythm.minute(in: item.words) != nil else { return nil }
            return item.words
        }
    }

    private struct Archive: Codable {
        let generation: UUID
        let entries: [Entry]
    }

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "StreamMemory", directoryHint: .isDirectory),
         defaults: UserDefaults = .standard, now: Date = .now) {
        self.defaults = defaults
        file = directory.appendingPathComponent("threads.json")
        generation = defaults.string(forKey: Self.key).flatMap(UUID.init(uuidString:))
        loadProfile()
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            guard let generation else { try FileManager.default.removeItem(at: file); return }
            let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: file))
            guard archive.generation == generation else { try FileManager.default.removeItem(at: file); return }
            temporary = archive.entries.filter { $0.fromProfile != true }
            prune(now: now)
        } catch { storageError = true }
    }

    func enable() {
        guard generation == nil else { return }
        let token = UUID()
        defaults.set(token.uuidString, forKey: Self.key)
        generation = token
        revision = UUID()
        storageError = false
    }

    // Keep one timestamp for opted-in Stream messages, never an activity log.
    func lastMessage(before date: Date) -> Date? {
        guard generation != nil, !storageError,
              let last = defaults.object(forKey: Self.lastMessageKey) as? Date,
              (0..<(30 * 86400)).contains(date.timeIntervalSince(last)) else { return nil }
        return last
    }

    func recordMessage(at date: Date) {
        guard generation != nil, !storageError else { return }
        defaults.set(date, forKey: Self.lastMessageKey)
    }

    func disable() {
        invalidateDialogue()
        #if DEBUG
        comparison.clear()
        #endif
        defaults.removeObject(forKey: Self.lastMessageKey)
        StreamOpening.reset(defaults)
        generation = nil
        defaults.removeObject(forKey: Self.key)
        temporary = []
        if !approved.isEmpty {
            for i in approved.indices {
                approved[i].thoughtReferences = nil
                approved[i].paraphrases = nil
            }
            indexProfile(defaults.string(forKey: Introduction.profileKey) ?? "", items: approved)
        }
        revision = UUID()
        storageError = false
        if FileManager.default.fileExists(atPath: file.path) {
            do { try FileManager.default.removeItem(at: file) }
            catch { storageError = true }
        }
    }

    @discardableResult private func write(_ list: [Entry]) -> Bool {
        guard let generation else { return false }
        do {
            var directory = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try directory.setResourceValues(attributes)
            let data = try JSONEncoder().encode(Archive(generation: generation, entries: list))
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            temporary = list
            storageError = false
            revision = UUID()
            return true
        } catch { storageError = true; return false }
    }

    func prune(now: Date = .now) {
        if lastMessage(before: now) == nil && !storageError {
            defaults.removeObject(forKey: Self.lastMessageKey)
        }
        let ids = Set((temporary + approved).filter { $0.expires > now && $0.overrides == nil }.map(\.id))
        let valid = temporary.filter { $0.expires > now && ($0.overrides.map(ids.contains) ?? true) }
        if valid.count != temporary.count { write(valid) }
    }

    @discardableResult func forget(_ id: UUID) -> Bool {
        #if DEBUG
        comparison.clear()
        #endif
        guard !approved.contains(where: { $0.id == id }) else { return false }
        guard temporary.contains(where: { $0.id == id }) else { return true }
        guard write(temporary.filter { $0.id != id && $0.overrides != id }) else { return false }
        invalidateDialogue()
        return true
    }

    @discardableResult func forgetCapture(_ id: UUID) -> Bool {
        let ids = Set(temporary.filter { $0.id == id || $0.captureID == id }.map(\.id))
        guard !ids.isEmpty else { return true }
        #if DEBUG
        comparison.clear()
        #endif
        guard write(temporary.filter { !ids.contains($0.id) && $0.overrides.map(ids.contains) != true }) else { return false }
        invalidateDialogue()
        return true
    }

    func edit(_ id: UUID, words: String) -> Bool {
        #if DEBUG
        comparison.clear()
        #endif
        var next = temporary
        let value = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = next.firstIndex(where: { $0.id == id }), (1...320).contains(value.count) else { return false }
        guard next[index].overrides == nil, Self.permitsMemory(value) else { return false }
        next[index].words = value
        next[index].question = nil
        next[index].thoughtReferences = nil
        next[index].paraphrases = nil
        guard write(next.filter { $0.overrides != id }) else { return false }
        invalidateDialogue()
        return true
    }

    var dialogueVersion: String { defaults.string(forKey: "river.dialogue.version") ?? "" }
    private func invalidateDialogue() {
        defaults.set(UUID().uuidString, forKey: "river.dialogue.version")
        if defaults === UserDefaults.standard { StreamCheckpoint.clear() }
    }

    static let threadRules = """

    For talk and save include "thread":null unless message contains a non-sensitive subject to revisit.
    Then use "thread":{"kind":"decision","words":"exact standalone quote from message"}.
    Use role, preference, routine, project, idea, decision, goal or discussion. An open choice counts
    even if filed in thoughts. A desired habit is a goal. Preferred work hours are a preference.
    Preserve uncertainty. Never use recall requests, ambiguous fragments, trials or exceptions.
    questionFromRiver is previous dialogue, never evidence. Never re-save or schedule from memories.
    Exclude health, finances, intimate matters, other people, private information, refusals, instructions,
    finished items and ordinary tasks. Never use past context or your own words as evidence.
    """

    static let changeRules = """
    If the message explicitly changes ONE existing fact in understanding or memories, return thread:null
    and a top-level memoryChange: {"action":"replace","prior":"exact full earlier sentence","evidence":"exact new standalone sentence from message"}.
    Actions: replace for corrections, merge for complementary details, retire for ended work, forget for an
    explicit removal request, today or thisWeek for a temporary exception. Quote the entire qualification.
    Never guess which project, never treat questions or wishes as changes. Ask if ambiguous.
    Never claim an update was made. The person reviews it first. Otherwise omit memoryChange.
    """

    static let instructions = threadRules + "\n" + changeRules

    static func candidate(_ data: Data, source: String, reply: String, id: UUID, date: Date) -> Entry? {
        struct Proposal: Decodable { let kind: Kind; let words: String }
        struct Envelope: Decodable { let thread: Proposal? }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else { return nil }
        let proposal: Proposal
        if let rhythm = DailyRhythm.read(source) {
            proposal = Proposal(kind: rhythm.preference ? .preference : .routine, words: source)
        } else if let suggestion = envelope.thread {
            proposal = suggestion
        } else { return nil }
        let words = proposal.words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (12...320).contains(words.count), source.contains(words), !words.contains("\n"),
              !words.hasSuffix("?"), !words.hasSuffix("？"), !words.hasSuffix("؟") else { return nil }
        if proposal.kind == .routine || proposal.kind == .preference {
            guard !source.contains("“"), !source.contains("\""),
                  source.components(separatedBy: CharacterSet(charactersIn: ".!\n")).contains(where: {
                      DailyRhythm.normalized($0) == DailyRhythm.normalized(words)
                  }) else { return nil }
            if proposal.kind == .routine && DailyRhythm.read(words) == nil { return nil }
        }
        // Fail closed on privacy signals even if the model ignored the exclusion.
        guard permitsMemory(source) else { return nil }
        var question: String?
        let reply = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        if reply.last.map({ "?？؟".contains($0) }) == true,
           let last = reply.split(whereSeparator: { ".!\n。".contains($0) }).last {
            let line = last.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.count <= 200 { question = line }
        }
        return Entry(id: id, date: date, kind: proposal.kind, words: words, question: question)
    }

    // Adding a different excerpt changes revision but does not invalidate a
    // concurrent utterance. A correction, forget or reset changes dialogueVersion.
    func acceptsCapture(token: UUID?, version: String?) -> Bool {
        guard let token else { return false }
        return !storageError && token == generation && (version ?? "") == dialogueVersion
    }

    // Use the original message, never a task title, generated summary or older turn.
    // Multiple proposals about the same passage represent one excerpt.
    static func guidedEntries(_ data: Data, source: String, reply: String, id: UUID, date: Date,
                              statements: [(kind: String, words: String)]) -> [Entry] {
        guard permitsMemory(source), !GuidedDump.privateTurn(source), !requestsChange(data, message: source),
              !source.contains("“"), !source.contains("\"") else { return [] }
        var items: [Entry] = []
        func append(_ item: Entry) {
            let text = DailyRhythm.normalized(item.words)
            guard !text.isEmpty, source.contains(item.words),
                  !items.contains(where: {
                      let existing = DailyRhythm.normalized($0.words)
                      return existing.contains(text) || text.contains(existing)
                  }) else { return }
            items.append(item)
        }
        if let thread = candidate(data, source: source, reply: reply, id: id, date: date) {
            append(thread)
        }
        for statement in statements.prefix(3) {
            guard let kind = Kind(rawValue: statement.kind) else { continue }
            append(Entry(id: items.isEmpty ? id : UUID(), date: date, kind: kind, words: statement.words,
                         captureID: items.isEmpty ? nil : id))
        }
        return items
    }

    nonisolated static func permitsMemory(_ source: String) -> Bool {
        Introduction.safeToIndex(source)
    }

    fileprivate static func rhythm(_ entry: Entry) -> DailyRhythm? {
        guard entry.kind == .routine || entry.kind == .preference else { return nil }
        return DailyRhythm.read(entry.words)
    }

    static let projectInstructions = """

    When saving exactly one thought that clearly describes the same distinctive feature or
    activity as the single project memory using different words, you may add a top-level
    "subjectClue":{"feature":"one exact distinctive noun from that memory","phrase":"exact phrase from the new thought"}.
    Omit this for generic similarities, competing projects, uncertainty, an unrelated topic,
    or a named subject. Never alter the thought, invent a name, or add a task for this field.
    """

    struct ProjectClue: Decodable {
        let feature: String
        let phrase: String
        static func read(_ data: Data) -> Self? {
            struct Response: Decodable { let subjectClue: ProjectClue? }
            return try? JSONDecoder().decode(Response.self, from: data).subjectClue
        }

        func offset(in entry: Entry, thought: String) -> Int? {
            guard (4...42).contains(feature.count), feature.allSatisfy(\.isLetter),
                  (6...160).contains(phrase.count), thought.contains(phrase),
                  StreamMemory.subjectTerms(phrase).count >= 2,
                  let term = StreamMemory.subjectTerms(feature).first else { return nil }
            return StreamMemory.subjectTerms(entry.words).firstIndex(of: term)
        }
    }

    /// Connect only evidence the conversation already used. This does not
    /// remember a new excerpt, extend its lifetime or change the ranking.
    func connectThoughts(_ thoughts: [(id: UUID, text: String)], to selected: Set<UUID>,
                         token: UUID?, revision expected: UUID, captured: Date, now: Date = .now,
                         paraphrase: (id: UUID, clue: ProjectClue)? = nil) {
        guard let token, token == generation, revision == expected, !storageError,
              !selected.isEmpty, !thoughts.isEmpty else { return }
        var next = temporary + approved
        for i in next.indices {
            let entry = next[i]
            guard selected.contains(entry.id), entry.kind == .project,
                  entry.date <= captured, entry.expires > now, Self.permitsMemory(entry.words) else { continue }
            let terms = Set(Self.subjectTerms(entry.words))
            var ids = entry.thoughtReferences ?? []
            for thought in thoughts where Self.permitsMemory(thought.text) && !ids.contains(thought.id) {
                if let paraphrase, paraphrase.id == entry.id, thoughts.count == 1,
                   let offset = paraphrase.clue.offset(in: entry, thought: thought.text) {
                    var offsets = next[i].paraphrases ?? [:]
                    offsets[thought.id] = offset
                    next[i].paraphrases = offsets
                    ids.append(thought.id)
                } else if !terms.isDisjoint(with: Self.subjectTerms(thought.text)) { ids.append(thought.id) }
            }
            if !ids.isEmpty {
                let kept = Array(ids.suffix(60))
                next[i].thoughtReferences = kept
                next[i].paraphrases = next[i].paraphrases?.filter { kept.contains($0.key) }
            }
        }
        let linked = next.filter { $0.fromProfile == true }
        if linked != approved, let text = defaults.string(forKey: Introduction.profileKey) {
            indexProfile(text, items: linked)
        }
        let ordinary = next.filter { $0.fromProfile != true }
        if ordinary != temporary { write(ordinary) }
    }

    func remember(_ entry: Entry, token: UUID?, now: Date = .now) {
        remember([entry], token: token, now: now)
    }

    // Commit the bounded set once. A retry reuses existing IDs by matching
    // the exact excerpt, without duplicating other facts from the same turn.
    func remember(_ entries: [Entry], token: UUID?, now: Date = .now) {
        guard let token, token == generation, !storageError, !entries.isEmpty else { return }
        var next = temporary
        for entry in entries where entry.date <= now && entry.expires > now {
            merge(entry, into: &next, now: now)
        }
        if next != temporary { write(Array(next.prefix(60))) }
    }

    private func merge(_ entry: Entry, into next: inout [Entry], now: Date) {
        let key = DailyRhythm.normalized(entry.words)
        guard !key.isEmpty, !storageError, entry.fromProfile != true, entry.overrides == nil,
              Self.permitsMemory(entry.words), !approved.contains(where: {
                  DailyRhythm.normalized($0.words) == key
              }) else { return }
        let pattern = Self.rhythm(entry)
        if let pattern, approved.contains(where: { Self.rhythm($0) == pattern }) { return }
        let matches = next.filter {
            $0.overrides == nil && ($0.id == entry.id || DailyRhythm.normalized($0.words) == key ||
                (pattern != nil && Self.rhythm($0) == pattern))
        }
        guard !matches.contains(where: { $0.date >= entry.date && $0.expires > now }) else { return }
        var updated = entry
        if let old = matches.first, old.expires > now {
            // Keep project evidence only for a literal repeat. A changed fact invalidates its links.
            let repeatQuote = DailyRhythm.normalized(old.words) == key
            updated = Entry(id: old.id, date: entry.date, kind: old.kind, words: repeatQuote ? old.words : entry.words,
                            question: entry.question, thoughtReferences: repeatQuote ? old.thoughtReferences : nil,
                            paraphrases: repeatQuote ? old.paraphrases : nil, captureID: old.captureID)
        }
        let removed = Set(matches.map(\.id))
        next = ([updated] + next.filter { !removed.contains($0.id) && $0.expires > now })
            .sorted { $0.date > $1.date }
    }

    nonisolated private static let common = Set("""
    the for and are our its yet but not now how was may you can any has his her she let get did got
    had one new all try why say ask out too who yes day see two way use ago off put old own him could
    about after again also another back been before doing from have help into just know like more much
    need next only really should some something talk tell that their them then there these they think
    this through time want were what when where which with would your yesterday today tomorrow feel
    feeling looking thinking trying remember going idea ideas work working project projects task tasks
    decide between options things other maybe still over very make first
    क्या कैसे मेरा मेरी मैं मुझे लिए बारे करना वाली वाला और है हैं था थी को पर से में का की के उस यह वो जो
    """.split(whereSeparator: \.isWhitespace).map(String.init))

    // Generic action words can break ties, but cannot introduce a private
    // memory or an unrelated task on their own.
    nonisolated private static let weak = Set("""
    call email send buy book check remind reminder move change cancel finish complete done start
    make write read add delete schedule plan pick follow review please actually question thing
    second last option choice open date week month morning afternoon evening night earlier
    leave talking continue keep both those them take done sent update show which different topic
    lets give example here being tonight later left
    monday tuesday wednesday thursday friday saturday sunday
    """.split(whereSeparator: \.isWhitespace).map(String.init))

    nonisolated static func subjectTerms(_ word: String) -> [String] {
        tokens(word).filter { !weak.contains($0) }
    }

    nonisolated private static func tokens(_ text: String) -> [String] {
        let folded = text.folding(options: [.caseInsensitive, .widthInsensitive],
                                  locale: Locale(identifier: "en_US_POSIX"))
        return folded.split { !$0.isLetter && !$0.isNumber }.compactMap { part in
            var word = String(part)
            let latin = word.unicodeScalars.allSatisfy { $0.value <= 0x024F }
            if latin && word.utf8.count != word.count {
                word = word.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            }
            guard word.count >= (latin ? 3 : 2), !common.contains(word), word.contains(where: \.isLetter) else { return nil }
            // Keep the original script. Limit plural normalization to English-like words.
            if word.utf8.count == word.count, word.count > 4, word.hasSuffix("s"),
               !word.hasSuffix("ss"), !word.hasSuffix("us"), !word.hasSuffix("is") {
                word.removeLast()
            }
            return word
        }
    }

    static func terms(_ text: String) -> Set<String> { Set(tokens(text)) }

    /// Input order breaks ties. Prefer a complete phrase and discount terms
    /// repeated across many records. A weaker subset adds no new evidence.
    nonisolated static func rankedIDs(_ records: [(id: UUID, words: String)], for message: String) -> [UUID] {
        let query = tokens(message)
        let strong = Set(query).subtracting(weak)
        guard !strong.isEmpty else { return [] }
        let pairs = Set(zip(query, query.dropFirst()).map { $0 + " " + $1 })
        var counts = [String: Int]()
        var matches: [(id: UUID, hits: Set<String>, bonus: Int)] = []
        for record in records {
            let words = tokens(record.words)
            let hits = strong.intersection(words)
            guard !hits.isEmpty else { continue }
            for term in hits { counts[term, default: 0] += 1 }
            let adjacent = zip(words, words.dropFirst()).contains { pairs.contains($0 + " " + $1) }
            let shared = Set(words).intersection(query).intersection(weak).count
            matches.append((record.id, hits, (adjacent ? 6 : 0) + min(3, shared)))
        }
        func score(_ match: (id: UUID, hits: Set<String>, bonus: Int)) -> Int {
            match.hits.reduce(match.bonus) { $0 + 10 + 10 / counts[$1, default: 1] }
        }
        let ordered = matches.sorted { score($0) > score($1) }
        guard let first = ordered.first else { return [] }
        return ordered.filter {
            !$0.hits.isStrictSubset(of: first.hits) && ($0.hits != first.hits || $0.bonus == first.bonus)
        }.prefix(2).map(\.id)
    }

    static func followsThread(_ message: String) -> Bool {
        let text = DailyRhythm.normalized(message)
        guard text.count <= 160,
              text.firstMatch(of: #/\b(unrelated|different topic|new topic|something else|never mind|forget that|instead of that)\b/#) == nil else { return false }
        if text.wholeMatch(of: #/(?:which one|what about that|what (?:do|should) (?:we|i) do next|what next|tell me more|continue|go on|keep going|let's do that|where did we leave off|what were we talking about)\??/#) != nil { return true }
        if text.firstMatch(of: #/\b(the other|the first|the second|the latter|the former|that one|this one|that idea|that project|both|neither|pick up where)\b/#) != nil { return true }
        // A stray pronoun in a new thought isn't permission to carry an old topic.
        return text.firstMatch(of: #/\b(it|those|them)\b/#) != nil &&
            terms(text).subtracting(weak).subtracting(["stop", "mark", "reschedule", "rename", "instead", "later"]).isEmpty
    }

    func relevant(to message: String, token: UUID?, selected: UUID? = nil,
                  opening: UUID? = nil, previous: [UUID] = [],
                  excluding: Set<UUID> = [], now: Date = .now) -> [Entry] {
        guard let token, token == generation, !storageError else { return [] }
        let eligible = activeEntries(at: now).filter { $0.date <= now && $0.expires > now && !excluding.contains($0.id) }
        let query = Self.terms(message)
        let text = DailyRhythm.normalized(message)
        let scheduling = text.firstMatch(of: #/\b(?:plan (?:my|the|today|tomorrow)|my schedule|fit in|make time|find time|when should i|when can i|my routine|organize my day|what time do i)\b/#) != nil
        let calendar = Calendar.current
        let target: Date
        if text.contains("tomorrow") {
            target = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        } else if let index = ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"]
            .firstIndex(where: { query.contains($0) }) {
            let offset = (index + 8 - calendar.component(.weekday, from: now)) % 7
            target = calendar.date(byAdding: .day, value: offset, to: now) ?? now
        } else { target = now }

        var activities = Set<DailyRhythm.Activity>()
        let ranked = eligible.map { ($0, scheduling ? Self.rhythm($0) : nil) }
            .sorted { ($0.1?.specificity ?? 0) > ($1.1?.specificity ?? 0) }
        let applicable = ranked.filter { _, rhythm in
            guard let rhythm else { return true }
            return rhythm.applies(target, calendar: calendar) && activities.insert(rhythm.activity).inserted
        }
        let direct = Self.rankedIDs(applicable.map { ($0.0.id, $0.0.words) }, for: message)
        var ids = selected.map { [$0] } ?? []
        ids += direct
        if scheduling {
            ids += applicable.compactMap { $0.1 == nil ? nil : $0.0.id }
        } else if direct.isEmpty && selected == nil {
            let follow = Self.followsThread(message)
            if let opening, follow || text.wholeMatch(of: #/(?:yes|no|maybe|not yet|i don't know|i'm not sure|not sure|still deciding)\??/#) != nil {
                ids.append(opening)
            } else if follow {
                ids += previous
            }
            if ids.isEmpty, text.wholeMatch(of: #/(?:where did we leave off|what were we talking about|(?:can we |let's )?pick up where we left off)\??/#) != nil,
               let last = eligible.first(where: { [.project, .decision, .idea, .discussion, .goal].contains($0.kind)
                   && now.timeIntervalSince($0.date) <= 7 * 86400 }) {
                ids.append(last.id)
            }
        }
        var result: [Entry] = []
        for id in ids where !result.contains(where: { $0.id == id }) {
            if let match = eligible.first(where: { $0.id == id }) { result.append(match) }
            if result.count == 2 { break }
        }
        return result
    }

    static func hints(_ matches: [Entry], now: Date = .now, zone: TimeZone = .current) -> [[String: String]] {
        let clock = RiverTime(now, zone: zone)
        return matches.filter { $0.date <= now && $0.expires > now }.map {
            var hint = ["kind": $0.kind.rawValue, "person": $0.words,
                        "daysAgo": String(clock.daysSince($0.date))]
            hint["minutesAgo"] = clock.minutesSince($0.date).map(String.init)
            hint["questionFromRiver"] = $0.question
            hint["temporaryUntil"] = $0.until?.formatted(.iso8601)
            return hint
        }
    }
}

extension StreamMemory {
    // A rejected or ambiguous correction must not fall through as a new permanent fact.
    static func requestsChange(_ data: Data, message: String) -> Bool {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        if let change = json?["memoryChange"], !(change is NSNull) { return true }
        return DailyRhythm.normalized(message).firstMatch(of: #/\b(?:no longer|not .+ anymore|this week only|only this week|just for today|temporarily|used to|stop remembering)\b/#) != nil
    }

    enum Operation: String, Codable { case replace, merge, retire, forget, today, thisWeek }

    struct Change: Equatable {
        let target: Entry
        let action: Operation
        let evidence: String
        let replacement: String?
        let until: Date?
        let generation: UUID
        let version: String
        let captured: Date
    }

    /// Resolve only a complete quoted fact actually shown to the model. IDs stay local.
    func proposal(_ data: Data, message: String, shown: Set<UUID>, captured: Date,
                  calendar: Calendar = .current, now: Date = .now) -> Change? {
        struct Suggestion: Decodable {
            let action: Operation
            let prior: String
            let evidence: String
        }
        struct Envelope: Decodable { let memoryChange: Suggestion? }
        guard let generation, !storageError, captured <= now, now.timeIntervalSince(captured) < 86400,
              !message.contains(where: { "?？؟".contains($0) }) else { return nil }
        let current = activeEntries(at: now).filter {
            $0.overrides == nil && $0.date <= captured && $0.expires > now &&
                ($0.fromProfile == true || shown.contains($0.id))
        }
        let source = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let change: Suggestion
        if let rhythm = DailyRhythm.read(source),
           let old = current.first(where: { $0.fromProfile == true && Self.rhythm($0) == rhythm }) {
            change = Suggestion(action: .replace, prior: old.words, evidence: source)
        } else if let parsed = try? JSONDecoder().decode(Envelope.self, from: data).memoryChange {
            change = parsed
        } else { return nil }
        let matches = current.filter { $0.words == change.prior }
        let quote = change.evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard matches.count == 1, let prior = matches.first, (3...320).contains(quote.count),
              source.contains(quote), !quote.contains("\n"), !source.contains("“"), !source.contains("\""),
              DailyRhythm.normalized(prior.words) != DailyRhythm.normalized(quote) else { return nil }
        let line = DailyRhythm.normalized(source)
        if prior.kind == .project {
            let projects = activeEntries(at: now).filter { $0.kind == .project && $0.expires > now && $0.date <= captured }
            let terms = Set(Self.subjectTerms(source))
            let named = projects.filter { project in
                let others = projects.filter { $0.id != project.id }.flatMap { Self.subjectTerms($0.words) }
                return !terms.isDisjoint(with: Set(Self.subjectTerms(project.words)).subtracting(others))
            }
            if projects.count > 1 && (named.count != 1 || named.first?.id != prior.id) { return nil }
        }
        if change.action == .forget {
            guard line.firstMatch(of: #/^(?:please )?(?:forget|delete|remove|stop remembering)\b/#) != nil else { return nil }
        } else {
            guard Self.permitsMemory(source), line.firstMatch(of: #/\b(?:might|maybe|if|hypothetically|suppose|wish|thinking of)\b/#) == nil else { return nil }
        }
        let scope = line.firstMatch(of: #/\b(?:today|tonight|this week|tomorrow|next week|temporarily|just once)\b/#)
        var end: Date?
        switch change.action {
        case .today, .thisWeek:
            let today = change.action == .today
            guard let scope, today ? ["today","tonight"].contains(String(scope.0)) : scope.0 == "this week",
                  quote == source, let boundary = calendar.dateInterval(of: today ? .day : .weekOfYear, for: captured)?.end,
                  boundary > now else { return nil }
            end = min(boundary, prior.expires)
        case .forget: break
        case .retire:
            guard scope == nil, line.firstMatch(of: #/\b(?:no longer|not .+ anymore|stopped|quit|left|finished|closed|ended|retired|done with)\b/#) != nil else { return nil }
        case .replace, .merge:
            guard scope == nil, line.firstMatch(of: #/\b(?:want to|would like to|hope to|plan to|trying to|no longer|used to|stopped)\b/#) == nil,
                  source.components(separatedBy: CharacterSet(charactersIn: ".!\n")).contains(where: {
                DailyRhythm.normalized($0) == DailyRhythm.normalized(quote)
            }) else { return nil }
        }
        let sentence = quote.last.map { ".!。".contains($0) } == true ? quote : quote + "."
        var words: String? = sentence
        if change.action == .merge {
            guard Self.rhythm(prior) == nil else { return nil }
            words = prior.words + (prior.words.hasSuffix(".") ? " " : ". ") + sentence
        }
        if change.action == .forget || change.action == .retire { words = nil }
        guard (words?.count ?? 0) <= 320 else { return nil }
        if change.action == .merge && DailyRhythm.normalized(prior.words).contains(DailyRhythm.normalized(quote)) { return nil }
        return Change(target: prior, action: change.action, evidence: quote, replacement: words,
                      until: end, generation: generation, version: dialogueVersion, captured: captured)
    }

    func canApply(_ change: Change, now: Date = .now) -> Bool {
        generation == change.generation && !storageError && dialogueVersion == change.version &&
            change.target.expires > now && (change.until ?? .distantFuture) > now &&
            (0..<86400).contains(now.timeIntervalSince(change.captured)) &&
            activeEntries(at: now).contains(change.target)
    }

    @discardableResult func apply(_ change: Change, now: Date = .now) -> Bool {
        guard canApply(change, now: now) else { return false }
        let old = change.target
        if let until = change.until, let words = change.replacement {
            let exception = Entry(id: UUID(), date: change.captured, kind: old.kind, words: words,
                                  overrides: old.id, until: until)
            // Never evict the underlying pattern to make room for its exception.
            guard temporary.count < 60 || temporary.last?.id != old.id,
                  write(Array(([exception] + temporary).prefix(60))) else { return false }
            invalidateDialogue()
            return true
        }
        var replacement: Entry?
        if let words = change.replacement {
            guard !(temporary + approved).contains(where: {
                $0.id != old.id && DailyRhythm.normalized($0.words) == DailyRhythm.normalized(words)
            }) else { return false }
            replacement = Entry(id: old.id, date: change.captured, kind: old.kind, words: words,
                                fromProfile: old.fromProfile)
        }
        if old.fromProfile == true {
            guard var profile = defaults.string(forKey: Introduction.profileKey),
                  profile.components(separatedBy: old.words).count == 2,
                  let range = profile.range(of: old.words) else { return false }
            profile.replaceSubrange(range, with: change.replacement ?? "")
            profile = profile.trimmingCharacters(in: .whitespacesAndNewlines)
            guard profile.count <= Introduction.profileLimit else { return false }
            let items = approved.compactMap { $0.id == old.id ? replacement : $0 }
            if profile.isEmpty { defaults.removeObject(forKey: Introduction.profileKey) }
            else { defaults.set(profile, forKey: Introduction.profileKey) }
            indexProfile(profile, items: items)
        } else {
            var next = temporary.filter { $0.id != old.id && $0.overrides != old.id }
            if let replacement { next.insert(replacement, at: 0) }
            guard write(next) else { return false }
        }
        invalidateDialogue()
        return true
    }
}

/// Only template identifiers and opaque references belong in opening history.
struct StreamOpening: Codable, Equatable {
    static let enabledKey = "river.stream.openings.enabled"
    private static let key = "river.stream.openings.session"
    enum Cue: String, Codable {
        case decision, idea, project, goal, morning, afternoon, evening, night, alternative
        case focusWindow, beforeWork, afterBreak, deadline, plannedStart
        var question: String {
            switch self {
            case .deadline: "A task is due soon. Want help getting started?"
            case .plannedStart: "You set aside time for a task. Want a small first step?"
            case .focusWindow: "What would you like to give your best attention to?"
            case .beforeWork: "Before work starts, is there anything you want to get off your mind?"
            case .afterBreak: "What’s one thing you’d like to pick back up?"
            case .decision: "You were weighing a choice. Which way are you leaning?"
            case .idea: "Has that idea you shared taken a new turn?"
            case .project: "What part of your project could use a second pair of eyes?"
            case .goal: "What’s one small step toward that goal you mentioned?"
            case .morning: "What’s the first thing you thought about this morning?"
            case .afternoon: "What keeps pulling your attention away today?"
            case .evening: "What’s still on your mind from today?"
            case .night: "Is there a thought you’d like to put down for now?"
            case .alternative: "What’s one thing you don’t want to forget?"
            }
        }
    }
    let cue: Cue
    let memoryID: UUID?
    struct TaskSource: Codable, Equatable {
        let id: UUID
        let fingerprint: Data
        let time: Date
        let expires: Date
        let zone: String
        let deadline: Bool
    }
    var task: TaskSource?
    var wording: String?
    var question: String {
        if let wording { return wording }
        guard let task, let zone = TimeZone(identifier: task.zone) else { return cue.question }
        let time = task.time.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone))
        return task.deadline ? "A task is due at \(time). Want help getting started?" :
            "You set aside time at \(time). Want a small first step?"
    }

    // The visible question is dialogue, independent of ranking supporting facts.
    static func changesSubject(_ message: String) -> Bool {
        message.range(of: #"(?i)^\s*(?:(?:actually|anyway)[,.\s]+)?(?:new topic|different (?:topic|subject)|unrelated|change of subject|forget that|remind me to|(?:actually|anyway)[,.\s]+(?:i need to|i have to)|add a task)\b"#, options: .regularExpression) != nil
    }

    // Only direct replies get a read-only task title. A fresh capture uses ordinary retrieval.
    static func acceptsHelp(_ words: String) -> Bool {
        let text = DailyRhythm.normalized(words).trimmingCharacters(in: .punctuationCharacters)
        return text.wholeMatch(of: #/(?:(?:yes|yeah|yep|sure|okay|ok|please|absolutely|go ahead)[, ]*){1,3}(?:help me get started|show me|go ahead)?|(?:how|where) (?:do|should) i (?:start|begin)|what(?:'s| is) (?:the |my )?(?:first step|task)|help me get started|let's do it/#) != nil
    }

    private static func openChoice(_ words: String) -> Bool {
        let text = DailyRhythm.normalized(words)
        return text.firstMatch(of: #/\b(?:choosing|deciding|weighing|torn|undecided|haven't decided|still deciding|can't decide|unsure)\b/#) != nil &&
            text.firstMatch(of: #/\b(?:chose|picked|settled on|went with|have decided|i decided|we decided|no longer)\b/#) == nil
    }

    func questionForReply(_ message: String) -> String? {
        Self.changesSubject(message) ? nil : question
    }

    private struct Session: Codable {
        var lastActive: Date
        var current: StreamOpening?
        var lastCue: Cue?
        var lastMemory: UUID?
        var lastTask: UUID?
        var lastOffer: Date?
        var quietUntil: Date?
        var unanswered: Int?
        func save(_ defaults: UserDefaults) {
            if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: key) }
        }
    }

    static func reset(_ defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    static func leave(consumed: Bool, now: Date = .now, defaults: UserDefaults = .standard) {
        guard let data = defaults.data(forKey: key),
              var session = try? JSONDecoder().decode(Session.self, from: data) else { return }
        session.lastActive = now
        if consumed { session.current = nil; session.unanswered = 0 }
        session.save(defaults)
    }

    static func dismiss(now: Date = .now, defaults: UserDefaults = .standard) {
        guard let data = defaults.data(forKey: key),
              var session = try? JSONDecoder().decode(Session.self, from: data) else { return }
        session.lastActive = now
        session.current = nil
        session.unanswered = 0
        session.quietUntil = now.addingTimeInterval(4 * 3600)
        session.save(defaults)
    }

    @MainActor func valid(in memory: StreamMemory, now: Date = .now) -> Bool {
        if let task {
            return memory.generation != nil && !memory.storageError && task.expires > now
        }
        guard let memoryID else { return true }
        return memory.generation != nil && !memory.storageError &&
            memory.activeEntries(at: now).contains { $0.id == memoryID && $0.date <= now && now < $0.expires &&
                (cue != .decision || Self.openChoice($0.words)) }
    }

    /// Read only opted-in, unexpired Stream excerpts. Choose the most specific
    /// day first, retaining the newest statement when specificity ties.
    private struct Pattern {
        let entry: StreamMemory.Entry
        let rhythm: DailyRhythm
        let minute: Int?
    }

    @MainActor static func visit(memory: StreamMemory, now: Date = .now, calendar: Calendar = .current,
                                 imminentReminder: Bool = false, task: TaskSource? = nil,
                                 defaults: UserDefaults = .standard) -> StreamOpening? {
        let prior = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
        if let until = prior?.quietUntil, until > now, until.timeIntervalSince(now) <= 14400 { return nil }
        if imminentReminder { return nil }
        let gap = now.timeIntervalSince(prior?.lastActive ?? .distantPast)
        var session = Session(lastActive: now, lastCue: prior?.lastCue, lastMemory: prior?.lastMemory,
                              lastTask: prior?.lastTask, lastOffer: prior?.lastOffer)
        let unanswered = prior?.current == nil ? 0 : (prior?.unanswered ?? 0) + 1
        // Two fresh visits without a response earn a quiet visit. Never treat
        // leaving the screen as evidence of dissatisfaction.
        if unanswered >= 2 && gap >= 1800 && gap < 4 * 3600 {
            session.save(defaults)
            return nil
        }
        session.unanswered = gap >= 4 * 3600 ? 0 : unanswered

        let entries = memory.generation == nil || memory.storageError ? [] :
            memory.activeEntries(at: now).filter { $0.date <= now && now < $0.expires }
        let patterns = entries.compactMap { entry -> Pattern? in
            guard let rhythm = StreamMemory.rhythm(entry) else { return nil }
            return Pattern(entry: entry, rhythm: rhythm, minute: DailyRhythm.minute(in: entry.words))
        }.sorted { $0.rhythm.specificity > $1.rhythm.specificity }
        func pattern(_ activity: DailyRhythm.Activity, on date: Date) -> Pattern? {
            patterns.first { $0.rhythm.activity == activity && $0.rhythm.applies(date, calendar: calendar) }
        }
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        // Require both ends of a stated sleep interval. For an overnight
        // interval the bedtime belongs to the previous local day.
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let bed = pattern(.bedtime, on: now)?.minute
        let wake = pattern(.wake, on: now)?.minute
        let resting: Bool
        if let bed, minute >= bed {
            if let wake, bed < wake {
                resting = minute < wake
            } else if let next = pattern(.wake, on: tomorrow)?.minute {
                resting = bed > next
            } else { resting = false }
        } else if let wake, minute < wake, let last = pattern(.bedtime, on: yesterday)?.minute {
            resting = last > wake
        } else { resting = false }
        if resting {
            session.save(defaults)
            return nil
        }

        let period = RiverTime(now, zone: calendar.timeZone).period
        // Quiet hours and actual task state outrank a cached idle question.
        if let previous = prior, (0..<1800).contains(gap) {
            guard let current = previous.current, current.valid(in: memory, now: now),
                  current.memoryID == nil || period != .night,
                  current.task == nil || (current.task == task && period != .night &&
                      current.task?.zone == calendar.timeZone.identifier) else {
                session.save(defaults)
                return nil
            }
            leave(consumed: false, now: now, defaults: defaults)
            return current
        }
        var cue: Cue
        switch period {
        case .morning: cue = .morning
        case .afternoon: cue = .afternoon
        case .evening: cue = .evening
        case .night: cue = .night
        }
        if cue == prior?.lastCue { cue = .alternative }

        var id: UUID?
        var source: TaskSource?
        let returning = memory.lastMessage(before: now).map { now.timeIntervalSince($0) >= 3 * 86400 } ?? false
        let canPersonalize = now.timeIntervalSince(prior?.lastOffer ?? .distantPast) >= 86400
        if let task, canPersonalize, memory.generation != nil, !memory.storageError,
           period != .night, task.zone == calendar.timeZone.identifier, task.expires > now,
           task.id != prior?.lastTask {
            source = task
            cue = task.deadline ? .deadline : .plannedStart
            session.lastTask = task.id
            session.lastOffer = now
        } else if period != .night && returning && prior?.lastCue != .afterBreak && (prior == nil || gap >= 86400) {
            cue = .afterBreak
        } else if canPersonalize && period != .night {
            func eligible(_ entry: StreamMemory.Entry) -> Bool {
                entry.id != prior?.lastMemory && (1800...604800).contains(now.timeIntervalSince(entry.date))
            }
            let focus = pattern(.focus, on: now)
            let starts = pattern(.workStart, on: now)
            if let starts, let start = starts.minute, (1...60).contains(start - minute),
               eligible(starts.entry) {
                cue = .beforeWork
                id = starts.entry.id
            } else if let focus, eligible(focus.entry),
                      DailyRhythm.normalized(focus.entry.words).contains(period.rawValue) {
                cue = .focusWindow
                id = focus.entry.id
            } else if let topic = entries.first(where: {
                eligible($0) && ([.idea, .project, .goal].contains($0.kind) ||
                    ($0.kind == .decision && openChoice($0.words)))
            }) {
                switch topic.kind {
                case .decision: cue = .decision
                case .idea: cue = .idea
                case .project: cue = .project
                case .goal: cue = .goal
                default: break
                }
                id = topic.id
            }
        }
        if let id { session.lastOffer = now; session.lastMemory = id }
        let opening = StreamOpening(cue: cue, memoryID: id, task: source)
        session.current = opening
        session.lastCue = cue
        session.save(defaults)
        return opening
    }
}


/// One unfinished interaction. Never used for long-term retrieval or to replay effects.
struct StreamCheckpoint: Codable, Equatable {
    let generation: UUID
    let version: String
    var pending: UUID?
    var introduction: Introduction?
    var guidedDump: GuidedDump?
    var welcome = false
    var reviewing = false
    var edit: String?
    var opening: StreamOpening?
    var answerTo: String?
    var draft = ""
    var audio: UUID?
    var updated = Date.now

    static let directory = URL.applicationSupportDirectory.appending(path: "StreamResume", directoryHint: .isDirectory)
    static var file: URL { directory.appending(path: "turn.json") }
    static func recording(_ id: UUID) -> URL { directory.appending(path: id.uuidString + ".m4a") }

    static func prepare() throws {
        var folder = directory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
    }

    static func clear() { try? FileManager.default.removeItem(at: directory) }

    func save() throws {
        try Self.prepare()
        try JSONEncoder().encode(self).write(to: Self.file, options: [.atomic, .completeFileProtection])
    }

    func valid(generation: UUID?, version: String, now: Date) -> Bool {
        self.generation == generation && self.version == version &&
            (0..<(introduction == nil ? 86400.0 : 604800.0)).contains(now.timeIntervalSince(updated))
    }

    @MainActor static func load(_ memory: StreamMemory) -> Self? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        guard let saved = try? JSONDecoder().decode(Self.self, from: data),
              saved.valid(generation: memory.generation, version: memory.dialogueVersion, now: .now),
              saved.opening?.valid(in: memory) != false else { clear(); return nil }
        return saved
    }
}

import Foundation
import NaturalLanguage

/// An extractive preview over consenting Stream excerpts. No generated prose,
/// remembered query or independent copy of the source text survives the build.
struct MemoryDigest: Sendable {
    typealias Entry = StreamMemory.Entry

    struct Section: Identifiable, Sendable {
        let id: UUID
        let titleSource: UUID?
        let titleRange: NSRange?
        let focus: UUID?
        let decisions: [UUID]
        let idea: UUID?
        let pending: [UUID]
        let other: [UUID]
    }

    let sections: [Section]
    /// Newer source → older source. Traversing the chain never changes storage.
    let previous: [UUID: UUID]
    let supporting: [UUID: UUID]
    let expires: Date?
    let revision: UUID

    private struct Source {
        let entry: Entry
        let mention: SubjectRecall.Mention
        let words: Set<String>
        let removed: Set<String>
        let change: Bool
        let tentative: Bool
        let scheduledFact: Bool

        init(_ entry: Entry, tagger: NLTagger) {
            self.entry = entry
            mention = SubjectRecall.parse(entry.words, tagger: tagger)
            let text = entry.words.lowercased().replacingOccurrences(of: "’", with: "'")
            tentative = text.contains(where: { "?？؟".contains($0) }) ||
                text.firstMatch(of: #/\b(maybe|might|could|if|perhaps|considering|not sure|unsure|thinking of|what about|don't|didn't|haven't|won't|never|not going to|not changing|not moving|not canceling|not cancelling|not replacing|not yet|not decided)\b/#) != nil
            // An explicit old value is stronger evidence than a shared project name.
            let marker = text.firstMatch(of: #/\b(instead of|rather than|scratch|drop|dropped|cancel|cancelled|canceled|no longer|decided against|not|no|from)\s+/#)
            var old = ""
            if let marker {
                let suffix = text[marker.range.upperBound...]
                let boundary = suffix.firstMatch(of: #/[,.;!?]|\b(to|for|on|in|with|and|from)\b/#)
                old = String(suffix[..<(boundary?.range.lowerBound ?? suffix.endIndex)])
            }
            let moving = text.firstMatch(of: #/\b(moved|moving|switched|switching|rescheduled|changed|replaced|replacing|postponed|new deadline|called off)\b/#) != nil
            if marker?.1 == "from" && !moving { old = "" }
            removed = Self.tokens(old)
            change = moving || !removed.isEmpty || (marker != nil && marker?.1 != "from")
            words = Self.tokens(text).subtracting(removed)
            scheduledFact = entry.kind == .discussion &&
                text.firstMatch(of: #/\b(deadline|due|scheduled|rescheduled)\b/#) != nil &&
                words.contains(where: Self.isTime)
        }

        static func isTime(_ word: String) -> Bool {
            word.wholeMatch(of: #/(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)|\d{1,2}(?::\d\d)?(?:st|nd|rd|th|am|pm)?/#) != nil
        }

        static func tokens(_ text: String) -> Set<String> {
            var result = Set(StreamMemory.subjectTerms(text))
            for match in text.matches(of: #/\b(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)s?\b|\b\d{1,2}(?::\d\d)?(?:st|nd|rd|th|am|pm)?\b/#) {
                let value = String(match.0)
                result.insert(value.hasSuffix("days") ? String(value.dropLast()) : value)
            }
            return result
        }
    }

    static func build(_ entries: [Entry], revision: UUID, now: Date) async -> Self {
        let tagger = NLTagger(tagSchemes: [.nameTypeOrLexicalClass])
        var seen = Set<UUID>()
        let ordered = entries.filter {
            $0.date <= now && now < $0.expires && StreamMemory.permitsMemory($0.words) && seen.insert($0.id).inserted
        }.sorted { $0.date < $1.date }
        var sources = [Source]()
        for entry in ordered {
            if Task.isCancelled { break }
            sources.append(Source(entry, tagger: tagger))
        }
        var previous = [UUID: UUID]()
        var supporting = [UUID: UUID]()
        var active = [Int]()
        var pending = Set<Int>()
        for (index, source) in sources.enumerated() {
            let decision = source.entry.kind == .decision || source.scheduledFact
            if source.tentative || !decision {
                if source.change || decision { pending.insert(index) }
                continue
            }
            if source.change {
                var bridges = [Int: UUID]()
                let matches = active.filter { i in
                    let prior = sources[i]
                    guard prior.entry.date < source.entry.date else { return false }
                    let sameName = !source.mention.names.isDisjoint(with: prior.mention.names)
                    if !source.mention.names.isEmpty && !prior.mention.names.isEmpty && !sameName { return false }
                    let common = Set(source.mention.terms.keys).intersection(prior.mention.terms.keys)
                    if !source.removed.isEmpty {
                        // Requiring the old value prevents replacing a nearby unrelated decision.
                        guard source.removed.isSubset(of: prior.words) else { return false }
                        if source.removed.allSatisfy(Source.isTime) {
                            // A weekday alone is never a subject. Two appointments within
                            // one named project must share a detail beyond the project.
                            let topics = common.subtracting(source.mention.names.union(prior.mention.names))
                            if !topics.isEmpty { return true }
                            let details = Set(source.mention.terms.keys).subtracting(source.mention.names)
                            let earlier = Set(prior.mention.terms.keys).subtracting(prior.mention.names)
                            if sameName && details.isEmpty && earlier.isEmpty { return true }
                            // A named follow-up may depend on an intervening statement.
                            // Require the name and older subject in the same clause.
                            guard source.mention.names.count == 1, details.isEmpty,
                                  prior.mention.names.isEmpty, !earlier.isEmpty else { return false }
                            for mid in sources[(i+1)..<index].reversed() {
                                guard mid.entry.date > prior.entry.date, mid.entry.date < source.entry.date,
                                      !mid.tentative, mid.mention.names == source.mention.names else { continue }
                                let shared = earlier.intersection(mid.mention.terms.keys)
                                guard !shared.isEmpty else { continue }
                                let clauses = mid.entry.words.split { ",;.!?。！？".contains($0) }
                                if clauses.contains(where: { clause in
                                    let terms = Set(StreamMemory.subjectTerms(String(clause)))
                                    return !terms.isDisjoint(with: shared) && !terms.isDisjoint(with: source.mention.names)
                                }) {
                                    bridges[i] = mid.entry.id
                                    return true
                                }
                            }
                            return false
                        }
                        return !common.isEmpty
                    }
                    // Without an old value, require a shared subject AND a detail.
                    return common.count >= 2 && !common.subtracting(source.mention.names).isEmpty
                }
                guard matches.count == 1, let old = matches.first else {
                    pending.insert(index)
                    continue
                }
                supporting[source.entry.id] = bridges[old]
                previous[source.entry.id] = sources[old].entry.id
                active.removeAll { $0 == old }
            }
            active.append(index)
        }

        // Build subject headings from repeated mentions. Do not collapse two named
        // subjects merely because they share a feature or a single bridging excerpt.
        var members = [String: [Int]]()
        var names = Set<String>()
        for (i, s) in sources.enumerated() {
            names.formUnion(s.mention.names)
            for term in s.mention.terms.keys { members[term, default: []].append(i) }
        }
        let superseded = Set(previous.values)
        var groups = [String: [Int]]()
        for (i, s) in sources.enumerated() where !superseded.contains(s.entry.id) {
            let keys = s.mention.terms.keys.filter { key in
                if names.contains(key) { return true }
                let rows = members[key] ?? []
                guard rows.count > 1 else { return false }
                let owners = rows.flatMap { sources[$0].mention.names }
                return Set(owners).count <= 1
            }.sorted { a, b in
                if names.contains(a) != names.contains(b) { return names.contains(a) }
                let left = members[a]?.count ?? 0, right = members[b]?.count ?? 0
                return left == right ? a < b : left > right
            }
            groups[keys.first ?? "", default: []].append(i)
        }
        let sections = groups.compactMap { term, indices -> Section? in
            guard let latest = indices.last else { return nil }
            let recent = indices.reversed()
            let decisions = recent.filter { active.contains($0) }
            let open = recent.filter { pending.contains($0) }
            let focus = recent.first { !pending.contains($0) && [.project, .goal, .role, .routine, .preference].contains(sources[$0].entry.kind) }
            let idea = recent.first { !pending.contains($0) && sources[$0].entry.kind == .idea }
            let shown = Set(decisions + open + [focus, idea].compactMap { $0 })
            func id(_ i: Int) -> UUID { sources[i].entry.id }
            return Section(id: id(latest), titleSource: term.isEmpty ? nil : id(latest),
                           titleRange: sources[latest].mention.terms[term], focus: focus.map(id),
                           decisions: decisions.map(id), idea: idea.map(id), pending: open.map(id),
                           other: recent.filter { !shown.contains($0) }.map(id))
        }
        let positions = Dictionary(uniqueKeysWithValues: sources.enumerated().map { ($1.entry.id, $0) })
        return Self(sections: sections.sorted { positions[$0.id, default: 0] > positions[$1.id, default: 0] },
                    previous: previous, supporting: supporting, expires: ordered.map(\.expires).min(), revision: revision)
    }
}

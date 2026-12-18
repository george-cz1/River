import Foundation
import NaturalLanguage

/// A transient bipartite graph of subjects and their source excerpts.
/// No link is written back or used as evidence on a subsequent turn.
enum SubjectRecall {
    struct Link: Identifiable, Sendable {
        let id: UUID
        /// UTF-16 range of a subject in the source, never a copy of the query.
        let subject: NSRange
        /// An indirect link must also have a directly matched source.
        let via: UUID?
        let meaningAgrees: Bool
    }

    enum Result: Sendable {
        case insufficient, ambiguous
        case linked([Link])

        var links: [Link] {
            if case let .linked(links) = self { return links }
            return []
        }
    }

    struct Mention {
        var terms = [String: NSRange]()
        var names = Set<String>()
    }

    static func parse(_ words: String, tagger: NLTagger) -> Mention {
        tagger.string = words
        var result = Mention()
        tagger.enumerateTags(in: words.startIndex..<words.endIndex, unit: .word,
                             scheme: .nameTypeOrLexicalClass,
                             options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            let named = tag == .organizationName || tag == .personalName || tag == .placeName
            guard named || tag == .noun else { return true }
            let word = String(words[range])
            let key = StreamMemory.subjectTerms(word).joined(separator: " ")
            guard !key.isEmpty, !word.contains(where: { $0.isNumber }) else { return true }
            result.terms[key] = NSRange(range, in: words)
            // Sentence-initial capitalization alone does not signal a proper name.
            let previous = words[..<range.lowerBound].last(where: { !$0.isWhitespace })
            let initial = previous.map { ".?!…。！？".contains($0) } ?? true
            if named || (word.first?.isUppercase == true && !initial) {
                result.names.insert(key)
            }
            return true
        }
        return result
    }

    static func resolve(_ query: String, entries: [StreamMemory.Entry],
                        semantic: SemanticRecall.Result) -> Result {
        guard !entries.isEmpty, !Task.isCancelled else { return .insufficient }
        let tagger = NLTagger(tagSchemes: [.nameTypeOrLexicalClass])
        let input = parse(query, tagger: tagger)
        guard !input.terms.isEmpty else { return .insufficient }

        var sources = [String: Set<Int>]()
        var mentions = [Mention]()
        var named = Set<String>()
        for (index, entry) in entries.enumerated() {
            guard !Task.isCancelled else { return .insufficient }
            let mention = parse(entry.words, tagger: tagger)
            mentions.append(mention)
            named.formUnion(mention.names)
            for key in mention.terms.keys { sources[key, default: []].insert(index) }
        }
        let shared = Set(input.terms.keys).intersection(sources.keys)
        guard !shared.isEmpty else { return .insufficient }
        let explicit = shared.intersection(named.union(input.names))
        // An unfamiliar named project must not inherit another project's generic noun.
        if explicit.isEmpty && !input.names.isEmpty {
            // Independent evidence in separate clauses can still support two topics.
            let clauses = query.split(whereSeparator: { ",;.!?。！？".contains($0) })
            let supported = clauses.filter { clause in
                !shared.isDisjoint(with: StreamMemory.subjectTerms(String(clause)))
            }
            guard shared.count >= 2, supported.count >= 2 else { return .insufficient }
        }
        // Keep a second, independently grounded idea (e.g. a colour reference
        // alongside a named client). One generic shared word isn't enough.
        let secondary = shared.subtracting(explicit)
        let anchors = explicit.isEmpty || secondary.count >= 2 ? shared : explicit
        var indices = Set(anchors.flatMap { sources[$0] ?? [] })
        func names(_ index: Int) -> Set<String> {
            Set(mentions[index].terms.keys).intersection(named)
        }
        if !explicit.isEmpty {
            indices = indices.filter { i in
                let terms = mentions[i].terms.keys
                return !explicit.isDisjoint(with: terms) ||
                    (names(i).isEmpty && secondary.intersection(terms).count >= 2)
            }
        } else {
            // A second independent term can narrow an ambiguous match.
            let support = indices.map { shared.intersection(mentions[$0].terms.keys).count }.max() ?? 0
            indices = indices.filter { shared.intersection(mentions[$0].terms.keys).count == support }
            let owners = indices.map(names).filter { !$0.isEmpty }
            if let first = owners.first, owners.dropFirst().reduce(first, { $0.intersection($1) }).isEmpty {
                return .ambiguous
            }
        }
        var agreement = Set<UUID>()
        if case let .ranked(matches, _) = semantic { agreement = Set(matches.map(\.id)) }
        func score(_ i: Int) -> Int {
            let keys = mentions[i].terms.keys
            return 10 * explicit.intersection(keys).count + 2 * shared.intersection(keys).count
                + (agreement.contains(entries[i].id) ? 1 : 0)
        }
        // Preserve the input's newest-first order on ties.
        let ordered = indices.sorted().sorted { score($0) > score($1) }
        var links = [Link]()
        var covered = Set<String>()
        func append(_ i: Int, term: String, via: UUID? = nil) {
            guard let range = mentions[i].terms[term] else { return }
            links.append(Link(id: entries[i].id, subject: range, via: via,
                              meaningAgrees: agreement.contains(entries[i].id)))
        }
        // Let two independent subjects share a capture without merging their histories.
        for i in ordered {
            let found = anchors.intersection(mentions[i].terms.keys)
            let fresh = found.subtracting(covered)
            guard let key = fresh.intersection(explicit).sorted().first ?? fresh.sorted().first else { continue }
            append(i, term: key)
            covered.formUnion(found)
            if links.count == 2 { return .linked(links) }
        }
        guard let first = ordered.first, !links.isEmpty else { return .insufficient }
        if let second = ordered.first(where: { $0 != first }),
           let key = anchors.intersection(mentions[second].terms.keys).sorted().first {
            append(second, term: key)
        } else if explicit.isEmpty, names(first).count == 1, let name = names(first).first {
            // One hop only: feature → excerpt naming one subject → another excerpt on that subject.
            let neighbours = (sources[name] ?? []).subtracting(indices).sorted()
            if let related = neighbours.first(where: { names($0) == [name] }) {
                append(related, term: name, via: entries[first].id)
            }
        }
        return .linked(links)
    }
}

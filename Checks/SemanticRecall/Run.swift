import Foundation

@main struct RecallChecks {
    typealias Entry = StreamMemory.Entry
    struct Person: Decodable {
        let name: String
        let entries: [Capture]
    }
    struct Capture: Decodable {
        struct Label: Decodable { let topic: String, kind: String, replacesDay: Int? }
        let day: Int, words: String, expected: [Label]
        var topics: Set<String> { Set(expected.map(\.topic).filter { !$0.isEmpty }) }
    }

    static func relationships() {
        func entry(_ words: String) -> Entry {
            Entry(id: UUID(), date: .now, kind: .project, words: words)
        }
        let atlas = entry("I designed the waveform for Atlas yesterday.")
        let review = entry("The schedule for Atlas still needs review.")
        let beacon = entry("I designed the waveform for Beacon yesterday.")
        let other = entry("The schedule for Beacon still needs review.")
        let one = [atlas, review]
        let two = one + [beacon, other]
        let feature = "The waveform froze again."
        let implicit = SubjectRecall.resolve(feature, entries: one, semantic: .unavailable).links
        precondition(implicit.map(\.id) == [atlas.id, review.id] && implicit.last?.via == atlas.id)
        let range = Range(implicit[1].subject, in: review.words)!
        precondition(review.words[range] == "Atlas")
        let misleading = SemanticRecall.Result.ranked([.init(id: beacon.id, score: 0.99)], compared: 4)
        guard case .ambiguous = SubjectRecall.resolve(feature, entries: two, semantic: misleading) else {
            fatalError("A shared feature must not silently choose a project")
        }
        let explicit = SubjectRecall.resolve("The waveform in Atlas froze.", entries: two, semantic: misleading)
        precondition(explicit.links.map(\.id) == [atlas.id, review.id])
        let multiple = SubjectRecall.resolve("I have to test both Atlas and Beacon.", entries: two, semantic: .unavailable)
        precondition(Set(multiple.links.map(\.id)) == [atlas.id, beacon.id])
        for q in ["She liked the second one.", "The waveform for Nimbus broke."] {
            precondition(SubjectRecall.resolve(q, entries: one, semantic: misleading).links.isEmpty)
        }
        precondition(SubjectRecall.resolve(feature, entries: [review], semantic: .unavailable).links.isEmpty)
        print("Implicit, ambiguous, conflicting, multi-subject and ungrounded reference checks passed.")
    }

    @MainActor static func privacy() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let memory = StreamMemory(directory: directory, defaults: defaults)
        let query = "I would like to get stronger by lifting weights every morning."
        let now = Date()
        let entry = Entry(id: UUID(), date: now, kind: .goal, words: "I want to build muscle at the gym.")
        memory.enable()
        let token = memory.generation!
        memory.remember(entry, token: token)
        func start(_ message: String, excluded: Set<UUID> = [], date: Date = now) {
            memory.compareRecall(message, token: token, excluding: excluded, current: [], now: date)
        }
        start(query)
        await memory.comparison.waitForComparison()
        precondition(memory.comparison.latest?.eligible == 1)
        precondition(memory.entries == [entry])
        for date in [now.addingTimeInterval(-1), entry.expires] {
            start(query, date: date)
            await memory.comparison.waitForComparison()
            precondition(memory.comparison.latest?.semantic == .noCandidates)
        }
        start(query, excluded: [entry.id])
        await memory.comparison.waitForComparison()
        precondition(memory.comparison.latest?.semantic == .noCandidates)
        start("Keep this private")
        await memory.comparison.waitForComparison()
        precondition(memory.comparison.latest == nil)
        start(query)
        precondition(memory.edit(entry.id, words: "A revised training goal"))
        await Task.yield()
        precondition(memory.comparison.latest == nil)
        start(query)
        precondition(memory.forget(entry.id))
        precondition(memory.comparison.latest == nil)
        memory.remember(entry, token: token)
        start(query)
        memory.disable()
        memory.enable()
        start(query)
        await memory.comparison.waitForComparison()
        precondition(memory.comparison.latest == nil && memory.entries.isEmpty)
        print("Permission, privacy, expiry, edit, deletion and opt-out checks passed.")
    }

    @MainActor static func main() async throws {
        precondition(SemanticRecall.cosine([1,0], [0,1]) == 0)
        precondition(SemanticRecall.cosine([2,0], [1,0]) == 1)
        precondition(SemanticRecall.cosine([0], [0]) == nil)
        precondition(SemanticRecall.cosine([1], [1,2]) == nil)
        relationships()
        try await privacy()
        try await automaticChecks()
        try await reviewChecks(live: CommandLine.arguments.contains("--live-recall-12"))
        let engine = SemanticRecall()
        let people = try JSONDecoder().decode([Person].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        try await shortlistChecks(people)
        await digestChecks(people)
        var n = 0, comparisons = 0, targets = 0, keywords = 0, semantic = 0, both = 0, uncovered = 0
        var changes = 0, keywordChanges = 0, meaningChanges = 0
        var subjectHits = 0, subjectNoise = 0, subjectChanges = 0
        var wrong = [0, 0, 0], returned = [0, 0, 0]
        var extra = 0, extraGood = 0
        var negatives = 0, forced = 0, keywordNoise = 0
        for person in people {
            var history: [(Entry, Capture)] = []
            for turn in person.entries {
                n += 1
                // Same fictional history as the Luna comparison. Four recent turns are already visible.
                guard !turn.expected.contains(where: { $0.kind == "Private" }),
                      StreamMemory.permitsMemory(turn.words) else { continue }
                let older = Array(history.dropLast(4).reversed())
                let records = older.map { $0.0 }
                let direct = StreamMemory.rankedIDs(records.map { ($0.id, $0.words) }, for: turn.words)
                let (result, subjects) = await engine.compare(turn.words, entries: records)
                let links = subjects.links.map(\.id)
                let nearest: [SemanticRecall.Match]
                if case let .ranked(matches, _) = result {
                    nearest = matches
                    comparisons += 1
                } else { nearest = [] }
                let gold = Set(older.filter { !$0.1.topics.isDisjoint(with: turn.topics) }.map { $0.0.id })
                for (i, ids) in [direct, nearest.map(\.id), links].enumerated() {
                    returned[i] += ids.count
                    wrong[i] += ids.filter { !gold.contains($0) }.count
                }
                if !gold.isDisjoint(with: links) { subjectHits += 1 }
                if gold.isEmpty && !links.isEmpty { subjectNoise += 1 }
                let k = !gold.isDisjoint(with: direct)
                let s = !gold.isDisjoint(with: nearest.map(\.id))
                for prior in turn.expected.compactMap(\.replacesDay) {
                    if let id = older.first(where: { $0.1.day == prior })?.0.id {
                        changes += 1
                        if links.contains(id) { subjectChanges += 1 }
                        if direct.contains(id) { keywordChanges += 1 }
                        if nearest.contains(where: { $0.id == id }) { meaningChanges += 1 }
                    }
                }
                if direct.isEmpty {
                    extra += nearest.count
                    extraGood += nearest.filter { gold.contains($0.id) }.count
                }
                if !gold.isEmpty {
                    targets += 1
                    if k { keywords += 1 }
                    if s { semantic += 1 }
                    if k && s { both += 1 }
                    if nearest.isEmpty { uncovered += 1 }
                } else if !records.isEmpty {
                    negatives += 1
                    if !nearest.isEmpty { forced += 1 }
                    if !direct.isEmpty { keywordNoise += 1 }
                }
                if !records.isEmpty {
                    func day(_ id: UUID) -> Int { older.first { $0.0.id == id }!.1.day }
                    let ranked = nearest.map { "\(day($0.id))@\(String(format: "%.3f", $0.score))" }
                    print(person.name, turn.day, "target", gold.map(day).sorted(), "keyword", direct.map(day), "nearest", ranked, "subjects", links.map(day))
                }
                history.append((Entry(id: UUID(), date: .now, kind: .discussion, words: turn.words), turn))
            }
        }
        precondition(n == 72)
        print("Subjects", subjectHits, "noise", subjectNoise, "decisions", subjectChanges)
        print("Keyword, nearest, subjects returned", returned, "off topic", wrong)
        print("captures", n, "ranked", comparisons, "older targets", targets, "keyword", keywords,
              "semantic", semantic, "both", both, "union", keywords+semantic-both, "unavailable on targets", uncovered)
        print("Older decisions", changes, "keyword", keywordChanges, "nearest", meaningChanges)
        print("Additional candidates if used when keywords miss", extra, "same subject", extraGood)
        print("No older target", negatives, "keyword returned", keywordNoise, "nearest returned", forced)
    }
}

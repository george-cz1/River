import Foundation

extension RecallChecks {
    static func digestChecks(_ people: [Person]) async {
        let now = Date()
        func entry(_ day: Int, _ text: String, _ kind: StreamMemory.Kind = .decision) -> Entry {
            Entry(id: UUID(), date: now.addingTimeInterval(Double(day - 30) * 86400), kind: kind, words: text)
        }
        func preview(_ sources: [Entry]) async -> MemoryDigest {
            await MemoryDigest.build(sources, revision: UUID(), now: now)
        }
        var permanent = entry(1, "I teach music.", .role)
        permanent.fromProfile = true
        var exception = entry(29, "This week I work evenings.", .routine)
        exception.until = now.addingTimeInterval(120)
        let mixed = await preview([permanent, entry(10, "A second idea.", .idea), exception])
        precondition(mixed.expires == exception.until)
        let original = entry(1, "The Atlas launch is on Monday.")
        let parallel = entry(2, "Atlas will use a green logo.")
        let change = entry(5, "The Atlas launch is Tuesday instead of Monday.")
        let followUp = entry(8, "The Atlas launch is Wednesday instead of Tuesday.")
        let uncertain = entry(9, "Maybe the Atlas launch should be Friday instead of Wednesday.")
        let focus = entry(3, "My main project is Atlas.", .project)
        let idea = entry(4, "An Atlas sticker could be fun.", .idea)
        let all = [followUp, original, parallel, change, uncertain, focus, idea]
        let snapshot = await preview(all)
        precondition(snapshot.previous == [change.id: original.id, followUp.id: change.id])
        let current = snapshot.sections.flatMap(\.decisions)
        precondition(Set(current) == [parallel.id, followUp.id])
        precondition(snapshot.sections.flatMap(\.pending) == [uncertain.id])
        precondition(snapshot.sections.compactMap(\.focus) == [focus.id])
        precondition(snapshot.sections.compactMap(\.idea) == [idea.id])
        let missing = await preview([change, followUp])
        precondition(missing.previous.isEmpty && missing.sections.flatMap(\.pending).count == 2)
        let unrelated = entry(2, "The Beacon launch is on Monday.")
        let wrong = await preview([unrelated, change])
        precondition(wrong.previous.isEmpty)
        let ambiguous = await preview([original, unrelated, entry(5, "The launch is on Tuesday instead of Monday.")])
        precondition(ambiguous.previous.isEmpty)
        let weekday = await preview([original, entry(3, "The Atlas picnic is Tuesday instead of Monday.")])
        precondition(weekday.previous.isEmpty)
        let fact = entry(4, "The Atlas draft is due on the 15th.", .discussion)
        let correction = entry(7, "The Atlas draft is due on the 22nd, not the 15th.", .discussion)
        let schedule = await preview([fact, correction])
        precondition(schedule.previous[correction.id] == fact.id)
        let privateOnly = await preview([entry(1, "Keep this private. The draft is due today.")])
        precondition(privateOnly.sections.isEmpty)
        let oldDay = entry(1, "We hold choir practice on Mondays.")
        let connection = entry(2, "I discussed choir practice with Maria.", .discussion)
        let follow = entry(4, "Maria confirmed Tuesdays instead of Mondays.")
        let linked = await preview([oldDay, connection, follow])
        precondition(linked.previous[follow.id] == oldDay.id && linked.supporting[follow.id] == connection.id)
        let disconnected = await preview([oldDay, follow])
        precondition(disconnected.previous.isEmpty)
        let expired = await preview([entry(0, original.words), change, entry(31, followUp.words)])
        precondition(expired.previous.isEmpty && expired.sections.flatMap(\.pending) == [change.id])
        let edited = await preview([entry(1, "The Atlas launch is on Saturday."), change])
        precondition(edited.previous.isEmpty)
        print("Digest history, ambiguity, parallel decisions, edits, expiry and removal checks passed.")
        // Isolate revision tracking. Feed hand-labeled kinds, never topics or replacement IDs.
        var correct = 0, wrongCount = 0, expected = 0
        for person in people {
            var timeline = [Entry]()
            var days = [UUID: Int]()
            for turn in person.entries {
                guard let label = turn.expected.first, label.kind != "Private",
                      StreamMemory.permitsMemory(turn.words) else { continue }
                let kind: StreamMemory.Kind = label.kind == "Decision" ? .decision : label.kind == "Idea" ? .idea : .discussion
                let row = entry(turn.day, turn.words, kind)
                days[row.id] = turn.day
                timeline.append(row)
                let result = await preview(timeline)
                let actual = result.previous[row.id].flatMap { days[$0] }
                if let old = label.replacesDay {
                    expected += 1
                    if actual == old { correct += 1 }
                    print("Revision", person.name, turn.day, "expected", old, "found", actual.map(String.init) ?? "unresolved")
                }
                if actual != nil && actual != label.replacesDay { wrongCount += 1 }
            }
        }
        print("Digest correct", correct, "of", expected, "unexpected replacements", wrongCount)
        precondition(expected == 5 && wrongCount == 0)
    }
}

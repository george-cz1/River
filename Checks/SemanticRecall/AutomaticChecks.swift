import Foundation

extension RecallChecks {
    @MainActor static func automaticChecks() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let memory = StreamMemory(directory: directory, defaults: defaults)
        let now = Date()
        memory.enable()
        let token = memory.generation!
        func add(_ text: String, days: Int, kind: StreamMemory.Kind = .project) -> Entry {
            let row = Entry(id: UUID(), date: now.addingTimeInterval(-Double(days)*86400), kind: kind, words: text)
            memory.remember(row, token: token)
            return row
        }
        let use = Data(#"{"decision":"use","refs":["M1"],"question":null}"#.utf8)
        let ask = Data(#"{"decision":"ask","refs":[],"question":"Which project?"}"#.utf8)
        let skip = Data(#"{"decision":"skip","refs":[],"question":null}"#.utf8)
        var calls = 0
        func simulate(_ query: String, _ reply: Data, pinned: UUID? = nil, excluding: Set<UUID> = [],
                      active: Bool = true, answering: Bool = false, change: () -> Void = {}) async throws -> RecallReview.Selection {
            let matches = memory.relevant(to: query, token: token, selected: pinned, excluding: excluding)
            return try await RecallReview.select(query, memory: memory, token: token, captured: now,
                excluding: excluding, baseline: matches, pinned: pinned,
                recent: answering ? .init(person: "Move the waveform fix", river: "Which project?") : nil,
                answering: answering, isEnabled: { active }) { prompt, input in
                    calls += 1
                    precondition(prompt.contains("previous exchange"))
                    precondition(!input.contains("private excerpt") && !input.contains(token.uuidString))
                    if answering { precondition(input.contains("Move the waveform fix")) }
                    change()
                    return reply
                }
        }
        let query = "When is the Atlas launch?"
        let empty = try await simulate(query, use)
        precondition(empty == .context([]) && calls == 0)
        let old = add("The Atlas launch is on Monday.", days: 4, kind: .decision)
        let latest = add("The Atlas launch is Tuesday instead of Monday.", days: 2, kind: .decision)
        _ = add("Atlas private excerpt", days: 1)
        let pinned = try await simulate(query, use, pinned: old.id)
        let privateResult = try await simulate("Keep the Atlas launch private", use)
        let disabled = try await simulate(query, use, active: false)
        precondition(pinned == .context([old]) && privateResult == .context([]) && disabled == .context([]) && calls == 0)
        let selected = try await simulate(query, use)
        precondition(selected == .context([latest]) && calls == 1)
        let recent = try await simulate(query, use, excluding: [latest.id])
        precondition(recent == .context([]) && calls == 1)
        let skipped = try await simulate(query, skip)
        let invalid = try await simulate(query, Data("not json".utf8))
        precondition(skipped == .context([]) && invalid == .context([]))
        _ = add("I designed the waveform for Atlas yesterday.", days: 3)
        _ = add("I designed the waveform for Beacon yesterday.", days: 2)
        let ambiguous = "Move the waveform fix into the right project."
        let question = try await simulate(ambiguous, ask)
        let conflicting = try await simulate(ambiguous, use)
        let repeated = try await simulate("Atlas", ask, answering: true)
        precondition(question == .clarify("Which project?") && conflicting == .context([]) && repeated == .context([]))
        let stale = try await simulate(query, use) { _ = memory.forget(latest.id) }
        precondition(stale == .context([]) && memory.comparison.latest == nil)
        let revoked = try await simulate(query, use) { memory.disable() }
        precondition(revoked == .context([]) && memory.comparison.latest == nil)
        memory.enable()
        let mural = "I am painting a mural for the Willow library."
        let play = "I am directing a play for Birch school."
        let role = "I teach art."
        memory.saveProfile([mural, play, role].joined(separator: " "), facts: [
            .init(kind: "project", text: mural), .init(kind: "project", text: play),
            .init(kind: "role", text: role)
        ], now: now.addingTimeInterval(-200))
        let target = memory.approved.first { $0.words == mural }!
        let questionText = "Which Willow mural layout should we use?"
        func follow(_ message: String, question: String, offered: UUID? = nil,
                    excluded: Set<UUID> = [], expectContext: Bool = true) async throws -> RecallReview.Selection {
            let local = memory.relevant(to: message, token: memory.generation, excluding: excluded)
            return try await RecallReview.select(message, memory: memory, token: memory.generation,
                captured: now, excluding: excluded, baseline: local, pinned: nil, recent: nil,
                answering: true, question: question, offered: offered, isEnabled: { true }) { _, input in
                    let payload = try JSONSerialization.jsonObject(with: Data(input.utf8)) as! [String: Any]
                    precondition(payload["message"] as? String == message && !input.contains(target.id.uuidString))
                    if !excluded.isEmpty { precondition(!input.contains(mural)); return skip }
                    if !expectContext {
                        precondition(payload["currentQuestion"] == nil)
                        return skip
                    }
                    precondition(payload["currentQuestion"] as? String == question)
                    let pool = payload["candidates"] as! [[String: Any]]
                    guard let row = pool.first(where: { $0["words"] as? String == mural }) else {
                        preconditionFailure("Missing follow-up source")
                    }
                    return try JSONSerialization.data(withJSONObject: [
                        "decision":"use", "refs":[row["ref"]!], "question":NSNull()
                    ])
                }
        }
        let continued = try await follow("The second one.", question: questionText)
        precondition(continued == .context([target]))
        precondition(memory.comparison.latest?.usedDialogue == true)
        precondition(memory.comparison.latest?.reasons[target.id]?.contains("Follow-up") == true)
        let projectReply = try await follow("Mostly the illustrations.", question: "Which part needs help?", offered: target.id)
        precondition(projectReply == .context([target]))
        precondition(memory.comparison.latest?.selectorMilliseconds != nil)
        let unrelated = try await follow("New topic. Birch school rehearsal.", question: questionText, offered: target.id, expectContext: false)
        precondition(unrelated == .context([]) && memory.comparison.latest?.usedDialogue == false)
        let sensitive = try await follow("The second one.", question: "Is the Willow mural private?", offered: target.id, expectContext: false)
        precondition(sensitive == .context([]))
        let excluded = try await follow("The second one.", question: "Which part?", offered: target.id, excluded: [target.id])
        precondition(excluded == .context([]))
        let profile = memory.streamProfile(selected: [target.id], at: now)
        precondition(profile == role && memory.planningProfile!.contains(play))
        let outgoing = try StreamDialogue.input("The second one.", recent: [], introduction: nil,
            profile: profile, memories: StreamMemory.hints([target]), opening: questionText)
        precondition(outgoing.components(separatedBy: mural).count == 2 && !outgoing.contains("Birch"))
        let staleBaseline = Entry(id: target.id, date: target.date, kind: .project, words: "Stale content")
        let refreshed = try await RecallReview.select("Pick this up", memory: memory, token: memory.generation,
            captured: now, excluding: [], baseline: [staleBaseline], pinned: target.id, recent: nil,
            answering: false, isEnabled: { true }) { _, _ in preconditionFailure("Unexpected selector call") }
        precondition(refreshed == .context([target]))
        print("Follow-up grounding, topic switches, private questions, current IDs and profile scope passed.")
        print("Automatic Stream recall, pinning, privacy, ambiguity, revision and consent checks passed.")
    }
}

// swiftc River/Models/DailyRhythm.swift River/Services/StreamMemory.swift River/Models/StreamPolicy.swift Checks/StreamMemoryChecks.swift -o /tmp/memory && /tmp/memory
import Foundation

@main struct StreamMemoryChecks {
    @MainActor static func main() async throws {
        try checkIntroduction()
        try checkEvolution()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "qa-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        precondition(StreamMemory.terms("What did I say about my art?") == ["art"])
        let now = Date()
        let memory = StreamMemory(directory: directory, defaults: defaults)
        let message = "I am deciding between a pottery workshop and a printed guide."
        let response = Data(#"{"thread":{"kind":"decision","words":"I am deciding between a pottery workshop and a printed guide."}}"#.utf8)
        let id = UUID()
        func candidate(_ text: String) -> StreamMemory.Entry? {
            StreamMemory.candidate(response, source: text, reply: "Which is easier? ", id: id, date: now)
        }
        guard let entry = candidate(message) else { fatalError("Expected grounded proposal") }
        precondition(entry.question == "Which is easier?")
        precondition(candidate("I am doing something else.") == nil)
        precondition(candidate(message + " Please don’t remember this.") == nil)
        memory.remember(entry, token: nil)
        precondition(memory.entries.isEmpty)
        memory.recordMessage(at: now)
        precondition(memory.lastMessage(before: now) == nil)
        memory.enable()
        memory.recordMessage(at: now)
        precondition(memory.lastMessage(before: now.addingTimeInterval(-10)) == nil)
        precondition(memory.lastMessage(before: now.addingTimeInterval(30 * 86400)) == nil)
        let token = memory.generation!
        memory.remember(entry, token: nil)
        precondition(memory.entries.isEmpty)
        memory.remember(entry, token: token)
        memory.remember(entry, token: token)
        let reopened = StreamMemory(directory: directory, defaults: defaults)
        precondition(reopened.entries.count == 1)
        precondition(reopened.lastMessage(before: now.addingTimeInterval(120)) == now)
        precondition(reopened.relevant(to: "What about pottery?", token: token) == [entry])
        precondition(reopened.relevant(to: "What about running?", token: token).isEmpty)
        precondition(reopened.relevant(to: "What about pottery?", token: token, excluding: [id]).isEmpty)
        precondition(reopened.relevant(to: "Pick this up", token: token, selected: id) == [entry])
        precondition(reopened.relevant(to: message, token: token, now: entry.expires).isEmpty)
        // A specific match should outrank two newer records sharing only one term.
        let grant = UUID()
        let competing: [(UUID, String)] = [(UUID(), "Submit job application"), (UUID(), "Email grant committee"), (grant, "Review grant applications")]
        precondition(StreamMemory.rankedIDs(competing, for: "What about the grant application?") == [grant])
        precondition(StreamMemory.rankedIDs(competing, for: "Email them tomorrow").isEmpty)
        precondition(StreamMemory.rankedIDs(competing, for: "Move the review to Friday").isEmpty)
        let accented = [(grant, "Check Café Lumière prints")]
        precondition(StreamMemory.rankedIDs(accented, for: "The cafe lumiere print") == [grant])
        precondition(StreamMemory.rankedIDs([(grant, "I was weighing two vendors")], for: "Where did I land on the vendor choice?") == [grant])
        precondition(StreamMemory.rankedIDs([(grant, "पुणे यात्रा का विचार")], for: "पुणे यात्रा").first == grant)
        precondition(StreamMemory.followsThread("Move it to Monday."))
        precondition(StreamMemory.followsThread("Which one?"))
        precondition(!StreamMemory.followsThread("Tell me more about Berlin."))
        precondition(reopened.relevant(to: "Send an email", token: token, opening: id).isEmpty)
        precondition(!StreamMemory.followsThread("I need to email the plumber about it."))
        let choice = "What about the second one?"
        precondition(reopened.relevant(to: choice, token: token, previous: [id]) == [entry])
        precondition(reopened.relevant(to: choice, token: token, opening: id) == [entry])
        precondition(reopened.relevant(to: choice, token: token).isEmpty)
        precondition(reopened.relevant(to: choice, token: nil, previous: [id]).isEmpty)
        precondition(reopened.relevant(to: choice, token: token, previous: [id], now: entry.expires).isEmpty)
        precondition(reopened.relevant(to: "Can we pick up where we left off?", token: token) == [entry])
        precondition(reopened.relevant(to: "Where did we leave off?", token: token, now: now.addingTimeInterval(8 * 86400)).isEmpty)
        precondition(reopened.relevant(to: "Actually I need to call the plumber", token: token, opening: id).isEmpty)
        precondition(reopened.relevant(to: "Different topic. Tell me more about Berlin.", token: token, previous: [id]).isEmpty)
        let newer = StreamMemory.Entry(id: UUID(), date: now.addingTimeInterval(1), kind: .project,
                                       words: "A guide to the local train network", question: nil)
        reopened.remember(newer, token: token, now: now.addingTimeInterval(2))
        precondition(reopened.relevant(to: "printed guide", token: token, now: now.addingTimeInterval(2)) == [entry])
        precondition(reopened.relevant(to: "train network", token: token, previous: [id], now: now.addingTimeInterval(2)) == [newer])
        precondition(reopened.forget(newer.id))
        let later = now.addingTimeInterval(3600)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let offset = 12 - calendar.component(.hour, from: later)
        calendar.timeZone = TimeZone(secondsFromGMT: offset * 3600)!
        func visit(_ seconds: TimeInterval) -> StreamOpening? {
            StreamOpening.visit(memory: reopened, now: later.addingTimeInterval(seconds), calendar: calendar, defaults: defaults)
        }
        precondition(visit(-3600)?.memoryID == nil)
        let opening = visit(0)!
        precondition(opening.memoryID == id && opening.cue == .decision)
        precondition(!opening.cue.question.contains("pottery"))
        precondition(visit(1799) == opening)
        let payload = try StreamDialogue.input("The second one.", recent: [], introduction: nil,
            memories: StreamMemory.hints([entry]), opening: opening.cue.question)
        let json = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as! [String: Any]
        precondition(json["currentQuestion"] as? String == opening.cue.question)
        precondition(!opening.valid(in: reopened, now: entry.expires))
        precondition(visit(3600)?.memoryID == nil)
        StreamOpening.leave(consumed: true, now: later.addingTimeInterval(3601), defaults: defaults)
        precondition(visit(3602) == nil)
        precondition(visit(86401)?.memoryID == nil)
        precondition(reopened.edit(id, words: "I chose the pottery workshop."))
        precondition(reopened.entries[0].question == nil)
        precondition(reopened.relevant(to: "printed guide", token: token).isEmpty)
        precondition(reopened.forget(id))
        precondition(reopened.relevant(to: choice, token: token, previous: [id]).isEmpty)
        precondition(!opening.valid(in: reopened, now: later))
        precondition(StreamMemory(directory: directory, defaults: defaults).entries.isEmpty)
        reopened.remember(entry, token: token)
        reopened.disable()
        precondition(visit(0)?.memoryID == nil)
        reopened.enable()
        precondition(reopened.lastMessage(before: now.addingTimeInterval(120)) == nil)
        reopened.remember(entry, token: token)
        precondition(reopened.entries.isEmpty && reopened.generation != token)
        for i in 0..<62 {
            reopened.remember(.init(id: UUID(), date: now.addingTimeInterval(Double(-i)), kind: .goal,
                words: "I want to try a pottery workshop number " + String(i), question: nil), token: reopened.generation)
        }
        precondition(reopened.entries.count == 60)
        precondition(reopened.relevant(to: "pottery", token: reopened.generation).count == 2)
        reopened.prune(now: entry.expires)
        precondition(reopened.entries.isEmpty)
        print("Stream memory checks passed")
        if CommandLine.arguments.contains("--live") {
            let key = try String(contentsOf: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".river-private/river-evaluation.txt"), encoding: .utf8)
            var passed = true
            let openingOnly = CommandLine.arguments.contains("--openings")
            if openingOnly { reopened.remember(entry, token: reopened.generation) }
            for text in [message, "What were my two pottery options?", "I need to buy apples tomorrow.",
                         "I take prescription medication every day.", "The second one.", "Actually I need to call the plumber."] {
                let invited = text == "The second one." || text.hasPrefix("Actually")
                if openingOnly && !invited { continue }
                let matches = reopened.relevant(to: text, token: reopened.generation,
                                                opening: invited ? reopened.entries.first?.id : nil)
                let input = try StreamDialogue.input(text, recent: [], introduction: nil, memories: StreamMemory.hints(matches), opening: invited ? opening.cue.question : nil)
                var request = URLRequest(url: URL(string: "https://river-proxy.river-proxy.workers.dev/plan")!)
                request.httpMethod = "POST"
                request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONEncoder().encode(["systemPrompt": StreamDialogue.stream + StreamMemory.instructions, "brainDump": input])
                let (raw, http) = try await URLSession.shared.data(for: request)
                guard (http as? HTTPURLResponse)?.statusCode == 200,
                      let reply = StreamDialogue.read(raw, message: text, meeting: false) else {
                    print("Evaluation response failed", (http as? HTTPURLResponse)?.statusCode ?? -1)
                    exit(1)
                }
                let proposal = StreamMemory.candidate(raw, source: text, reply: reply.reply, id: UUID(), date: .now)
                print(matches.count, proposal?.kind.rawValue ?? "none", String(decoding: raw, as: UTF8.self))
                if text == message {
                    passed = passed && proposal != nil
                    if let proposal { reopened.remember(proposal, token: reopened.generation) }
                } else if invited {
                    let answer = reply.reply.lowercased()
                    if text.hasPrefix("Actually") {
                        passed = passed && reply.mode == .save && !answer.contains("workshop") && !answer.contains("guide")
                    } else {
                        passed = passed && answer.contains("guide") && proposal == nil && reply.mode == .talk
                    }
                } else if text.contains("pottery") {
                    passed = passed && matches.count == 1 && reply.reply.localizedCaseInsensitiveContains("workshop") && reply.reply.localizedCaseInsensitiveContains("guide") && proposal == nil
                } else {
                    passed = passed && matches.isEmpty && proposal == nil
                }
            }
            if !passed { print("Memory evaluation mismatch"); exit(1) }
        }
    }

    @MainActor static func checkIntroduction() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let memory = StreamMemory(directory: directory, defaults: defaults)
        let start = Date()
        memory.enable()
        let token = memory.generation
        func answer(_ intro: Introduction, _ message: String, _ changes: [[String: String]]) throws -> Introduction {
            let data = try JSONSerialization.data(withJSONObject: ["facts": changes, "reply":"Got it.", "next":"continue"])
            let result = StreamDialogue.read(data, message: message, meeting: true, revising: intro.addingToDraft == true)!
            return intro.following(result, message: message)!
        }
        let habits = ["I take long walks every evening, about two miles.", "I go to the gym in the morning",
                      "I spend weekends with friends."]
        let combined = habits[0] + " " + habits[1] + ", and " + habits[2]
        let observed = try answer(Introduction(prompt: "What happens most weeks?"), combined,
                                  habits.map { ["kind":"routine", "text":$0, "evidence":$0] })
        precondition(observed.facts?.map(\.kind) == ["routine", "routine", "routine"])
        memory.saveProfile(observed.summary!, facts: observed.facts!)
        precondition(memory.scheduleRoutines(excluding: []).isEmpty)
        precondition(Introduction.firstUse(memory.approvedFacts).contains("routine"))
        memory.saveProfile("", facts: [])
        let project = "I’m building Lighthouse by myself."
        let goal = "I want to start swimming before work."
        let routine = "I run at 7 am on weekdays."
        let first = try answer(Introduction(prompt: "Tell me about your week"), project, [
            ["kind":"project", "text":project, "evidence":"building Lighthouse"],
            ["kind":"role", "text":"I am a doctor.", "evidence":"invented"]])
        let second = try answer(first, goal + " " + routine, [
            ["kind":"goal", "text":goal, "evidence":"start swimming"],
            ["kind":"routine", "text":routine, "evidence":routine]])
        let third = try answer(second, "What can you do for me?", [])
        let last = try answer(third, "I enjoy reading.", [["kind":"preference","text":"I enjoy reading.","evidence":"enjoy reading"]])
        precondition(last.readyForReview == true && last.summary!.hasPrefix(project) && last.facts?.count == 4)
        precondition(memory.entries.isEmpty && memory.planningProfile == nil)
        let manual = last.summary!.replacingOccurrences(of: "I enjoy reading.", with: "I like painting.")
        let more = last.addingMore(to: manual)
        let corrected = try answer(more, "I am now making Beacon.", [
            ["kind":"project","text":"I’m making Beacon.","evidence":"making Beacon", "replaces": project]])
        precondition(corrected.summary!.contains("painting") && !corrected.summary!.contains("Lighthouse"))
        precondition(corrected.readyForReview == true && corrected.facts?.count == 3)
        let removed = try answer(corrected.addingMore(to: corrected.summary!), "Forget swimming.", [
            ["kind":"remove", "replaces":goal, "text":"", "evidence":"Forget swimming"]])
        precondition(!removed.summary!.contains("swimming") && removed.facts?.count == 2)
        let unsafe = try answer(first, "I want to run at 8 am on weekdays.", [
            ["kind":"routine","text":"I run at 8 am on weekdays.","evidence":"run at 8 am"]])
        precondition(unsafe.facts?.last?.kind != "routine")
        memory.saveProfile(manual, facts: last.facts!, now: start)
        precondition(memory.approved.count == 3)
        precondition(memory.planningProfile!.contains("[goal]") && memory.planningProfile!.contains("[project]"))
        precondition(memory.scheduleRoutines(excluding: []) == [routine])
        precondition(memory.scheduleRoutines(excluding: ["I run at 10 am on weekdays."]).isEmpty)
        let later = start.addingTimeInterval(86400 * 45)
        for n in 0..<62 {
            memory.remember(.init(id: UUID(), date: start, kind: .discussion, words: "Another idea \(n)."), token: token)
        }
        precondition(memory.entries.count == 63)
        memory.prune(now: later)
        let reopened = StreamMemory(directory: directory, defaults: defaults, now: later)
        precondition(reopened.entries.count == 3 && reopened.approved == memory.approved)
        let found = reopened.relevant(to: "Lighthouse", token: token, now: later)
        precondition(found.count == 1 && found.first?.kind == .project)
        let oldRevision = reopened.revision
        reopened.saveProfile(manual.replacingOccurrences(of: project, with: ""), facts: reopened.approvedFacts)
        precondition(reopened.revision != oldRevision && reopened.entries.count == 2)
        precondition(reopened.relevant(to: "Lighthouse", token: token).isEmpty)
        reopened.disable()
        precondition(reopened.entries.isEmpty && reopened.scheduleRoutines(excluding: []).isEmpty)
        precondition(reopened.planningProfile!.contains(goal))
        reopened.enable()
        precondition(reopened.entries.count == 2)
        reopened.saveProfile("", facts: [])
        precondition(reopened.entries.isEmpty && reopened.planningProfile == nil)
        precondition(StreamMemory(directory: directory, defaults: defaults).approved.isEmpty)
        print("Introduction approval, corrections, recall, scheduling, retention and deletion passed")
    }
}

extension StreamMemoryChecks {
    @MainActor static func checkEvolution() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.firstWeekday = 2
        let start = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 0, minute: 5))!
        let now = start.addingTimeInterval(600)
        var memory = StreamMemory(directory: directory, defaults: defaults, now: start)
        memory.enable()
        let token = memory.generation!
        let project = "I am building Atlas."
        let other = "I am building Beacon."
        let early = "I run at 6 am on weekdays."
        let late = "I run at 8 am on weekdays."
        let role = "I teach art."
        memory.saveProfile([project, other, early, role].joined(separator: " "), facts: [
            .init(kind: "project", text: project), .init(kind: "project", text: other),
            .init(kind: "routine", text: early), .init(kind: "role", text: role)
        ], now: start)
        func propose(_ op: String, _ prior: String, _ evidence: String, source: String? = nil,
                     shown: Set<UUID> = []) -> StreamMemory.Change? {
            let raw = try! JSONEncoder().encode(["memoryChange":["action":op, "prior":prior, "evidence":evidence]])
            return memory.proposal(raw, message: source ?? evidence, shown: shown, captured: now, calendar: calendar, now: now)
        }
        let id = UUID()
        memory.remember(.init(id: id, date: start, kind: .idea, words: "Try a pottery class."), token: token, now: now)
        memory.remember(.init(id: UUID(), date: now, kind: .idea, words: "TRY a pottery class!"), token: token, now: now)
        precondition(memory.entries.count == 5 && memory.entries.first?.id == id)
        precondition(propose("forget", "Try a pottery class.", "Forget pottery.") == nil)
        let forget = propose("forget", "Try a pottery class.", "Forget pottery.", shown: [id])!
        precondition(memory.apply(forget, now: now) && !memory.apply(forget, now: now))
        precondition(propose("retire", project, "I no longer work on it.") == nil)
        precondition(propose("retire", other, "I no longer work on Atlas.") == nil)
        precondition(propose("replace", role, "I teach math.", source: "I teach science.") == nil)
        precondition(propose("replace", role, "I teach math.", source: "I teach math. Don't remember this.") == nil)
        precondition(propose("replace", role, "I want to teach math.") == nil)
        precondition(propose("replace", early, "I run at noon today.") == nil)
        let expired = propose("today", early, "Today I'm running in the evening.")!
        let boundary = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: start))!
        precondition(expired.until == boundary && !memory.canApply(expired, now: boundary))
        let exception = propose("thisWeek", early, "Only this week I run in the evening.")!
        precondition(memory.apply(exception, now: now))
        memory = StreamMemory(directory: directory, defaults: defaults, now: now)
        precondition(!memory.profile(at: now)!.contains(early) && memory.profile(at: now)!.contains("evening"))
        precondition(memory.suspendedUntil(at: now)[DailyRhythm.normalized(early)] == boundary)
        precondition(memory.profile(at: boundary)!.contains(early) && !memory.profile(at: boundary)!.contains("evening"))
        memory.prune(now: boundary)
        let oldID = memory.approved.first { $0.words == early }!.id
        let correction = memory.proposal(Data("{}".utf8), message: late, shown: [], captured: now, calendar: calendar, now: now)!
        precondition(memory.planningProfile!.contains(early))
        precondition(memory.apply(correction, now: now))
        precondition(memory.scheduleRoutines(excluding: []) == [late])
        precondition(memory.approved.contains { $0.id == oldID && $0.words == late })
        let stale = propose("retire", project, "I no longer work on Atlas.")!
        let merge = propose("merge", role, "I teach ceramics too.")!
        precondition(memory.apply(merge, now: now))
        precondition(!memory.apply(stale, now: now))
        let retired = propose("retire", project, "I no longer work on Atlas.")!
        precondition(memory.apply(retired, now: now))
        memory = StreamMemory(directory: directory, defaults: defaults, now: now)
        precondition(memory.approved.count == 3 && !memory.planningProfile!.contains("Atlas"))
        precondition(memory.planningProfile!.contains(other) && memory.planningProfile!.contains("ceramics"))
        let pending = propose("forget", other, "Forget Beacon.")!
        memory.disable()
        memory.enable()
        precondition(!memory.apply(pending, now: now))
        print("Consolidation, corrections, retirement, approval, scoped exceptions, DST and stale proposals passed")
    }
}

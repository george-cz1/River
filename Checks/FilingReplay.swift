import Foundation
import SwiftData

/// Start at the filing boundary. The scenario supplies the candidates and captured items.
/// The app decides whether to apply the scripted answer. Only persisted links count.
@MainActor enum FilingReplay {
    static func run() throws {
        try StreamFilingChecks.main()
        for held in [false, true] {
            let cases = scenarios.filter { $0.heldOut == held }
            for s in cases {
                try check(s, shuffled: false, answer: oracle(s))
                try check(s, shuffled: true, answer: oracle(s))
                try check(s, shuffled: true, answer: lazy(s))
                try check(s, shuffled: true, answer: silent(s))
                try check(s, shuffled: true, answer: eager(s))
            }
            let items = cases.reduce(0) { $0 + $1.expect.count }
            print("Persistence replay passed (\(held ? "held out" : "practice")): \(cases.count) cases, \(items) items, five variants each")
        }
    }

    static func check(_ s: Scenario, shuffled: Bool, answer: [String: Any]) throws {
        let schema = Schema([Project.self, FocusTask.self, JournalEntry.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let store = try ModelContainer(for: schema, configurations: [config])
        let db = store.mainContext
        db.autosaveEnabled = false
        let handles = s.shown.keys.sorted()
        var refs = StreamFiling()
        var original = [UUID: String]()
        var translated = [String: String]()
        for (index, handle) in handles.enumerated() {
            let p = Project(id: UUID(), name: s.shown[handle]!)
            db.insert(p)
            let current = handles[shuffled ? handles.count - index - 1 : index]
            refs.projects[current] = .init(id: p.id, name: p.name, parent: nil, reason: s.because[handle])
            original[p.id] = handle
            translated[handle] = current
        }

        // Keep fixture identities separate from the positions of the incoming records.
        let tasks = s.tasks.map { FocusTask(title: $0) }
        let notes = s.thoughts.map { JournalEntry(text: $0, type: ThoughtType(rawValue: s.thoughtType)!) }
        for task in tasks { db.insert(task) }
        for note in notes { db.insert(note) }
        let submitted = decisions(from: answer)
        let mapped = reply(s) { key, _ in
            let count = key.hasPrefix("t") ? tasks.count : notes.count
            let index = Int(key.dropFirst())!
            let source = String(key.prefix(1)) + String(shuffled ? count + 1 - index : index)
            guard let chosen = submitted[source] else { return nil }
            return .some(chosen.map { translated[$0]! })
        }
        var payload = shuffled ? mapped : answer
        payload["mode"] = "save"
        let data = try JSONSerialization.data(withJSONObject: payload)
        let envelope = try JSONDecoder().decode(StreamFiling.Envelope.self, from: data)
        let proposed = score(reply: answer, for: s)
        let skipped = proposed.values.contains(.unresolved)
        let privateLink = ["worry", "venting"].contains(s.thoughtType) &&
            submitted.contains { $0.key.hasPrefix("n") && $0.value != nil }
        let coverage = envelope.coverage(tasks: tasks.count, thoughts: notes.count)
        precondition(coverage == (skipped ? .missing : .complete), s.id)
        let receipt = try refs.apply(envelope, source: s.visits.last!,
            tasks: shuffled ? Array(tasks.reversed()) : tasks,
            notes: shuffled ? Array(notes.reversed()) : notes, in: db)
        try db.save()

        let read = ModelContext(store)
        let savedTasks = try read.fetch(FetchDescriptor<FocusTask>())
        let savedNotes = try read.fetch(FetchDescriptor<JournalEntry>())
        precondition(savedTasks.count == tasks.count && savedNotes.count == notes.count, s.id)
        var links = [String: String]()
        for (i, task) in tasks.enumerated() {
            let saved = savedTasks.first { $0.id == task.id }!
            precondition(saved.title == s.tasks[i], s.id)
            if let id = saved.projectRecordID { links["t\(i+1)"] = original[id]! }
        }
        for (i, note) in notes.enumerated() {
            let saved = savedNotes.first { $0.id == note.id }!
            precondition(saved.text == s.thoughts[i], s.id)
            if let id = saved.projectRecordID { links["n\(i+1)"] = original[id]! }
        }
        precondition((receipt == nil) == links.isEmpty, s.id)
        if skipped || privateLink {
            precondition(links.isEmpty, "\(s.id) applied a rejected decision")
            if privateLink { precondition(proposed.values.contains(.wrong), s.id) }
            return
        }
        let persisted = reply(s) { key, _ in .some(links[key]) }
        precondition(links == submitted.compactMapValues { $0 }, "\(s.id) saved a different destination")
        precondition(score(reply: persisted, for: s) == proposed, "\(s.id) score changed after saving")
    }
}

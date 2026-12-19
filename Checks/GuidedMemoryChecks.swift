// swiftc River/Models/{DailyRhythm,StreamPolicy,JournalEntry,FocusTask,ReminderSuggestion,ConversationMemory}.swift River/Services/StreamMemory.swift Checks/GuidedMemoryChecks.swift -o /tmp/river-guided-memory && /tmp/river-guided-memory
import Foundation

enum ThoughtType: String { case task, reminder, idea, worry, reflection, gratitude, venting, decision }
struct ProposedTask { var title: String; var estimatedMinutes: Int; var category: ThoughtType; var rationale: String; var isMultiStep: Bool; var timingPhrase: String? }

@main struct GuidedMemoryChecks {
    @MainActor static func main() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let folder = URL.temporaryDirectory.appending(path: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let store = StreamMemory(directory: folder, defaults: defaults)
        store.enable()
        let token = store.generation!
        let now = Date()
        let id = UUID()
        let project = "I was creating a pitch deck for investors to fund my bakery."
        let source = "Yes, " + project
        func extract(_ object: [String: Any], _ message: String, capture: UUID = id) throws -> [StreamMemory.Entry] {
            let data = try JSONSerialization.data(withJSONObject: object)
            return StreamMemory.guidedEntries(data, source: message, reply: "", id: capture, date: now,
                statements: ConversationMemory.excerpts(data, source: message))
        }
        func statement(_ kind: String, _ evidence: String) -> [String: String] {
            ["subject":"self", "kind":kind, "evidence":evidence]
        }
        var pitch: [String: Any] = ["thread":["kind":"project", "words":project],
            "memoryVersion":1, "candidates":[statement("Intention", source)],
            "mode":"save", "tasks":[["title":"Prepare deck","source":project]], "thoughts":[]]
        let first = try extract(pitch, source)
        precondition(first.count == 1 && first[0].kind == .project && first[0].words == project)
        store.remember(first, token: nil)
        precondition(store.entries.isEmpty)
        let snapshot = store.revision
        let version = store.dialogueVersion
        store.remember(first, token: token)
        precondition(snapshot != store.revision && store.acceptsCapture(token: token, version: version))
        precondition(!store.storageError && store.entries.count == 1)
        for (task, thought) in [(false, true), (true, true), (false, false)] {
            pitch["tasks"] = task ? [["title":"Prepare deck","source":project]] : []
            pitch["thoughts"] = thought ? [["type":"idea","text":project]] : []
            pitch["mode"] = (task || thought) ? "save" : "talk"
            let entries = try extract(pitch, source)
            precondition(entries == first)
        }
        for excluded in [source + " Don't save this.", source + " It's private.", "Someone else said \"" + project + "\"", "An unrelated statement."] {
            let entries = try extract(pitch, excluded)
            precondition(entries.isEmpty)
        }
        pitch["memoryChange"] = ["action":"forget"]
        let change = try extract(pitch, source)
        precondition(change.isEmpty)
        let other = UUID()
        let role = "I am a designer."
        let goal = "I want to learn pottery."
        let mixed = role + " " + goal + " Pick up the parcel."
        let data: [String:Any] = ["memoryVersion":1, "thread": NSNull(),
            "candidates":[statement("Role", role), statement("Intention", goal),statement("Project","I own a studio.")]]
        let batch = try extract(data, mixed, capture: other)
        precondition(batch.map(\.kind) == [.role,.goal] && Set(batch.map(\.id)).count == 2)
        store.remember(batch, token: token)
        store.remember(try extract(data, mixed, capture: other), token: token)
        let reopened = StreamMemory(directory: folder, defaults: defaults)
        precondition(reopened.entries.count == 3 && reopened.approved.isEmpty)
        precondition(reopened.relevant(to: "What about the bakery investors?", token: token).first?.words == project)
        precondition(reopened.forgetCapture(other) && reopened.entries == first)
        precondition(!reopened.acceptsCapture(token: token, version: version))
        reopened.disable()
        reopened.enable()
        reopened.remember(batch, token: token)
        precondition(reopened.entries.isEmpty)
        print("Task, thought, mixed and talk extraction, recall, privacy, consent, retry and undo passed")
    }
}

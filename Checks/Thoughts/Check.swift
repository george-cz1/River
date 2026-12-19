import Foundation
import SwiftData
enum ThoughtType: String { case task, reminder, idea, worry, reflection, gratitude, venting, decision }
struct ProposedTask { var title: String; var estimatedMinutes: Int; var category: ThoughtType; var rationale: String; var isMultiStep: Bool; var timingPhrase: String? }

@main struct Check {
    @MainActor static func main() async throws {
        let config = ModelConfiguration(url: URL(fileURLWithPath: CommandLine.arguments[1]), cloudKitDatabase: .none)
        let store = try ModelContainer(for: JournalEntry.self, FocusTask.self, configurations: config)
        let db = store.mainContext
        #if OLD
        let old = JournalEntry(text: "The waveform in River froze.", type: .reflection)
        old.metadata = "intact"
        db.insert(old)
        db.insert(FocusTask(title: "Existing"))
        try db.save()
        #else
        let all = try db.fetch(FetchDescriptor<JournalEntry>())
        let item = all.first { $0.metadata == "intact" }!
        let tasks = try db.fetch(FetchDescriptor<FocusTask>())
        precondition(item.text == "The waveform in River froze." && tasks.contains { $0.title == "Existing" })
        if CommandLine.arguments.contains("reopen") {
            precondition(item.thoughtSubjects == ["Workshop"] && item.revisitHidden == true && item.thoughtCategory == "design")
            precondition(tasks.count == 2 && tasks.contains { $0.sourceThoughtID == item.id })
            precondition(all.contains { $0.parentThoughtID == item.id })
            print("Reopen OK")
            return
        }
        precondition(item.thoughtSubjects == nil && item.thoughtCategory == nil && tasks.count == 1)
        let first = try item.linkTask(title: "Fix waveform", in: db)
        let second = try item.linkTask(title: "Fix waveform", in: db)
        precondition(first.id == second.id)
        let before = ThoughtEdit(item)
        var edit = before
        edit.subjects = ["Workshop"]
        edit.category = "design"
        precondition(edit.apply(to: item, in: db))
        precondition(before.apply(to: item, in: db) && item.thoughtSubjects == nil)
        precondition(edit.apply(to: item, in: db))
        let links = try SharedSubjects.load([first], in: db)
        let now = Date()
        func subject(_ words: String, _ purpose: SharedSubjects.Purpose = .stream) -> String? {
            links.match(first, message: words, purpose: purpose, at: now)
        }
        precondition(subject("What about the WORKSHOP?") == "workshop")
        precondition(subject("Workshops") == nil && subject("Private workshop") == nil)
        precondition(subject("Workshop", .planning) == nil)
        item.useForPlanning = true
        precondition(subject("Workshop", .planning) == "workshop")
        let plan = try PlanningRitualService.payload(in: db, openTasks: [first], selection: "",
            sessionEntries: [], thread: ["Q: What matters?", "A: Workshop"], now: now)
        precondition(plan.contains("Subject: workshop"))
        item.memoryExpiresAt = .distantPast
        precondition(subject("Workshop", .planning) == nil)
        item.memoryExpiresAt = nil
        item.useForPlanning = false
        precondition(subject("Workshop") == nil)
        item.useForPlanning = nil
        first.excludedFromPlanning = true
        precondition(subject("Workshop") == nil)
        first.excludedFromPlanning = nil
        first.isCompleted = true
        precondition(subject("Workshop") == nil)
        first.isCompleted = false
        let approved = SharedSubjects.fingerprint(item)
        precondition(SharedSubjects.approvedSubject(item, fingerprint: approved) == "Workshop")
        precondition(SharedSubjects.approvedSubject(item, fingerprint: nil) == nil)
        var moved = edit
        moved.subjects = ["Design lab"]
        precondition(moved.apply(to: item, in: db))
        precondition(SharedSubjects.approvedSubject(item, fingerprint: approved) == nil)
        precondition(subject("Workshop") == nil && subject("Design") == nil && subject("Design lab") == "design lab")
        precondition(edit.apply(to: item, in: db) && subject("Workshop") != nil)
        let capture = UUID()
        let sibling = JournalEntry(text: "Read a book", type: .idea)
        let uncertain = FocusTask(title: "Check")
        uncertain.streamCaptureID = capture
        sibling.streamCaptureID = capture
        item.streamCaptureID = capture
        let mixed = SharedSubjects.linked([first, uncertain], to: [item], among: [item, sibling])
        precondition(mixed.map(\.id) == [first.id])
        precondition(SharedSubjects.linked([uncertain], to: [item], among: [item]).count == 1)
        print("Linked task, subject corrections, privacy, ambiguity and planning payload OK")
        item.revisitHidden = true
        let child = JournalEntry(text: "Look again", type: .reflection)
        child.parentThoughtID = item.id
        db.insert(child)
        try db.save()
        let organizer = ThoughtOrganizer()
        func source(_ text: String, _ manual: [String]? = nil, parent: UUID? = nil) -> ThoughtIndex.Source {
            .init(id: UUID(), text: text, type: "reflection", parent: parent, manual: manual, category: nil, overridden: false)
        }
        let root = source(item.text)
        let unnamed = source("The waveform froze again.")
        let hidden = source("Private thoughts on River")
        let custom = source("A sketch", ["Art"])
        let follow = source("Try this", parent: custom.id)
        let index = try await organizer.organize([follow,custom,hidden,unnamed,root])
        precondition(index.placements[follow.id]?.subjects == ["Art"])
        precondition(index.placements[hidden.id]?.quiet == true)
        precondition(index.placements[unnamed.id]?.kind == .bug)
        precondition(index.placements[unnamed.id]?.subjects == ["River"], "Missing project")
        let other = source("The waveform in Atlas froze.")
        let ambiguous = try await organizer.organize([unnamed,root,other])
        precondition(ambiguous.placements[unnamed.id]?.subjects.isEmpty == true, "Ambiguous project")
        let suite = "RiverTest-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1]).deletingLastPathComponent().appendingPathComponent("memory")
        let memory = StreamMemory(directory: directory, defaults: defaults)
        memory.enable()
        let token = memory.generation
        let project = StreamMemory.Entry(id: UUID(), date: now, kind: .project, words: "I am building Atlas with a waveform.")
        memory.remember(project, token: token)
        let bakery = StreamMemory.Entry(id: UUID(), date: now, kind: .project, words: "We sell sourdough at Juniper.")
        memory.remember(bakery, token: token)
        let bread = source("The sourdough needs a thicker crust.")
        let different = source("Read a book tonight.")
        let manual = source("The waveform froze.", ["Personal"])
        let loose = source("The waveform froze.", [])
        let mixedNotes = [unnamed, bread, different, manual, loose, hidden]
        let input = mixedNotes.map { ($0.id, $0.text) }
        let evidence: Set<UUID> = [project.id, bakery.id]
        memory.connectThoughts(input, to: evidence, token: token, revision: UUID(), captured: now)
        precondition(memory.entries.allSatisfy { $0.thoughtReferences == nil })
        memory.connectThoughts(input, to: evidence, token: token, revision: memory.revision, captured: now)
        let bars = source("The bars stop moving whenever I speak.")
        let reply = Data(#"{"subjectClue":{"feature":"waveform","phrase":"bars stop moving"}}"#.utf8)
        let clue = StreamMemory.ProjectClue.read(reply)!
        precondition(StreamMemory.ProjectClue.read(Data("{}".utf8)) == nil)
        precondition(clue.offset(in: project, thought: bread.text) == nil)
        precondition(clue.offset(in: bakery, thought: bars.text) == nil)
        memory.connectThoughts([(bars.id, bars.text)], to: [project.id], token: token, revision: memory.revision,
                               captured: now, paraphrase: (project.id, clue))
        let reopened = StreamMemory(directory: directory, defaults: defaults)
        let indirect = try await organizer.organize([bars], projects: reopened.entries)
        precondition(indirect.placements[bars.id]?.subjects == ["Atlas"])
        precondition(indirect.placements[bars.id]?.reason?.contains("waveform") == true)
        let grouped = try await organizer.organize(mixedNotes, projects: reopened.entries)
        precondition(grouped.placements[unnamed.id]?.subjects == ["Atlas"], "Missing recalled project")
        precondition(grouped.placements[unnamed.id]?.reason?.contains("waveform") == true)
        precondition(grouped.placements[bread.id]?.subjects == ["Juniper"], "Missing bakery project")
        precondition(grouped.placements[manual.id]?.subjects == ["Personal"])
        precondition(grouped.placements[loose.id]?.subjects.isEmpty == true)
        precondition(grouped.placements[different.id]?.subjects.isEmpty == true)
        precondition(grouped.placements[hidden.id]?.subjects.isEmpty == true)
        let unknown = source("The waveform stopped working.")
        let absent = try await organizer.organize([unknown], projects: memory.entries)
        precondition(absent.placements[unknown.id]?.subjects.isEmpty == true)
        let expired = try await organizer.organize([unnamed], projects: memory.entries, now: project.expires)
        precondition(expired.placements[unnamed.id]?.subjects.isEmpty == true)
        let competing = StreamMemory.Entry(id: UUID(), date: now, kind: .project, words: "I added a waveform to Beacon.")
        memory.remember(competing, token: token)
        let contested = try await organizer.organize([unnamed, bars], projects: memory.entries)
        precondition(contested.placements[bars.id]?.subjects.isEmpty == true)
        precondition(contested.placements[unnamed.id]?.subjects.isEmpty == true)
        precondition(memory.forget(competing.id))
        precondition(memory.edit(project.id, words: "The waveform belongs to Mist."))
        let edited = try await organizer.organize([unnamed], projects: memory.entries)
        precondition(edited.placements[unnamed.id]?.subjects.isEmpty == true)
        precondition(memory.forget(bakery.id))
        let forgotten = try await organizer.organize([bread], projects: memory.entries)
        precondition(forgotten.placements[bread.id]?.subjects.isEmpty == true)
        // Explicit approval feeds the same stream → selected project → Thoughts path.
        precondition(memory.forget(project.id))
        let text = "I am building Atlas with a waveform."
        memory.saveProfile(text, facts: [.init(kind: "project", text: text)], now: now)
        let selected = memory.relevant(to: "The waveform froze", token: token)
        precondition(selected.count == 1 && selected[0].fromProfile == true)
        memory.connectThoughts([(unnamed.id, unnamed.text)], to: [selected[0].id], token: token,
                               revision: memory.revision, captured: now)
        let fromProfile = StreamMemory(directory: directory, defaults: defaults)
        let indexed = try await organizer.organize([unnamed], projects: fromProfile.entries)
        precondition(indexed.placements[unnamed.id]?.subjects == ["Atlas"])
        fromProfile.saveProfile("", facts: [])
        let cleared = try await organizer.organize([unnamed], projects: fromProfile.entries)
        precondition(cleared.placements[unnamed.id]?.subjects.isEmpty == true)
        memory.disable()
        precondition(memory.entries.isEmpty)
        print("Recalled projects, unrelated captures, stale revision, corrections, ambiguity, expiry and forgetting OK")
        print("Store, correction, undo, Flow, grouping and ambiguity OK")
        #endif
    }
}

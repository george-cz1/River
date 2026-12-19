import Foundation
import SwiftData

@main struct StreamFilingChecks {
    @MainActor static func main() throws {
        let schema = Schema([Project.self, FocusTask.self, JournalEntry.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let store = try ModelContainer(for: schema, configurations: [config])
        let db = store.mainContext
        db.autosaveEnabled = false
        let river = Project(id: UUID(), name: "River")
        let dinner = Project(id: UUID(), name: "Dinner")
        db.insert(river)
        db.insert(dinner)
        let tasks = ["Test onboarding", "Buy coffee", "Book photographer"].map { FocusTask(title: $0) }
        for task in tasks { db.insert(task) }
        let note = JournalEntry(text: "River asked too many questions", type: .reflection)
        db.insert(note)
        try db.save()
        let refs = try StreamFiling.references(in: db) { _ in true }
        let r = refs.projects.first { $0.value.id == river.id }!.key
        let d = refs.projects.first { $0.value.id == dinner.id }!.key
        func save(_ list: String, items: [FocusTask], thoughts: [JournalEntry] = []) throws -> StreamFiling.Result? {
            let json = #"{"mode":"save","filing":\#(list)}"#
            let parsed = try JSONDecoder().decode(StreamFiling.Envelope.self, from: Data(json.utf8))
            return try refs.apply(parsed, source: "River and Dinner", tasks: items, notes: thoughts, in: db)
        }
        let mixed = try save(#"[{"tasks":[1],"thoughts":[1],"project":"\#(r)"},{"tasks":[3],"project":"\#(d)"}]"#, items: tasks, thoughts: [note])!
        try db.save()
        precondition(tasks[0].projectRecordID == river.id && tasks[1].projectRecordID == nil)
        precondition(tasks[2].projectRecordID == dinner.id && note.projectRecordID == river.id)
        _ = try StreamFiling.revise(mixed, in: db)
        try db.save()
        precondition(tasks.allSatisfy { $0.projectRecordID == nil } && note.projectRecordID == nil)
        for bad in ["0","-1","4","1","9223372036854775807"] {
            let rejected = try save(#"[{"tasks":[1],"project":"\#(r)"},{"tasks":[\#(bad)],"project":"\#(d)"}]"#, items: tasks)
            precondition(rejected == nil && tasks.allSatisfy { $0.projectRecordID == nil })
        }
        let feedback = try save(#"[{"thoughts":[1],"project":"\#(r)"}]"#, items: [], thoughts: [note])!
        let corrected = try StreamFiling.revise(feedback, to: dinner, in: db)!
        precondition(note.projectRecordID == dinner.id)
        do {
            _ = try StreamFiling.revise(feedback, in: db)
            preconditionFailure("stale undo changed a newer filing")
        } catch StreamFiling.Invalid.changed {}
        _ = try StreamFiling.revise(corrected, in: db)
        precondition(note.projectRecordID == river.id)
        let empty = StreamFiling()
        let duplicate = StreamFiling.Envelope(mode: "save", filing: [.init(tasks: [1], project: "new1", name: " RIVER ")], actions: nil)
        _ = try empty.apply(duplicate, source: "river", tasks: tasks, notes: [], in: db)
        let count = try db.fetchCount(FetchDescriptor<Project>())
        precondition(count == 2 && tasks[0].projectRecordID == river.id)
        let root = FocusTask(title: "Prepare a demo")
        root.projectID = root.id
        let step = FocusTask(title: "Record video")
        step.projectID = root.id
        db.insert(root)
        db.insert(step)
        try db.save()
        let selection = try StreamFiling.references(in: db) { _ in true }
        let fresh = FocusTask(title: "Test the beta")
        fresh.projectID = fresh.id
        let plan = FocusTask(title: "Plan the beta")
        plan.projectID = fresh.id
        db.insert(fresh)
        db.insert(plan)
        let group = StreamFiling.Envelope(mode: "save", filing: [.init(tasks: [1], project: "new1", name: "Launch", alsoMove: ["G1"])], actions: nil)
        let result = try selection.apply(group, source: "Launch", tasks: [fresh,plan], notes: [], in: db)!
        try db.save()
        precondition(result.created.count == 1 && [root,step,fresh,plan].allSatisfy { $0.projectRecordID == result.created.keys.first })
        _ = try StreamFiling.revise(result, in: db)
        try db.save()
        let remaining = try db.fetchCount(FetchDescriptor<Project>())
        precondition(remaining == 2 && [root,step,fresh,plan].allSatisfy { $0.projectRecordID == nil })
        print("Stream filing checks passed")
    }
}

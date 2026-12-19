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
        func save(_ list: String, items: [FocusTask], thoughts: [JournalEntry] = [], loose: String = "{}") throws -> StreamFiling.Result? {
            let json = #"{"mode":"save","filing":\#(list),"unfiled":\#(loose)}"#
            let parsed = try JSONDecoder().decode(StreamFiling.Envelope.self, from: Data(json.utf8))
            return try refs.apply(parsed, source: "River and Dinner", tasks: items, notes: thoughts, in: db)
        }
        let mixed = try save(#"[{"tasks":[1],"thoughts":[1],"project":"\#(r)"},{"tasks":[3],"project":"\#(d)"}]"#, items: tasks, thoughts: [note], loose: #"{"tasks":[2]}"#)!
        try db.save()
        precondition(tasks[0].projectRecordID == river.id && tasks[1].projectRecordID == nil)
        precondition(tasks[2].projectRecordID == dinner.id && note.projectRecordID == river.id)
        _ = try StreamFiling.revise(mixed, in: db)
        try db.save()
        precondition(tasks.allSatisfy { $0.projectRecordID == nil } && note.projectRecordID == nil)
        // Missing decisions stay distinguishable from deliberately independent items.
        let partial = #"[{"tasks":[1],"project":"\#(r)"}]"#
        for loose in ["{}", #"{"tasks":[2]}"#, #"{"tasks":[2,2,3]}"#, #"{"tasks":[1,2,3]}"#,
                      #"{"tasks":[2,3],"thoughts":[2]}"#, #"{"tasks":[2,4]}"#] {
            let rejected = try save(partial, items: tasks, loose: loose)
            precondition(rejected == nil && tasks.allSatisfy { $0.projectRecordID == nil })
        }
        let skipped = StreamFiling.Envelope(mode: "save", filing: nil, actions: nil)
        precondition(skipped.coverage(tasks: 1, thoughts: 1) == .missing)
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
        _ = try empty.apply(duplicate, source: "river", tasks: [tasks[0]], notes: [], in: db)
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
        let group = StreamFiling.Envelope(mode: "save", filing: [.init(tasks: [1,2], project: "new1", name: "Launch", alsoMove: ["G1"])], actions: nil)
        let split = StreamFiling.Envelope(mode: "save",
            filing: [.init(tasks: [1], project: "new1", name: "Launch", alsoMove: ["G1"])],
            actions: nil, unfiled: .init(tasks: [2], thoughts: nil))
        let refused = try selection.apply(split, source: "Launch", tasks: [fresh,plan], notes: [], in: db)
        precondition(refused == nil && [root,step,fresh,plan].allSatisfy { $0.projectRecordID == nil })
        let result = try selection.apply(group, source: "Launch", tasks: [fresh,plan], notes: [], in: db)!
        try db.save()
        precondition(result.created.count == 1 && [root,step,fresh,plan].allSatisfy { $0.projectRecordID == result.created.keys.first })
        _ = try StreamFiling.revise(result, in: db)
        try db.save()
        let remaining = try db.fetchCount(FetchDescriptor<Project>())
        precondition(remaining == 2 && [root,step,fresh,plan].allSatisfy { $0.projectRecordID == nil })
        try replay(in: db, first: river, second: dinner)
        print("Stream filing checks passed")
    }

    @MainActor static func replay(in db: ModelContext, first: Project, second: Project) throws {
        let message = "Fix the welcome screen tomorrow"
        let old = FocusTask(title: "Check the welcome screen for Acme")
        old.projectRecordID = first.id
        db.insert(old)
        let hidden = FocusTask(title: "Off the record welcome screen")
        hidden.projectRecordID = second.id
        db.insert(hidden)
        try db.save()
        let privateRefs = try StreamFiling.references(in: db, message: "Keep this private. Fix the welcome screen")
        precondition(privateRefs.hints.isEmpty)
        for ambiguous in [false, true] {
            if ambiguous {
                let other = FocusTask(title: "Review welcome screen")
                other.projectRecordID = second.id
                db.insert(other)
                try db.save()
            }
            let refs = try StreamFiling.references(in: db, message: message)
            let input = StreamDialogue.assemble(message, recent: [], introduction: nil, memories: refs.hints)
            let shown = input.projects ?? []
            precondition(shown.count == (ambiguous ? 2 : 1))
            precondition(shown.allSatisfy { $0["reason"] == "Open task mentions welcome screen" })
            let handle = shown.first { $0["name"] == first.name }!["target"]!
            let json = ambiguous ? #"{"mode":"save","unfiled":{"tasks":[1]}}"#
                : #"{"mode":"save","filing":[{"project":"\#(handle)","tasks":[1]}]}"#
            let envelope = try JSONDecoder().decode(StreamFiling.Envelope.self, from: Data(json.utf8))
            precondition(envelope.coverage(tasks: 1, thoughts: 0) == .complete)
            let task = FocusTask(title: "Fix welcome screen")
            db.insert(task)
            let receipt = try refs.apply(envelope, source: message, tasks: [task], notes: [], in: db)
            try db.save()
            let fresh = ModelContext(db.container)
            let saved = try fresh.fetch(FetchDescriptor<FocusTask>()).first { $0.id == task.id }!
            precondition(saved.projectRecordID == (ambiguous ? nil : first.id))
            precondition((receipt == nil) == ambiguous)
            if let receipt {
                _ = try StreamFiling.revise(receipt, in: db)
                try db.save()
                precondition(task.projectRecordID == nil)
            }
        }
        print("Welcome screen replay passed for one and two matching projects")
    }
}

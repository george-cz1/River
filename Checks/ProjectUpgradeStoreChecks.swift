// Compile with the River/Models files except RiverStore, SessionRecord and DeletedTask, plus the type shims the models need.
import Foundation
import SwiftData

@main struct ProjectUpgradeStoreChecks {
    @MainActor static func main() throws {
        let schema = Schema([FocusTask.self, Project.self, JournalEntry.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext
        let day = Date(timeIntervalSince1970: 1_800_000_000)

        func make(_ title: String, goal: FocusTask? = nil, own: Bool = false, done: Bool = false) -> FocusTask {
            let t = FocusTask(title: title, sortOrder: 1)
            t.projectID = own ? t.id : goal?.id
            t.timingPhrase = "Sunday"
            t.estimatedMinutes = 30
            t.capturedAt = day
            t.captureTimeZone = "Asia/Kolkata"
            t.waitingFor = title == "Cook" ? "guests" : nil
            t.setCompleted(done)
            if done { t.completedAt = day }
            context.insert(t)
            return t
        }
        let dinner = make("Host dinner", own: true)
        _ = make("Plan the dinner", goal: dinner, done: true)
        _ = make("Cook", goal: dinner)
        let lone = make("Buy coffee")
        let twin = make("Host dinner", own: true)
        _ = make("Shop", goal: twin)
        try context.save()

        func snapshot() throws -> [String] {
            try context.fetch(FetchDescriptor<FocusTask>()).map {
                "\($0.id)|\($0.title)|\($0.projectID?.uuidString ?? "-")|\($0.timingPhrase ?? "-")|\($0.estimatedMinutes)|\($0.isCompleted)|\($0.completedAt.map { "\($0.timeIntervalSince1970)" } ?? "-")|\($0.waitingFor ?? "-")|\($0.capturedAt.map { "\($0.timeIntervalSince1970)" } ?? "-")|\($0.captureTimeZone ?? "-")|\($0.sortOrder)"
            }.sorted()
        }
        let before = try snapshot()
        let added = try ProjectUpgrade.apply(in: context)
        precondition(added == 2, "two goals with steps")
        let afterFirst = try snapshot()
        precondition(afterFirst == before, "no existing field changed")
        let again = try ProjectUpgrade.apply(in: context)
        precondition(again == 0, "second run adds nothing")
        let afterSecond = try snapshot()
        precondition(afterSecond == before, "second run changed nothing")

        let projects = try context.fetch(FetchDescriptor<Project>())
        precondition(projects.count == 2 && projects.allSatisfy { $0.name == "Host dinner" }, "two projects, not merged")
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        let linked = tasks.filter { $0.projectRecordID != nil }
        precondition(linked.count == 5, "goal and steps of both projects linked")
        precondition(lone.projectRecordID == nil, "ordinary task not linked")
        precondition(Set(linked.compactMap(\.projectRecordID)) == Set(projects.map(\.id)), "links point at saved projects")
        precondition(dinner.projectRecordID != twin.projectRecordID, "different goals stay different")

        // Moving a goal into another project.
        let river = Project(id: UUID(), name: "River")
        context.insert(river)
        try context.save()
        let stepIDs = Set(tasks.filter { $0.projectID == dinner.id }.map(\.id))
        let oldDinner = dinner.projectRecordID!
        let originalDate = projects.first { $0.id == oldDinner }!.createdAt
        let moved = try ProjectUpgrade.move(goal: dinner.id, into: river.id, in: context)
        precondition(moved != nil, "move happened")
        let afterMove = try context.fetch(FetchDescriptor<FocusTask>())
        precondition(afterMove.filter { $0.projectRecordID == river.id }.count == stepIDs.count, "goal and its steps moved together")
        precondition(afterMove.count == tasks.count, "nothing copied")
        let afterMoveAdded = try ProjectUpgrade.apply(in: context)
        precondition(afterMoveAdded == 0, "rerunning the upgrade must not recreate a moved goal’s project")
        let projectsAfter = try context.fetch(FetchDescriptor<Project>())
        precondition(!projectsAfter.contains { $0.id == oldDinner }, "emptied project removed")
        precondition(twin.projectRecordID != river.id, "other goals untouched")
        let againMove = try ProjectUpgrade.move(goal: dinner.id, into: river.id, in: context)
        precondition(againMove == nil, "moving twice changes nothing")
        var detail = try snapshot()
        precondition(detail == before, "no task detail changed by the move")
        try ProjectUpgrade.undo(moved!, in: context)
        let afterUndo = try context.fetch(FetchDescriptor<FocusTask>())
        precondition(afterUndo.filter { $0.projectRecordID == oldDinner }.count == stepIDs.count, "undo restores links")
        let restored = try context.fetch(FetchDescriptor<Project>())
        precondition(restored.contains { $0.id == oldDinner && $0.name == "Host dinner" && $0.createdAt == originalDate }, "undo restores the project")
        detail = try snapshot()
        precondition(detail == before, "no task detail changed by the undo")
        let reMove = try ProjectUpgrade.move(goal: dinner.id, into: river.id, in: context)
        precondition(reMove != nil, "can move again after undo")

        // A project that still holds a summary or a linked Thought is kept when its last goal leaves.
        let kept = Project(id: UUID(), name: "Trip")
        kept.summary = "Cochin and Goa"
        context.insert(kept)
        let tripGoal = make("Plan the trip", own: true)
        _ = make("Book flights", goal: tripGoal)
        tripGoal.projectRecordID = kept.id
        let note = JournalEntry(text: "Ask about monsoon season", type: .idea)
        note.projectRecordID = kept.id
        context.insert(note)
        try context.save()
        let keepMove = try ProjectUpgrade.move(goal: tripGoal.id, into: river.id, in: context)
        precondition(keepMove != nil && keepMove!.removedProject == nil, "project with summary and Thought is not removed")
        let stillThere = try context.fetch(FetchDescriptor<Project>())
        precondition(stillThere.contains { $0.id == kept.id && $0.summary == "Cochin and Goa" }, "summary preserved")
        let notes = try context.fetch(FetchDescriptor<JournalEntry>())
        precondition(notes.first?.projectRecordID == kept.id, "Thought still linked")
        print("Project upgrade store checks passed: existing fields identical, two goals kept apart, rerun adds nothing, move, undo and second move behave")
    }
}

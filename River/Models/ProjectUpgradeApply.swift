import Foundation
import SwiftData

extension ProjectUpgrade {
    /// Creates the planned projects and links their tasks. Only `projectRecordID` is written, and
    /// only where it is still empty. Safe to run repeatedly. Returns how many projects were added.
    @MainActor @discardableResult
    static func apply(in context: ModelContext) throws -> Int {
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        let saved = Set(try context.fetch(FetchDescriptor<Project>()).map(\.id))
        let snapshots = tasks.map { ProjectUpgradeTask(id: $0.id, projectID: $0.projectID, title: $0.title) }
        let byID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Moving the last goal can remove its original project. Never recreate
        // that empty shell, or guess a destination for a partially linked group.
        let planned = plan(tasks: snapshots, existing: saved).filter { item in
            item.memberIDs.allSatisfy { byID[$0]?.projectRecordID == nil }
        }
        for item in planned {
            let goal = byID[item.goalID]
            context.insert(Project(id: item.id, name: item.name, status: goal?.isCompleted == true ? .done : .active))
            for member in item.memberIDs {
                if let task = byID[member], task.projectRecordID == nil { task.projectRecordID = item.id }
            }
        }
        if !planned.isEmpty { try context.save() }
        return planned.count
    }
}

/// What a move changed, so it can be undone exactly.
struct ProjectMove {
    let goalID: UUID
    let previousLinks: [UUID: UUID?]
    let removedProject: (id: UUID, name: String, status: String, createdAt: Date)?
    let targetID: UUID
}

extension ProjectUpgrade {
    /// Moves a goal and its steps into another project by changing links only. Nothing is copied.
    /// An emptied project is removed only when it holds nothing of its own: no summary, end date or linked Thought. Moving a goal that is already there changes nothing and returns nil.
    @MainActor
    static func move(goal goalID: UUID, into targetID: UUID, in context: ModelContext) throws -> ProjectMove? {
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        let projects = try context.fetch(FetchDescriptor<Project>())
        guard let goal = tasks.first(where: { $0.id == goalID && $0.isProjectGoal }),
              projects.contains(where: { $0.id == targetID }),
              goal.projectRecordID != targetID else { return nil }
        let members = tasks.filter { $0.id == goalID || $0.projectID == goalID }
        var previous: [UUID: UUID?] = [:]
        for task in members { previous[task.id] = task.projectRecordID; task.projectRecordID = targetID }
        var removed: (UUID, String, String, Date)?
        if let oldID = previous[goalID] ?? nil,
           !tasks.contains(where: { $0.projectRecordID == oldID }),
           let old = projects.first(where: { $0.id == oldID }),
           (old.summary ?? "").isEmpty, old.endDate == nil,
           try context.fetch(FetchDescriptor<JournalEntry>()).allSatisfy({ $0.projectRecordID != oldID }) {
            removed = (old.id, old.name, old.status, old.createdAt)
            context.delete(old)
        }
        try context.save()
        return ProjectMove(goalID: goalID, previousLinks: previous, removedProject: removed, targetID: targetID)
    }

    enum MoveError: Error { case changed }

    @MainActor
    static func undo(_ move: ProjectMove, in context: ModelContext) throws {
        let tasks = try context.fetch(FetchDescriptor<FocusTask>())
        let members = tasks.filter { $0.id == move.goalID || $0.projectID == move.goalID }
        guard Set(members.map(\.id)) == Set(move.previousLinks.keys),
              members.allSatisfy({ $0.projectRecordID == move.targetID }) else {
            throw MoveError.changed
        }
        if let gone = move.removedProject {
            let existing = try context.fetch(FetchDescriptor<Project>())
            if !existing.contains(where: { $0.id == gone.id }) {
                let restored = Project(id: gone.id, name: gone.name)
                restored.status = gone.status
                restored.createdAt = gone.createdAt
                context.insert(restored)
            }
        }
        for task in members { if let link = move.previousLinks[task.id] { task.projectRecordID = link } }
        try context.save()
    }
}

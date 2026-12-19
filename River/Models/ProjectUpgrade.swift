import Foundation

/// Plans which saved goals become projects. Pure logic over plain values so it can be checked
/// without a database. It never edits a task. The caller links records from the returned plan.
struct ProjectUpgradeTask: Equatable, Sendable {
    let id: UUID
    /// Self for a goal, the goal's id for a step, nil for an ordinary task.
    let projectID: UUID?
    let title: String
}

struct PlannedProject: Equatable, Sendable {
    let id: UUID
    let name: String
    let goalID: UUID
    /// The goal first, then its steps, in a stable order.
    let memberIDs: [UUID]
}

enum ProjectUpgrade {
    /// Derived from the goal's id, so running the upgrade again finds the same project.
    static func projectID(forGoal goal: UUID) -> UUID {
        var bytes = withUnsafeBytes(of: goal.uuid) { Array($0) }
        let salt: [UInt8] = [0x52, 0x49, 0x56, 0x45, 0x52, 0x50, 0x52, 0x4F, 0x4A, 0x45, 0x43, 0x54, 0x31, 0x2D, 0x56, 0x31]
        for index in bytes.indices { bytes[index] ^= salt[index] }
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// Only a goal with at least one step becomes a project. A step whose goal is missing is left
    /// alone. Goals are never merged, even with the same title. Projects already saved are skipped.
    static func plan(tasks: [ProjectUpgradeTask], existing: Set<UUID> = []) -> [PlannedProject] {
        let goals = tasks.filter { $0.projectID == $0.id }
        let steps = Dictionary(grouping: tasks.filter { $0.projectID != nil && $0.projectID != $0.id },
                               by: { $0.projectID! })
        return goals.compactMap { goal -> PlannedProject? in
            guard let members = steps[goal.id], !members.isEmpty else { return nil }
            let id = projectID(forGoal: goal.id)
            guard !existing.contains(id) else { return nil }
            let ordered = members.sorted { ($0.title, $0.id.uuidString) < ($1.title, $1.id.uuidString) }
            return PlannedProject(id: id, name: goal.title, goalID: goal.id,
                                  memberIDs: [goal.id] + ordered.map(\.id))
        }
        .sorted { ($0.name, $0.goalID.uuidString) < ($1.name, $1.goalID.uuidString) }
    }
}

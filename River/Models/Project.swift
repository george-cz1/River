import Foundation
import SwiftData

/// A named body of work with its own identity. Tasks and Thoughts point to it with
/// `projectRecordID`. Progress is worked out from those tasks and is never stored here.
/// Every property is optional or has a default, as iCloud sync requires.
@Model
final class Project {
    var id: UUID = UUID()
    var name: String = ""
    /// needsPlanning, active, paused or done. Kept as text so a new status never breaks an older build.
    var status: String = ProjectStatus.active.rawValue
    var endDate: Date?
    var summary: String?
    var createdAt: Date = Date()

    init(id: UUID, name: String, status: ProjectStatus = .active) {
        self.id = id
        self.name = name
        self.status = status.rawValue
    }

    var resolvedStatus: ProjectStatus { ProjectStatus(rawValue: status) ?? .active }
}

enum ProjectStatus: String, Sendable {
    case needsPlanning, active, paused, done
}

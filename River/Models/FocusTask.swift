import Foundation
import SwiftData

@Model
final class FocusTask {
    var id: UUID = UUID()
    var title: String = ""
    var isCompleted: Bool = false
    var createdAt: Date = Date()
    var sortOrder: Int = 0
    var estimatedMinutes: Int = 0
    var aiCategory: String?
    var aiRationale: String?
    var isAIGenerated: Bool = false
    /// True when the task likely contains several distinct steps (flag for on-demand breakdown).
    var isMultiStep: Bool = false

    init(title: String, sortOrder: Int = 0) {
        self.id = UUID()
        self.title = title
        self.isCompleted = false
        self.createdAt = Date()
        self.sortOrder = sortOrder
    }

    convenience init(from proposed: ProposedTask, sortOrder: Int) {
        self.init(title: proposed.title, sortOrder: sortOrder)
        self.estimatedMinutes = proposed.estimatedMinutes
        self.aiCategory = proposed.category.rawValue
        self.aiRationale = proposed.rationale
        self.isAIGenerated = true
        self.isMultiStep = proposed.isMultiStep
    }
}

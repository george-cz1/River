import Foundation
import SwiftData

@Model
final class JournalEntry {
    var id: UUID = UUID()
    var text: String = ""
    /// Raw value of `ThoughtType` (stored as String for CloudKit).
    var thoughtType: String = "reflection"
    var createdAt: Date = Date()
    /// Raw value of `ThoughtType` when the user reclassifies an entry.
    var userOverriddenType: String?
    /// JSON blob for future use (e.g. extracted date for reminders).
    var metadata: String?

    init(text: String, type: ThoughtType) {
        self.id = UUID()
        self.text = text
        self.thoughtType = type.rawValue
        self.createdAt = Date()
    }

    var resolvedType: ThoughtType {
        if let override = userOverriddenType, let type = ThoughtType(rawValue: override) {
            return type
        }
        return ThoughtType(rawValue: thoughtType) ?? .reflection
    }

    /// Sets the user's type override. Reclassifying to `.task` also creates a `FocusTask`
    /// from the entry text, unless one with the same title already exists.
    func reclassify(to type: ThoughtType, in context: ModelContext) {
        guard resolvedType != type else { return }
        userOverriddenType = type.rawValue
        if type == .task {
            let title = text
            var descriptor = FetchDescriptor<FocusTask>(predicate: #Predicate { $0.title == title })
            descriptor.fetchLimit = 1
            let existing = (try? context.fetch(descriptor)) ?? []
            if existing.isEmpty {
                context.insert(FocusTask(title: text))
            }
        }
        try? context.save()
    }
}

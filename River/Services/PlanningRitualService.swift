import Foundation
import SwiftData

@Observable
@MainActor
final class PlanningRitualService {
    static let shared = PlanningRitualService()

    private(set) var isWorking = false

    private init() {}

    struct MemoryContext: Sendable {
        let openTasks: [TaskSnapshot]
        let recentEntries: [EntrySnapshot]
        let completedTasks: [TaskSnapshot]
        let dayOfWeek: String
        let timeOfDay: String

        struct TaskSnapshot: Sendable {
            let title: String
            let createdAt: Date
            let estimatedMinutes: Int
            let category: String?
        }

        struct EntrySnapshot: Sendable {
            let text: String
            let type: String
            let createdAt: Date
        }
    }

    func buildMemoryContext(modelContext: ModelContext) -> MemoryContext {
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()

        var openDescriptor = FetchDescriptor<FocusTask>(
            predicate: #Predicate { !$0.isCompleted },
            sortBy: [SortDescriptor(\.sortOrder)]
        )
        let openTasks = (try? modelContext.fetch(openDescriptor)) ?? []

        var completedDescriptor = FetchDescriptor<FocusTask>(
            predicate: #Predicate { $0.isCompleted && $0.createdAt >= sevenDaysAgo },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        completedDescriptor.fetchLimit = 10
        let completedTasks = (try? modelContext.fetch(completedDescriptor)) ?? []

        var entryDescriptor = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { $0.createdAt >= sevenDaysAgo },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        entryDescriptor.fetchLimit = 30
        let recentEntries = (try? modelContext.fetch(entryDescriptor)) ?? []

        let now = Date()
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: now)
        let dayNames = ["", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

        let planningContext = PlanningContext.current(openTaskCount: openTasks.count, date: now)

        return MemoryContext(
            openTasks: openTasks.map {
                .init(title: $0.title, createdAt: $0.createdAt, estimatedMinutes: $0.estimatedMinutes, category: $0.aiCategory)
            },
            recentEntries: recentEntries.map {
                .init(text: $0.text, type: $0.resolvedType.rawValue, createdAt: $0.createdAt)
            },
            completedTasks: completedTasks.map {
                .init(title: $0.title, createdAt: $0.createdAt, estimatedMinutes: $0.estimatedMinutes, category: $0.aiCategory)
            },
            dayOfWeek: dayNames[weekday],
            timeOfDay: planningContext.timeOfDay
        )
    }

    func formatContextSummary(_ memory: MemoryContext) -> String {
        var parts: [String] = []

        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short

        if !memory.openTasks.isEmpty {
            var section = "### Open tasks (\(memory.openTasks.count)):"
            for task in memory.openTasks.prefix(8) {
                let ago = formatter.localizedString(for: task.createdAt, relativeTo: Date())
                let est = task.estimatedMinutes > 0 ? ", ~\(task.estimatedMinutes) min" : ""
                section += "\n- \(task.title) (added \(ago)\(est))"
            }
            if memory.openTasks.count > 8 {
                section += "\n- ...and \(memory.openTasks.count - 8) more"
            }
            parts.append(section)
        }

        if !memory.recentEntries.isEmpty {
            var section = "### Recent journal entries:"
            for entry in memory.recentEntries.prefix(10) {
                let ago = formatter.localizedString(for: entry.createdAt, relativeTo: Date())
                let truncated = String(entry.text.prefix(120))
                section += "\n- [\(entry.type), \(ago)] \"\(truncated)\""
            }
            parts.append(section)
        }

        if !memory.completedTasks.isEmpty {
            var section = "### Completed this week (\(memory.completedTasks.count)):"
            for task in memory.completedTasks.prefix(5) {
                let ago = formatter.localizedString(for: task.createdAt, relativeTo: Date())
                section += "\n- \(task.title) (completed \(ago))"
            }
            parts.append(section)
        }

        if parts.isEmpty {
            return "No recent history yet. This is a fresh start."
        }

        return "## Recent context (last 7 days)\n\n" + parts.joined(separator: "\n\n")
    }

    /// Returns the next planning ritual question, or the done marker when the session should end.
    func nextQuestion(thread: [String], memory: MemoryContext, context: PlanningContext) async throws -> String {
        isWorking = true
        defer { isWorking = false }

        let contextSummary = formatContextSummary(memory)
        let prompt = PlanningPromptBuilder.planningRitualPrompt(
            thread: thread,
            memorySummary: contextSummary,
            context: context
        )

        let data = try await AIPlanningService.shared.callClaudeRaw(
            brainDump: thread.joined(separator: "\n"),
            context: context,
            systemPrompt: prompt
        )

        if let decoded = try? JSONDecoder().decode(PlanningQuestionResponse.self, from: data) {
            return decoded.question.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            throw AIPlanningService.PlanningError.invalidResponse
        }
        return text
    }
}

private struct PlanningQuestionResponse: Decodable {
    let question: String
}

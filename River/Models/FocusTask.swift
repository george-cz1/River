import Foundation
import SwiftData

@Model
final class FocusTask {
    var id: UUID = UUID()
    var title: String = ""
    var isCompleted: Bool = false
    var completedAt: Date?

    func setCompleted(_ completed: Bool) {
        isCompleted = completed
        completedAt = completed ? Date() : nil
    }

    var createdAt: Date = Date()
    var streamCaptureID: UUID?
    var sourceThoughtID: UUID?
    /// Self for an objective, the objective's ID for a step. No duplicate titles or dates.
    var projectID: UUID?
    /// The saved Project this task belongs to. A plain link, never a copy of the project's details.
    var projectRecordID: UUID?
    var prerequisiteData: Data?
    var waitingFor: String?
    /// Original timing words. They do not authorize a local alert.
    var timingPhrase: String?
    var timingAnchor: String?
    var capturedAt: Date?
    var captureTimeZone: String?
    var excludedFromPlanning: Bool?
    var sortOrder: Int = 0
    var estimatedMinutes: Int = 0
    var originalModelMinutes: Int?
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
        self.timingPhrase = proposed.timingPhrase
        self.aiCategory = proposed.category.rawValue
        self.aiRationale = proposed.rationale
        self.isAIGenerated = true
        self.isMultiStep = proposed.isMultiStep
    }
}

extension FocusTask {
    var reminderTiming: ReminderSuggestion? {
        ReminderSuggestion.resolve(timingPhrase, captured: capturedAt, zone: captureTimeZone, eventAnchor: timingAnchor)
    }

    var timingDay: Date? { reminderTiming?.day }

    func suggestedReminder(at now: Date) -> Date? {
        guard !isCompleted, let capturedAt, let time = reminderTiming?.time, time > max(now, capturedAt) else { return nil }
        return time
    }

    var timingContext: String? {
        guard let phrase = timingPhrase else { return nil }
        guard let stamp = capturedAt, let name = captureTimeZone,
              let zone = TimeZone(identifier: name) else { return phrase }
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: zone)
        if let days = ReminderSuggestion.minimumDays(phrase) {
            return "At least " + String(days) + (days == 1 ? " day" : " days")
        }
        if let day = timingDay {
            if ReminderSuggestion.deadlineDays(phrase) != nil { return "By " + day.formatted(style) }
            if timingAnchor != nil {
                return day.formatted(style.weekday(.wide)) + " · " + phrase
            }
            return "\(phrase) · \(day.formatted(style))"
        }
        return "\(phrase) · Captured \(stamp.formatted(style))"
    }
}

/// The goal is an existing Flow item. References are local to one response.
/// Invalid metadata must never discard otherwise valid tasks.
struct ProjectLink: Decodable {
    let goal: String
    let steps: [Int]

    static func read(_ data: Data) -> Self? {
        struct Envelope: Decodable { let project: ProjectLink? }
        return (try? JSONDecoder().decode(Envelope.self, from: data))?.project
    }

    func attach(to tasks: [FocusTask], existing: [String: UUID]) -> UUID? {
        let root: UUID
        if let known = existing[goal] {
            root = known
        } else {
            guard goal.first == "N", let index = Int(goal.dropFirst()),
                  index > 0, index <= tasks.count else { return nil }
            root = tasks[index - 1].id
        }
        guard Set(steps).count == steps.count, steps.allSatisfy({
            $0 > 0 && $0 <= tasks.count && tasks[$0 - 1].id != root
        }) else { return nil }
        for (index, task) in tasks.enumerated() where task.id == root || steps.contains(index + 1) {
            task.projectID = root
        }
        return root
    }
}

extension FocusTask {
    var isProjectGoal: Bool { projectID == id }
    var isProjectStep: Bool { projectID != nil && !isProjectGoal }

    var projectSummary: String {
        guard let timingContext else { return title }
        return title + " · " + timingContext
    }

    static func projectSteps(_ root: UUID, in context: ModelContext) throws -> [FocusTask] {
        var query = FetchDescriptor<FocusTask>(predicate: #Predicate {
            $0.projectID == root && $0.id != root && !$0.isCompleted && ($0.excludedFromPlanning ?? false) == false
        }, sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        query.fetchLimit = 32
        return try context.fetch(query)
    }

    static func actionable(_ open: [FocusTask]) -> [FocusTask] {
        let parents = Set(open.filter(\.isProjectStep).compactMap(\.projectID))
        let activeIDs = Set(open.map(\.id))
        return open.filter {
            !parents.contains($0.id) && $0.waitingFor == nil && activeIDs.isDisjoint(with: $0.prerequisiteIDs)
        }
    }
}

/// Optional planning metadata. A bad estimate or link must not reject a capture.
struct TaskWork {
    var after: [String]?
    var waitingFor: String?
    var modelEstimate = false

    static func minutes(_ suggested: Int?, phrase: String?, source: String?, message: String?) -> Int {
        // Only accept duration evidence within this task's validated passage.
        if let phrase, let source, let message, message.localizedCaseInsensitiveContains(source),
           let range = source.range(of: phrase, options: .caseInsensitive),
           source[..<range.lowerBound].last?.isNumber != true,
           source[..<range.lowerBound].lowercased().firstMatch(of: #/\b(in|within|after|before|every|wait|by)\s+$/#) == nil,
           source[range.upperBound...].first?.isLetter != true,
           let match = phrase.lowercased().wholeMatch(of: #/(?:for |takes? |spend )?([0-9]{1,4}) (min(?:ute)?s?|hours?|hrs?)/#),
           let n = Int(match.1), n > 0 {
            let amount = n * (match.2.first == "h" ? 60 : 1)
            if amount <= 1440 { return amount }
        }
        guard let suggested, (1...1440).contains(suggested) else { return 0 }
        return suggested
    }

    /// Only point new steps at siblings or open steps supplied in this turn.
    /// Existing steps cannot point to newly created IDs. Reject cyclic edges
    /// before touching the store, even when steps arrive out of order.
    static func apply(_ specs: [Self], to tasks: [FocusTask], existing: [String: UUID]) {
        guard specs.count == tasks.count, tasks.count <= 100 else { return }
        var graph = [UUID: [UUID]]()
        for (task, spec) in zip(tasks, specs) {
            guard !task.isProjectGoal else { continue }
            if spec.modelEstimate && task.estimatedMinutes > 0 { task.originalModelMinutes = task.estimatedMinutes }
            if let label = spec.waitingFor?.trimmingCharacters(in: .whitespacesAndNewlines),
               (1...100).contains(label.count), !label.contains(where: \.isNewline) {
                task.waitingFor = label
            }
            guard task.isProjectStep, let refs = spec.after, (1...12).contains(refs.count) else { continue }
            let ids: [UUID] = refs.compactMap { ref in
                if let known = existing[ref] { return known }
                guard ref.first == "N", let number = Int(ref.dropFirst()), number > 0, number <= tasks.count else { return nil }
                let step = tasks[number - 1]
                guard step.isProjectStep, step.projectID == task.projectID, step.id != task.id else { return nil }
                return step.id
            }
            if ids.count == refs.count && Set(ids).count == ids.count { graph[task.id] = ids }
        }
        var checked = Set<UUID>()
        var visiting = Set<UUID>()
        func valid(_ id: UUID) -> Bool {
            if checked.contains(id) { return true }
            guard visiting.insert(id).inserted else { return false }
            defer { visiting.remove(id) }
            guard (graph[id] ?? []).allSatisfy(valid) else { return false }
            checked.insert(id)
            return true
        }
        for task in tasks {
            if let ids = graph[task.id], valid(task.id) { task.prerequisiteIDs = ids }
        }
    }
}

extension FocusTask {
    var prerequisiteIDs: [UUID] {
        get {
            guard let prerequisiteData else { return [] }
            return (try? JSONDecoder().decode([UUID].self, from: prerequisiteData)) ?? []
        }
        set { prerequisiteData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }

    static func effortLabel(_ minutes: Int) -> String {
        let hours = minutes / 60, remainder = minutes % 60
        if hours == 0 { return "\(minutes) min" }
        return "\(hours) hr" + (remainder == 0 ? "" : " \(remainder) min")
    }

    /// Work still to do, including dependent steps but never their parent or
    /// passive time. Always disclose missing estimates alongside a partial sum.
    static func totalEffort(_ tasks: [FocusTask]) -> String? {
        let steps = tasks.filter { !$0.isCompleted && !$0.isProjectGoal }
        guard steps.count > 1 else { return nil }
        let estimates = steps.map(\.estimatedMinutes).filter { (1...1440).contains($0) }
        guard !estimates.isEmpty else { return nil }
        let total = "About " + effortLabel(estimates.reduce(0, +)) + " of work"
        let missing = steps.count - estimates.count
        if missing == 0 { return total }
        return total + " · " + String(missing) + (missing == 1 ? " task still needs an estimate" : " tasks still need estimates")
    }

    var effortSummary: String? {
        estimatedMinutes > 0 ? "About " + Self.effortLabel(estimatedMinutes) : nil
    }

    func blockedReason(in tasks: [FocusTask]) -> String? {
        if let waitingFor { return "Waiting for " + waitingFor }
        let ids = prerequisiteIDs
        guard !ids.isEmpty else { return nil }
        let pending = tasks.filter { !$0.isCompleted && ids.contains($0.id) }
        guard let first = pending.first else { return nil }
        return "After “" + first.title + "”" + (pending.count > 1 ? " and \(pending.count - 1) more" : "")
    }
}

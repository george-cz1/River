import Foundation
import SwiftData
import CryptoKit

/// A flexible list for one local day. A work estimate never reserves calendar
/// time, changes a deadline, or grants permission to schedule an alert.
struct DayPlan {
    struct Row: Identifiable, Equatable {
        let id: UUID
        let title: String
        let timing: String?
        let day: Date?
        let estimate: Int
        let preparation: Bool
        let order: Int
        let created: Date
        let revision: String

        init(_ task: FocusTask) {
            id = task.id
            title = task.title
            day = task.timingDay
            timing = task.timingContext
            preparation = task.reminderTiming?.preparation == true
            estimate = max(0, task.estimatedMinutes)
            order = task.sortOrder
            created = task.createdAt
            revision = DayPlan.digest([title, timing ?? "", String(estimate),
                String(day?.timeIntervalSince1970 ?? 0), String(created.timeIntervalSince1970)])
        }
    }

    static func digest(_ fields: [String]) -> String {
        Data(SHA256.hash(data: Data(fields.map { "\($0.utf8.count):\($0)" }.joined().utf8))).base64EncodedString()
    }

    struct DateKey: Codable, Equatable {
        let start: Date
        let zone: String
        init(_ date: Date = .now, calendar: Calendar = .current) {
            start = calendar.startOfDay(for: date)
            zone = calendar.timeZone.identifier
        }
    }

    struct Choice: Codable, Equatable {
        let id: UUID
        let revision: String
        init(_ row: Row) { id = row.id; revision = row.revision }
    }

    struct Draft: Codable, Equatable {
        var date = DateKey()
        var minutes: Int
        var choices: [Choice]
        var inventory: [Choice]
        var startOnly: UUID?
        var startMinutes: Int?

        func workMinutes(_ row: Row) -> Int {
            if startOnly == row.id, let startMinutes { return startMinutes }
            return row.estimate
        }

        func total(_ rows: [Row]) -> Int {
            rows.reduce(0) { min(100_000, $0 + min(100_000, workMinutes($1))) }
        }

        func isCurrent(_ rows: [Row], now: Date = .now) -> Bool {
            date == DateKey(now) && inventory == rows.map(Choice.init)
        }

        func selected(in rows: [Row]) -> [Row] {
            let map = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
            return choices.compactMap { choice in
                guard let row = map[choice.id], row.revision == choice.revision else { return nil }
                return row
            }
        }

        mutating func toggle(_ row: Row) {
            if choices.contains(Choice(row)) { choices.removeAll { $0.id == row.id } }
            else { choices.append(Choice(row)) }
        }
    }

    static func rows(_ tasks: [FocusTask], selection: String = "") -> [Row] {
        // Ambiguous IDs cannot safely be used as action targets.
        var seen = Set<UUID>()
        var duplicates = Set<UUID>()
        for task in tasks where !seen.insert(task.id).inserted { duplicates.insert(task.id) }
        return FocusTask.actionable(tasks.filter { !$0.isCompleted && !duplicates.contains($0.id) })
            .filter { $0.excludedFromPlanning != true }
            .map(Row.init).sorted { a, b in
                if a.id != b.id {
                    if a.id.uuidString == selection { return true }
                    if b.id.uuidString == selection { return false }
                }
                if a.day != b.day { return (a.day ?? .distantFuture) < (b.day ?? .distantFuture) }
                if a.preparation != b.preparation { return a.preparation }
                if a.order != b.order { return a.order < b.order }
                if a.created != b.created { return a.created > b.created }
                return a.id.uuidString < b.id.uuidString
            }
    }

    static func remaining(_ now: Date = .now, calendar: Calendar = .current) -> Int {
        guard let end = calendar.dateInterval(of: .day, for: now)?.end else { return 0 }
        return max(0, Int(end.timeIntervalSince(now) / 60))
    }

    // Hints only change a preview. The model supplies verbatim phrases from the
    // latest answer. Resolve an exact, unambiguous reference against local rows.
    struct Hints: Codable, Equatable {
        var minutes: Int?
        var first: Choice?
        var firstMinutes: Int?
        var later = Set<UUID>()

        mutating func apply(time: String?, start: String?, deferTask: String?, workTime: String? = nil, answer: String, rows: [Row]) {
            func words(_ text: String) -> [String] {
                text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            }
            let source = " " + words(answer).joined(separator: " ") + " "
            func grounded(_ phrase: String) -> Bool {
                source.contains(" " + words(phrase).joined(separator: " ") + " ")
            }
            func resolve(_ phrase: String?) -> Row? {
                guard let phrase, grounded(phrase) else { return nil }
                let ignore: Set<String> = ["a", "the", "an", "my", "to", "for", "it", "this", "that", "and"]
                let keys = Set(words(phrase)).subtracting(ignore)
                guard !keys.isEmpty else { return nil }
                let matches = rows.filter { keys.isSubset(of: Set(words($0.title))) }
                return matches.count == 1 ? matches.first : nil
            }
            if let time, grounded(time), let amount = DayPlan.budget(time) { minutes = amount }
            let promoted = resolve(start)
            let deferred = resolve(deferTask)
            if let promoted, promoted.id != deferred?.id {
                if first != Choice(promoted) { firstMinutes = nil }
                first = Choice(promoted)
                later.remove(promoted.id)
            }
            if let deferred, deferred.id != promoted?.id {
                later.insert(deferred.id)
                if first?.id == deferred.id { first = nil; firstMinutes = nil }
            }
            if first != nil, let workTime, grounded(workTime), let amount = DayPlan.budget(workTime) {
                firstMinutes = amount
            }
        }
    }

    static func propose(_ rows: [Row], minutes: Int, now: Date = .now, hints: Hints = Hints()) -> Draft {
        var available = max(0, min(remaining(now), minutes))
        var draft = Draft(date: DateKey(now), minutes: available, choices: [], inventory: rows.map(Choice.init))
        let end = Calendar.current.dateInterval(of: .day, for: now)?.end ?? now
        let first = rows.first { Choice($0) == hints.first }
        let ranked = first.map { focus in [focus] + rows.filter { $0.id != focus.id } } ?? rows
        for row in ranked where available > 0 {
            guard !hints.later.contains(row.id) else { continue }
            // “Tomorrow morning” describes when to do the task. “By tomorrow”
            // is a deadline that may need preparation today.
            if let day = row.day, day >= end && !row.preparation { continue }
            if first?.id == row.id, let minutes = hints.firstMinutes {
                draft.startOnly = row.id
                draft.startMinutes = min(minutes, available)
                draft.choices.append(Choice(row))
                available -= min(minutes, available)
                continue
            }
            if row.estimate == 0 {
                if first?.id == row.id { draft.choices.append(Choice(row)) }
                continue
            }
            if row.estimate > available {
                // Offer a start on the priority task rather than silently replacing
                // it with shorter errands. The original estimate stays in Flow.
                guard draft.choices.isEmpty, available >= 5, first?.id == row.id || row.preparation else { continue }
                draft.startOnly = row.id
                draft.startMinutes = available
                draft.choices.append(Choice(row))
                break
            }
            draft.choices.append(Choice(row))
            available -= row.estimate
        }
        return draft
    }

    static func budget(_ input: String) -> Int? {
        let text = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard let match = text.wholeMatch(of: #/(?:(?:i have|i've got|i’ve got) )?([0-9]{1,3}) (minutes?|mins?|hours?|hrs?)(?: free| today)?/#),
              let amount = Int(match.1), amount > 0 else { return nil }
        let minutes = amount * (match.2.hasPrefix("h") ? 60 : 1)
        return minutes <= 1440 ? minutes : nil
    }
}

/// Device-only. The checkpoint references journal entries instead of copying
/// their text. Protect the pending question and unfinished reply at rest.
@MainActor @Observable
final class DayPlanStore {
    static let shared = DayPlanStore()
    struct Checkpoint: Codable {
        let date: DayPlan.DateKey
        let notes: [UUID]
        let tasks: [UUID]
        let question: String?
        let answer: String
        let draft: DayPlan.Draft?
        let review: Bool
        let signature: String
        var hints: DayPlan.Hints? = nil
    }
    struct State: Codable {
        var checkpoint: Checkpoint?
        var accepted: DayPlan.Draft?
    }
    private let file: URL
    private(set) var state = State()
    private(set) var failed = false

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "DayPlans")) {
        file = directory.appending(path: "today.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            state = try JSONDecoder().decode(State.self, from: Data(contentsOf: file))
            expire()
        } catch { failed = true }
    }

    @discardableResult
    private func write(_ next: State) -> Bool {
        do {
            var directory = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var flags = URLResourceValues()
            flags.isExcludedFromBackup = true
            try directory.setResourceValues(flags)
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
            state = next
            failed = false
            return true
        } catch { failed = true; return false }
    }

    func expire(now: Date = .now) {
        var next = state
        if next.checkpoint?.date != DayPlan.DateKey(now) { next.checkpoint = nil }
        if next.accepted?.date != DayPlan.DateKey(now) { next.accepted = nil }
        if state.checkpoint?.date != next.checkpoint?.date || state.accepted?.date != next.accepted?.date {
            write(next)
        }
    }

    @discardableResult
    func save(_ checkpoint: Checkpoint?) -> Bool {
        write(State(checkpoint: checkpoint, accepted: state.accepted))
    }

    func accept(_ draft: DayPlan.Draft) -> Bool {
        write(State(checkpoint: nil, accepted: draft))
    }

    func slice(for task: FocusTask, now: Date = .now) -> Int? {
        guard let accepted = state.accepted, accepted.date == DayPlan.DateKey(now),
              accepted.startOnly == task.id, accepted.choices.contains(DayPlan.Choice(DayPlan.Row(task))) else { return nil }
        return accepted.startMinutes
    }

    func order(for tasks: [FocusTask], now: Date = .now) -> [UUID] {
        guard let accepted = state.accepted, accepted.date == DayPlan.DateKey(now) else { return [] }
        return accepted.selected(in: DayPlan.rows(tasks)).map(\.id)
    }
}

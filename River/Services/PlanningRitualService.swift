import Foundation
import SwiftData

@MainActor
enum PlanningRitualService {
    struct Note: Encodable {
        let date: Date
        let type: String
        let kind: String?
        let origin: String?
        let confirmedAt: Date?
        let question: String?
        let text: String

        init(_ entry: JournalEntry, learned: Bool = false) {
            date = entry.createdAt
            type = entry.resolvedType.rawValue
            kind = learned ? entry.learnedKind : entry.memoryKind
            origin = learned ? "stated, temporary" : nil
            confirmedAt = entry.memoryConfirmedAt
            question = !learned && entry.memoryCorrection == nil ? entry.planningQuestion.map { String($0.prefix(240)) } : nil
            text = learned ? (entry.learnedQuote ?? "") : String(entry.planningText.prefix(400))
        }
    }

    struct Completion: Encodable {
        let title: String
        let completedAt: Date
    }

    struct Request: Encodable {
        let now: Date
        let timeZone: String
        let openTasks: [String]
        let recentlyFinished: [Completion]
        let profile: String?
        let prioritized: [Note]
        let recent: [Note]
        let conversation: [String]
    }

    // Display the original wording with its source zone. A scheduled alert is a
    // separate instant, never a guessed deadline or a suggested preparation time.
    static func taskContext(_ task: FocusTask, alert: Date?) -> String {
        var value = String(task.title.prefix(160))
        if let timing = task.timingContext {
            value += " (" + String(timing.prefix(180)) + (task.captureTimeZone.map { " " + $0 } ?? "") + ")"
        }
        if let effort = task.effortSummary { value += " · " + effort + " active" }
        if let waiting = task.waitingFor { value += " · Waiting for " + waiting }
        if let alert { value += " · Reminder " + alert.formatted(Date.ISO8601FormatStyle(timeZone: .current)) }
        return value
    }

    // Rebuild from the source on each turn so edits and exclusions take effect.
    static func payload(in context: ModelContext, openTasks: [FocusTask], selection: String,
                        sessionEntries: Set<UUID>, thread: [String], now: Date = Date(),
                        alerts: [UUID: Date] = [:]) throws -> String {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
        let distantPast = Date.distantPast
        var finished = FetchDescriptor<FocusTask>(
            predicate: #Predicate { $0.isCompleted && ($0.excludedFromPlanning ?? false) == false && ($0.completedAt ?? distantPast) >= cutoff },
            sortBy: [SortDescriptor(\.completedAt, order: .reverse)]
        )
        finished.fetchLimit = 5
        let completions = try context.fetch(finished).compactMap { task -> Completion? in
            guard let date = task.completedAt else { return nil }
            return Completion(title: String(task.title.prefix(160)), completedAt: date)
        }

        let newest = [SortDescriptor(\JournalEntry.createdAt, order: .reverse)]
        var priority = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { $0.useForPlanning == true && ($0.memoryExpiresAt == nil || ($0.memoryExpiresAt ?? distantPast) > now) },
            sortBy: [SortDescriptor(\.memoryConfirmedAt, order: .reverse)] + newest
        )
        priority.fetchLimit = 64
        var recent = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { $0.createdAt >= cutoff && $0.useForPlanning == nil },
            sortBy: newest
        )
        recent.fetchLimit = 80
        let notes = try context.fetch(recent).filter { entry in
            !sessionEntries.contains(entry.id) && entry.planningEligible(at: now)
        }
        // Resolve each timing phrase once before sorting. Prefer the selected task,
        // then upcoming commitments, older unfinished items and undated tasks.
        let futureAlerts = alerts.filter { $0.value > now }
        let today = Calendar.current.startOfDay(for: now)
        let activeIDs = Set(openTasks.filter { !$0.isCompleted }.map(\.id))
        let ordered = openTasks.compactMap { task -> (task: FocusTask, next: Date?, timing: ReminderSuggestion?)? in
            guard !task.isCompleted, task.excludedFromPlanning != true, task.waitingFor == nil, activeIDs.isDisjoint(with: task.prerequisiteIDs) else { return nil }
            let timing = task.reminderTiming
            let day = timing.map(\.day).flatMap { $0 >= today ? $0 : nil }
            let next = [day, futureAlerts[task.id]].compactMap { $0 }.min()
            return (task, next, timing)
        }.sorted { lhs, rhs in
            let left = lhs.task.id.uuidString == selection
            let right = rhs.task.id.uuidString == selection
            if left != right { return left }
            if lhs.next != rhs.next { return (lhs.next ?? .distantFuture) < (rhs.next ?? .distantFuture) }
            if lhs.timing?.day != rhs.timing?.day {
                return (lhs.timing?.day ?? .distantFuture) < (rhs.timing?.day ?? .distantFuture)
            }
            if (lhs.timing?.preparation == true) != (rhs.timing?.preparation == true) { return lhs.timing?.preparation == true }
            if lhs.task.sortOrder != rhs.task.sortOrder { return lhs.task.sortOrder < rhs.task.sortOrder }
            if lhs.task.createdAt != rhs.task.createdAt { return lhs.task.createdAt > rhs.task.createdAt }
            return lhs.task.id.uuidString < rhs.task.id.uuidString
        }.map(\.task)
        // Use local matches to break ties in favour of projects mentioned in the active plan.
        func terms(_ text: String) -> Set<String> {
            Set(text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .filter { $0.count >= 4 }.map(String.init))
        }
        let focus = terms([ordered.first?.title ?? "", thread.last ?? ""].joined(separator: " "))
        let confirmed = try context.fetch(priority)
            .filter { !sessionEntries.contains($0.id) && $0.planningEligible(at: now) }
        func rhythm(_ kind: String?, _ text: String) -> DailyRhythm? {
            guard kind == MemoryKind.routine.rawValue || kind == MemoryKind.preference.rawValue else { return nil }
            return DailyRhythm.read(text)
        }
        let ranked = confirmed
            .filter { rhythm($0.memoryKind, $0.planningText)?.applies(now) != false }
            .map { ($0, terms(String($0.planningText.prefix(400))).intersection(focus).count) }
            .sorted { $0.1 > $1.1 }
        var prioritized = ranked.prefix(8).map { Note($0.0) }
        if let generation = LearningConsent.current, prioritized.count < 8 {
            var descriptor = FetchDescriptor<JournalEntry>(
                predicate: #Predicate { $0.learnedGeneration == generation && ($0.learnedUntil ?? distantPast) > now },
                sortBy: newest
            )
            descriptor.fetchLimit = 32
            // A kept statement wins. Different activities can coexist on the same
            // day. Prefer an explicit day, then the newest statement for that scope.
            var used = Set(prioritized.compactMap(\.kind))
            var activities = Set(ranked.compactMap { rhythm($0.0.memoryKind, $0.0.planningText)?.activity })
            let custom = Set(ranked.compactMap { pair in
                rhythm(pair.0.memoryKind, pair.0.planningText) == nil ? pair.0.memoryKind : nil
            })
            let suspended = StreamMemory.shared.suspendedUntil(at: now)
            let learned = try context.fetch(descriptor).filter {
                !sessionEntries.contains($0.id) && $0.learned(at: now, generation: generation) &&
                    suspended[DailyRhythm.normalized($0.learnedQuote ?? "")] == nil
            }.map { ($0, rhythm($0.learnedKind, $0.learnedQuote ?? "")) }
                .sorted { ($0.1?.specificity ?? 0) > ($1.1?.specificity ?? 0) }
            for (entry, pattern) in learned {
                guard let kind = entry.learnedKind else { continue }
                if let pattern {
                    guard !custom.contains(kind), pattern.applies(now),
                          activities.insert(pattern.activity).inserted else { continue }
                } else if !used.insert(kind).inserted { continue }
                prioritized.append(Note(entry, learned: true))
                if prioritized.count == 8 { break }
            }
        }
        // Keep priority and upcoming dates, then fill remaining space with relevant
        // titles and a rotating sample. Never grow model input with the backlog.
        let latest = thread.last ?? ""
        var subjectMatches = [UUID: String]()
        if latest.hasPrefix("A: "), let subjects = try? SharedSubjects.load(ordered, in: context) {
            let answer = String(latest.dropFirst(3).prefix(1197))
            for task in ordered {
                subjectMatches[task.id] = subjects.match(task, message: answer, purpose: .planning, at: now)
            }
        }
        let fixed = Array(ordered.prefix(5))
        let pool = Array(ordered.dropFirst(5))
        let named = pool.filter { subjectMatches[$0.id] != nil }
        let relevant = (named + pool.filter {
            subjectMatches[$0.id] == nil && !terms($0.title).isDisjoint(with: focus)
        }).prefix(2)
        let relevantIDs = Set(relevant.map(\.id))
        let rest = pool.filter { !relevantIDs.contains($0.id) }
        let offset = rest.isEmpty ? 0 : ((thread.count / 2) * 3) % rest.count
        let sample = fixed + Array(relevant) + Array((rest.dropFirst(offset) + rest.prefix(offset)).prefix(5 - relevant.count))
        let goals = Dictionary(grouping: ordered.filter(\.isProjectGoal), by: \.id)
        func contextualTitle(_ task: FocusTask) -> String {
            let title = taskContext(task, alert: futureAlerts[task.id])
                + (subjectMatches[task.id].map { " · Subject: " + $0 } ?? "")
            if task.isProjectGoal { return "Project goal: " + title }
            guard let id = task.projectID, let matches = goals[id], matches.count == 1,
                  let goal = matches.first else { return title }
            return title + " · Goal: " + String(goal.projectSummary.prefix(200))
        }
        let request = Request(
            now: now, timeZone: TimeZone.current.identifier,
            openTasks: sample.map(contextualTitle),
            recentlyFinished: completions,
            profile: StreamMemory.shared.profile(at: now, tagged: true),
            prioritized: prioritized,
            recent: notes.prefix(8).map { Note($0) },
            conversation: thread.suffix(8).map { String($0.prefix(1200)) }
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(request), as: UTF8.self)
    }
}

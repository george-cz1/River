// swiftc River/Models/DailyRhythm.swift River/Models/{JournalEntry,FocusTask,ReminderSuggestion,ConversationMemory}.swift River/Services/{PlanningRitualService,DayPlan}.swift Checks/DayPlanChecks.swift -o /tmp/river-day && /tmp/river-day
import Foundation
import SwiftData

enum ThoughtType: String { case task, reminder, idea, worry, reflection, gratitude, venting, decision }
struct ProposedTask { var title: String; var estimatedMinutes: Int; var category: ThoughtType; var rationale: String; var isMultiStep: Bool; var timingPhrase: String? }

@main struct Check {
    @MainActor static func main() throws {
        let calendar = Calendar.current
        let now = calendar.startOfDay(for: .now).addingTimeInterval(3600 * 8)
        let container = try ModelContainer(for: JournalEntry.self, FocusTask.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let db = container.mainContext
        let tasks = (0..<48).map { n in
            let task = FocusTask(title: "Action \(n)", sortOrder: n)
            task.estimatedMinutes = 15
            db.insert(task)
            return task
        }
        tasks[1].estimatedMinutes = 0
        tasks[2].estimatedMinutes = 120
        tasks[44].title = tasks[43].title
        tasks[46].timingPhrase = "by tomorrow"
        tasks[46].capturedAt = now
        tasks[46].captureTimeZone = TimeZone.current.identifier
        tasks[47].excludedFromPlanning = true
        tasks[47].title = "Secret"
        try db.save()
        tasks[40].timingPhrase = "tomorrow morning"
        tasks[40].capturedAt = now
        tasks[40].captureTimeZone = TimeZone.current.identifier
        tasks[41].title = "Send Mira the proposal"
        tasks[42].title = "Pay invoice"
        let rows = DayPlan.rows(tasks)
        var hints = DayPlan.Hints()
        let words = "I have 30 minutes today. Leave the invoice until later and start with the proposal."
        hints.apply(time: "30 minutes", start: "the proposal", deferTask: "invoice", answer: words, rows: rows)
        precondition(hints.first?.id == tasks[41].id && hints.minutes == 30 && hints.later.contains(tasks[42].id))
        var step = hints
        step.apply(time: nil, start: nil, deferTask: nil, workTime: "10 minutes", answer: "Take 10 minutes for the intro", rows: rows)
        let partial = DayPlan.propose(rows, minutes: 45, now: now, hints: step)
        precondition(partial.startMinutes == 10 && partial.minutes == 45 && partial.startOnly == tasks[41].id)
        let short = DayPlan.propose(rows, minutes: 10, now: now, hints: hints)
        precondition(short.startOnly == tasks[41].id && short.total(short.selected(in: rows)) == 10)
        precondition(tasks[41].estimatedMinutes == 15)
        let result = DayPlan.propose(rows, minutes: 900, now: now, hints: hints)
        precondition(result.choices.first?.id == tasks[41].id)
        precondition(!result.choices.contains { $0.id == tasks[40].id || $0.id == tasks[42].id })
        var invalid = DayPlan.Hints()
        invalid.apply(time: "60 minutes", start: "invoice", deferTask: "Action 43", answer: "Action 43", rows: rows)
        precondition(invalid == DayPlan.Hints())
        precondition(rows.count == 47 && rows.first?.id == tasks[46].id)
        precondition(DayPlan.rows(Array(tasks.prefix(10))).count == 10)
        precondition(DayPlan.rows(tasks + [tasks[0]]).count == 46)
        precondition(DayPlan.rows(tasks, selection: tasks[40].id.uuidString).first?.id == tasks[40].id)
        precondition(DayPlan.budget("I have 1 hour.") == 60)
        precondition(DayPlan.budget("30 minutes") == 30)
        precondition(DayPlan.budget("I have a 30 minute meeting") == nil)
        precondition(DayPlan.budget("0 hours") == nil)
        let draft = DayPlan.propose(rows, minutes: 45, now: now)
        precondition(draft.choices.count == 3 && draft.choices.first?.id == tasks[46].id)
        precondition(draft.total(draft.selected(in: rows)) == 45)
        precondition(!draft.choices.contains { $0.id == tasks[1].id || $0.id == tasks[2].id })
        precondition(draft.isCurrent(rows, now: now))
        precondition(!draft.isCurrent(DayPlan.rows(tasks + [FocusTask(title: "New")]), now: now))
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        precondition(!draft.isCurrent(rows, now: tomorrow))
        let late = calendar.dateInterval(of: .day, for: now)!.end.addingTimeInterval(-60)
        precondition(DayPlan.propose(rows, minutes: 45, now: late).choices.isEmpty)
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DayPlanStore(directory: directory)
        precondition(store.save(.init(date: draft.date, notes: [], tasks: [], question: "What's next?", answer: "Draft", draft: draft, review: true, signature: "test")))
        let restored = DayPlanStore(directory: directory)
        precondition(restored.state.checkpoint?.draft == draft && restored.state.checkpoint?.answer == "Draft")
        precondition(restored.accept(draft))
        let accepted = DayPlanStore(directory: directory)
        precondition(accepted.state.checkpoint == nil && accepted.order(for: tasks, now: now).count == 3)
        tasks[46].title = "Changed"
        precondition(!draft.isCurrent(DayPlan.rows(tasks), now: now))
        precondition(accepted.order(for: tasks, now: now).count == 2)
        tasks[0].setCompleted(true)
        precondition(accepted.order(for: tasks, now: now).count == 1)
        precondition(accepted.order(for: tasks, now: tomorrow).isEmpty)
        accepted.expire(now: tomorrow)
        precondition(accepted.state.accepted == nil)
        func payload(_ count: Int) throws -> ([String], [String]) {
            let thread = (0..<count).map { "line \($0)" }
            let str = try PlanningRitualService.payload(in: db, openTasks: tasks, selection: "", sessionEntries: [], thread: thread, now: now)
            precondition(!str.contains("Secret"))
            let body = try JSONSerialization.jsonObject(with: Data(str.utf8)) as! [String: Any]
            return (body["openTasks"] as! [String], body["conversation"] as! [String])
        }
        let a = try payload(0)
        let b = try payload(14)
        precondition(a.0.count == 10 && b.0.count == 10 && a.0 != b.0)
        precondition(b.1.count == 8 && b.1.last == "line 13")
        let prep = FocusTask(title: "Send the figures")
        prep.capturedAt = ISO8601DateFormatter().date(from: "2026-12-15T09:00:00+05:30")
        prep.captureTimeZone = "Asia/Kolkata"
        prep.timingPhrase = "the day before"
        prep.timingAnchor = ReminderSuggestion.eventAnchor(for: prep.timingPhrase, in: "Reviews on Friday. Send the figures the day before.")
        db.insert(prep)
        try db.save()
        let reader = ModelContext(container)
        let fetched = try reader.fetch(FetchDescriptor<FocusTask>()).first { $0.id == prep.id }!
        let row = DayPlan.Row(fetched)
        precondition(row.day == ISO8601DateFormatter().date(from: "2026-12-17T00:00:00+05:30"))
        precondition(!row.preparation && fetched.suggestedReminder(at: prep.capturedAt!) == nil)
        let goal = FocusTask(title: "Launch River")
        goal.timingPhrase = "within the next two weeks"
        goal.capturedAt = prep.capturedAt
        goal.captureTimeZone = prep.captureTimeZone
        let testing = FocusTask(title: "Test River")
        testing.timingPhrase = "for at least a week before I launch it"
        testing.capturedAt = prep.capturedAt
        testing.captureTimeZone = prep.captureTimeZone
        let milk = FocusTask(title: "Buy milk")
        let initial = ProjectLink.read(Data(#"{"project":{"goal":"N1","steps":[2]}}"#.utf8))!
        precondition(initial.attach(to: [goal,testing,milk], existing: [:]) == goal.id)
        precondition(goal.isProjectGoal && testing.projectID == goal.id && milk.projectID == nil)
        precondition(goal.timingDay == ISO8601DateFormatter().date(from: "2026-12-29T00:00:00+05:30"))
        precondition(goal.suggestedReminder(at: prep.capturedAt!) == nil)
        precondition(testing.timingDay == nil && testing.timingContext == "At least 7 days")
        let steps = (1...8).map { FocusTask(title: "Step " + String($0)) }
        let link = ProjectLink(goal: "P1", steps: Array(1...8))
        precondition(link.attach(to: steps, existing: [:]) == nil)
        precondition(link.attach(to: [milk], existing: ["P1":goal.id]) == nil && milk.projectID == nil)
        precondition(link.attach(to: steps, existing: ["P1":goal.id]) == goal.id)
        let items = [goal,testing,milk] + steps
        for item in items { db.insert(item) }
        try db.save()
        let projectReader = ModelContext(container)
        let savedItems = try projectReader.fetch(FetchDescriptor<FocusTask>()).filter { $0.projectID == goal.id }
        precondition(savedItems.count == 10 && DayPlan.rows(savedItems).count == 9)
        let eligibleSteps = try FocusTask.projectSteps(goal.id, in: projectReader)
        precondition(eligibleSteps.count == 9 && eligibleSteps.contains { $0.id == testing.id })
        testing.excludedFromPlanning = true
        try db.save()
        let hiddenSteps = try FocusTask.projectSteps(goal.id, in: ModelContext(container))
        precondition(hiddenSteps.count == 8 && !hiddenSteps.contains { $0.id == testing.id })
        testing.excludedFromPlanning = nil
        try db.save()
        let related = try PlanningRitualService.payload(in: db, openTasks: items, selection: "", sessionEntries: [], thread: [], now: now)
        precondition(related.contains("Goal: Launch River") && related.contains("At least 7 days"))
        goal.excludedFromPlanning = true
        let redacted = try PlanningRitualService.payload(in: db, openTasks: items, selection: "", sessionEntries: [], thread: [], now: now)
        precondition(!redacted.contains("Launch River"))
        goal.excludedFromPlanning = false
        for step in steps + [testing] { step.setCompleted(true) }
        precondition(DayPlan.rows(items).contains { $0.id == goal.id })
        let exact = "Proofread for 45 minutes"
        precondition(TaskWork.minutes(15, phrase: "45 minutes", source: exact, message: exact) == 45)
        precondition(TaskWork.minutes(15, phrase: "5 minutes", source: exact, message: exact) == 15)
        precondition(TaskWork.minutes(nil, phrase: "2 hours", source: exact, message: exact) == 0)
        precondition(TaskWork.minutes(99999, phrase: nil, source: nil, message: nil) == 0)
        let deadline = "Email him in 45 minutes"
        precondition(TaskWork.minutes(5, phrase: "45 minutes", source: deadline, message: deadline) == 5)
        let work = ["Upload", "Proofread", "Cover", "Respond", "Submit"].map { FocusTask(title: $0) }
        let workGoal = FocusTask(title: "Publish")
        let workspace = [workGoal] + work
        for task in workspace { task.projectID = workGoal.id; db.insert(task) }
        work[1].estimatedMinutes = 45
        work[2].estimatedMinutes = 90
        TaskWork.apply([.init(after:["N2"]), .init(), .init(), .init(waitingFor:"editor feedback"),
                        .init(after:["N1","N3"])], to: work, existing: [:])
        try db.save()
        let stored = try FocusTask.projectSteps(workGoal.id, in: ModelContext(container))
        precondition(stored.first { $0.id == work[0].id }?.prerequisiteIDs == [work[1].id])
        precondition(stored.first { $0.id == work[3].id }?.waitingFor == "editor feedback")
        precondition(DayPlan.rows(workspace).map(\.title).sorted() == ["Cover","Proofread"])
        precondition(work[0].blockedReason(in: workspace) == "After “Proofread”")
        precondition(work[2].effortSummary == "About 1 hr 30 min")
        workGoal.estimatedMinutes = 120
        precondition(FocusTask.totalEffort(workspace) == "About 2 hr 15 min of work · 3 tasks still need estimates")
        precondition(FocusTask.totalEffort([work[1], work[2]]) == "About 2 hr 15 min of work")
        work[1].excludedFromPlanning = true
        precondition(DayPlan.rows(workspace).map(\.title) == ["Cover"])
        let pending = try PlanningRitualService.payload(in: db, openTasks: workspace, selection:"", sessionEntries: [], thread: [], now: now)
        precondition(!pending.contains("Upload") && !pending.contains("Respond") && pending.contains("Cover"))
        work[1].setCompleted(true)
        precondition(DayPlan.rows(workspace).map(\.title).sorted() == ["Cover","Upload"])
        work[0].setCompleted(true)
        precondition(!DayPlan.rows(workspace).contains { $0.title == "Submit" })
        work[2].setCompleted(true)
        precondition(DayPlan.rows(workspace).map(\.title) == ["Submit"])
        work[2].setCompleted(false)
        precondition(!DayPlan.rows(workspace).contains { $0.title == "Submit" })
        let refs = (1...5).map { FocusTask(title: "New step " + String($0)) }
        for task in refs { task.projectID = workGoal.id }
        TaskWork.apply([.init(after:["N2"]), .init(after:["N1"]), .init(after:["N3"]),
                        .init(after:["S1"]), .init(after:["N100"])], to: refs, existing: ["S1":work[2].id])
        precondition(refs.map(\.prerequisiteIDs) == [[],[],[],[work[2].id],[]])
        print("Day plan checks passed")
    }
}

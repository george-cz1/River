// swiftc River/Models/DailyRhythm.swift River/Models/{JournalEntry,FocusTask,ReminderSuggestion,ConversationMemory}.swift River/Models/StreamPolicy.swift River/Services/{StreamMemory,ThoughtIndex,PlanningRitualService}.swift Checks/PlanningMemoryChecks.swift -o /tmp/river-memory && /tmp/river-memory
import Foundation
import SwiftData
enum ThoughtType: String { case task, reminder, idea, worry, reflection, gratitude, venting, decision }
struct ProposedTask { var title: String; var estimatedMinutes: Int; var category: ThoughtType; var rationale: String; var isMultiStep: Bool; var timingPhrase: String? }
@main struct Check {
    @MainActor static func main() throws {
        let store = try ModelContainer(for: JournalEntry.self, FocusTask.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let db = store.mainContext
        let answer = JournalEntry(text: "Friday", type: .reflection)
        answer.planningQuestion = "When is the draft due?"
        let worry = JournalEntry(text: "private", type: .worry)
        let excluded = JournalEntry(text: "excluded", type: .decision)
        excluded.useForPlanning = false
        let pin = JournalEntry(text: "morning", type: .idea)
        pin.createdAt = Date(timeIntervalSince1970: 1)
        pin.useForPlanning = true
        let done = FocusTask(title: "sent")
        done.createdAt = pin.createdAt
        done.setCompleted(true)
        let old = FocusTask(title: "unknown")
        old.isCompleted = true
        for note in [answer,worry,excluded,pin] { db.insert(note) }
        db.insert(done)
        db.insert(old)
        try db.save()
        func read(_ ids: Set<UUID>) throws -> String {
            try PlanningRitualService.payload(in: db, openTasks: [], selection: "", sessionEntries: ids, thread: [])
        }
        let first = try read([])
        for word in ["draft","Friday","sent","morning"] { precondition(first.contains(word), word) }
        for word in ["excluded","private","unknown"] { precondition(!first.contains(word),word) }
        done.setCompleted(false)
        pin.useForPlanning = false
        try db.save()
        let second = try read([answer.id])
        for word in ["Friday","morning","sent"] { precondition(!second.contains(word),word) }
        let now = Date()
        try answer.setMemory(true, kind: .routine, wording: "Yoga on Tuesdays", expires: now.addingTimeInterval(60), in: db)
        let task = FocusTask(title:"Invisible")
        task.excludedFromPlanning = true
        db.insert(task)
        try db.save()
        func payload(_ now: Date) throws -> String {
            try PlanningRitualService.payload(in: db, openTasks: [task], selection: "", sessionEntries: [], thread: [], now: now)
        }
        let edited = try payload(now)
        precondition(edited.contains("Yoga on Tuesdays") && edited.contains("Routine"))
        precondition(!edited.contains("Friday") && !edited.contains("draft") && !edited.contains("Invisible"))
        let expired = try payload(now.addingTimeInterval(60))
        precondition(!expired.contains("Yoga") && !expired.contains("Friday"))
        try answer.setMemory(false, in: db)
        let forgotten = try payload(now)
        precondition(answer.text == "Friday" && answer.memoryCorrection == nil && !forgotten.contains("Friday"))
        task.setCompleted(true)
        try db.save()
        let closed = try payload(Date())
        precondition(!closed.contains("Invisible"))
        let profileKey = LearningConsent.profileKey
        let previous = UserDefaults.standard.string(forKey: profileKey)
        defer { UserDefaults.standard.set(previous, forKey: profileKey) }
        UserDefaults.standard.set("Fictional museum project", forKey: profileKey)
        let confirmed = try payload(now)
        precondition(confirmed.contains("Fictional museum project"))
        UserDefaults.standard.removeObject(forKey: profileKey)
        let forgottenProfile = try payload(now)
        precondition(!forgottenProfile.contains("Fictional museum project"))
        try checkLearning(in: db, now: now)
        let project = JournalEntry(text: "Juniper research", type: .idea)
        db.insert(project)
        try project.setMemory(true, kind: .project, now: now.addingTimeInterval(-10), in: db)
        for i in 0..<10 {
            let extra = JournalEntry(text: "Other note " + String(i), type: .idea)
            db.insert(extra)
            try extra.setMemory(true, in: db)
        }
        let focus = FocusTask(title: "Write Juniper proposal")
        db.insert(focus)
        try db.save()
        func selected() throws -> String {
            try PlanningRitualService.payload(in: db, openTasks: [focus], selection: focus.id.uuidString,
                                              sessionEntries: [], thread: [])
        }
        let matched = try selected()
        let data = try JSONSerialization.jsonObject(with: Data(matched.utf8)) as! [String:Any]
        let pins = data["prioritized"] as! [[String:Any]]
        precondition(pins.count == 8 && pins.first?["text"] as? String == "Juniper research")
        db.delete(project)
        try db.save()
        let deleted = try selected()
        precondition(!deleted.contains("Juniper research"))
        let call = FocusTask(title: "Call the printer", sortOrder: 900)
        let oldAlert = FocusTask(title: "Past alert")
        let backlog = (1...20).map { FocusTask(title: "Backlog " + String($0)) }
        let scheduled = now.addingTimeInterval(600)
        let timed = try PlanningRitualService.payload(in: db, openTasks: backlog + [call, task, done, oldAlert],
            selection: "", sessionEntries: [], thread: [], now: now,
            alerts: [call.id: scheduled, task.id: scheduled, oldAlert.id: now.addingTimeInterval(-600)])
        let tasks = (try JSONSerialization.jsonObject(with: Data(timed.utf8)) as! [String: Any])["openTasks"] as! [String]
        precondition(tasks.count == 10 && tasks.first?.hasPrefix("Call the printer · Reminder ") == true)
        precondition(tasks.filter { $0.contains("· Reminder") }.count == 1 && !timed.contains("Invisible"))
        print("Planning memory checks passed")
    }
}

extension Check {
    @MainActor static func checkLearning(in db: ModelContext, now: Date) throws {
        let defaults = UserDefaults.standard
        let old = defaults.string(forKey: LearningConsent.key)
        defer { defaults.set(old, forKey: LearningConsent.key) }
        let generation = UUID().uuidString
        let note = JournalEntry(text: "I work best in the morning.", type: .reflection)
        db.insert(note)
        func match(_ text: String, _ kind: String, source: String? = nil) -> ConversationMemory.Suggestion? {
            let entry = JournalEntry(text: text, type: .reflection)
            return ConversationMemory(kind: kind, evidence: text, subject: "self")
                .validate(source: source ?? text, note: entry)
        }
        precondition(match("I'm a founder.", "Role")?.automatic == true)
        precondition(match("I go to the gym on weekdays.", "Routine")?.automatic == true)
        precondition(match("I'm building River.", "Project")?.automatic == false)
        precondition(match("I'm a founder.", "Role", source: "My friend said I'm a founder.") == nil)
        precondition(match("I work best in the morning.", "Preference", source: "I work best in the morning. Don’t remember this.") == nil)
        precondition(match("I am not a founder.", "Role") == nil)
        precondition(match("I used to be a founder.", "Role") == nil)
        precondition(match("I am a designer.", "Role", source: "I am a designer only today.") == nil)
        precondition(match("I am an engineer.", "Role", source: "I am a writer.") == nil)
        precondition(match("I have a diagnosis.", "Role")?.automatic != true)
        precondition(ConversationMemory.decode(Data(#"{"memoryVersion":1,"candidates":"bad"}"#.utf8)).isEmpty)
        let candidate = match(note.text, "Preference")!
        note.learn(candidate, generation: generation, captured: now)
        try db.save()
        func sent(_ date: Date, skipping: Set<UUID> = []) throws -> Bool {
            try PlanningRitualService.payload(in: db, openTasks: [], selection: "", sessionEntries: skipping, thread: [], now: date)
                .contains("work best")
        }
        defaults.set(LearningConsent.declined, forKey: LearningConsent.key)
        let off = try sent(now)
        defaults.set(UUID().uuidString, forKey: LearningConsent.key)
        let rotated = try sent(now)
        defaults.set(generation, forKey: LearningConsent.key)
        let active = try sent(now)
        let currentTurn = try sent(now, skipping: [note.id])
        let expired = try sent(note.learnedUntil!)
        precondition(!off && !rotated && active && !currentTurn && !expired)
        try note.setMemory(true, kind: .preference, wording: "Afternoons for writing", in: db)
        let corrected = try sent(now)
        precondition(!corrected && note.learnedQuote == nil)
        try note.setMemory(false, in: db)
        let forgotten = try sent(now)
        precondition(!forgotten && note.text == "I work best in the morning.")
    }
}

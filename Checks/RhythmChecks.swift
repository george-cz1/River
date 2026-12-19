// swiftc River/Models/{DailyRhythm,StreamPolicy,JournalEntry,FocusTask,ReminderSuggestion,ConversationMemory}.swift River/Services/{StreamMemory,ThoughtIndex,PlanningRitualService}.swift Checks/RhythmChecks.swift -o /tmp/river-rhythm && /tmp/river-rhythm
import Foundation
import SwiftData

enum ThoughtType: String { case task, reminder, idea, worry, reflection, gratitude, venting, decision }
struct ProposedTask { var title: String; var estimatedMinutes: Int; var category: ThoughtType; var rationale: String; var isMultiStep: Bool; var timingPhrase: String? }

@main struct RhythmChecks {
    @MainActor static func main() async throws {
        let uuid = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(uuid)
        let settings = UserDefaults(suiteName: uuid)!
        let old = UserDefaults.standard.string(forKey: LearningConsent.key)
        defer {
            settings.removePersistentDomain(forName: uuid)
            UserDefaults.standard.set(old, forKey: LearningConsent.key)
            try? FileManager.default.removeItem(at: directory)
        }
        let calendar = Calendar.current
        var us = Calendar(identifier: .gregorian)
        us.locale = Locale(identifier: "en_US")
        var india = us
        india.locale = Locale(identifier: "en_IN")
        let saturday = us.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 6))!
        let weekends = DailyRhythm.read("On weekends, I wake up at 9 am.")!
        precondition(weekends.applies(saturday, calendar: us))
        precondition(weekends.applies(saturday, calendar: india) == india.isDateInWeekend(saturday))
        let friday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 6))!
        let sunday = calendar.date(byAdding: .day, value: 2, to: friday)!
        let stream = StreamMemory(directory: directory, defaults: settings, now: friday)
        stream.enable()
        let token = stream.generation!
        let db = try ModelContainer(for: JournalEntry.self, FocusTask.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        UserDefaults.standard.set(uuid, forKey: LearningConsent.key)
        let early = "I wake up at 6 am on weekdays."
        let late = "On weekends, I wake up at 9 am."
        let gym = "I go to the gym at 7 am on weekdays."
        let work = "I work best in the morning."
        let change = "I wake up at 5 am on weekdays."
        let empty = Data(#"{"thread":null}"#.utf8)
        func thread(_ text: String, _ date: Date, data: Data) -> StreamMemory.Entry? {
            StreamMemory.candidate(data, source: text, reply: "", id: UUID(), date: date)
        }
        for bad in ["I want to run every morning.", "I went to the gym today.", "I used to work best in the morning.",
                    "I run tomorrow.", "I start work at 10 am.", "I might work from home on Fridays.", "I have class on Monday.",
                    "I take medication at 7 am every day.", "I am trying to run on weekdays.", "I wake up at 42:88.",
                    "She said I work best in the morning.", "I run every day. Don't remember this."] {
            let wrong = try JSONEncoder().encode(["thread": ["kind":"routine","words":bad]])
            precondition(thread(bad, friday, data: wrong) == nil, bad)
            precondition(DailyRhythm.read(bad) == nil, bad)
        }
        for (index, words) in [early,late,gym,work,change,"I start work at 10 am on weekdays.","I usually go to bed at 11 pm."].enumerated() {
            let date = friday.addingTimeInterval(Double(index - 10))
            guard let entry = thread(words, date, data: empty) else { fatalError(words) }
            stream.remember(entry, token: token, now: friday)
            let note = JournalEntry(text: words, type: .reflection)
            note.createdAt = date
            guard let match = ConversationMemory.suggestion([], source: words, note: note), match.automatic else { fatalError(words) }
            note.learn(match, generation: uuid, captured: date)
            db.mainContext.insert(note)
        }
        try db.mainContext.save()
        func plan(_ date: Date) throws -> String {
            try PlanningRitualService.payload(in: db.mainContext, openTasks: [], selection: "", sessionEntries: [], thread: [], now: date)
        }
        let weekday = try plan(friday)
        let weekend = try plan(sunday)
        precondition(weekday.contains("5 am") && weekday.contains("gym") && weekday.contains("work best") && !weekday.contains("6 am") && !weekday.contains("9 am"))
        precondition(weekend.contains("9 am") && !weekend.contains("gym") && !weekend.contains("5 am"))
        precondition(!stream.entries.contains { $0.words == early })
        let query = "When should I fit in a workout on Sunday? What time do I wake up?"
        let tomorrow = stream.relevant(to: query, token: token, now: friday)
        precondition(tomorrow.contains { $0.words == late } && !tomorrow.contains { $0.words == gym }, "matches \(tomorrow.map(\.words)), stored \(stream.entries.map(\.words))")
        precondition(stream.relevant(to: "Which color should I paint my kitchen?", token: token, now: friday).isEmpty)
        stream.disable()
        precondition(stream.relevant(to: query, token: token, now: friday).isEmpty)
        print("Rhythm checks passed")
        guard CommandLine.arguments.contains("--live") else { return }
        let key = try String(contentsOf: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".river-private/river-evaluation.txt"), encoding: .utf8)
        for text in [gym, "I want to start running on weekdays.", query, "I am skipping the gym today. What can I do with that time instead?"] {
            let matches = text == query ? tomorrow : (text.hasPrefix("I am skipping") ? [thread(gym, friday, data: empty)!] : [])
            let input = try StreamDialogue.input(text, recent: [], introduction: nil,
                memories: StreamMemory.hints(matches, now: friday), clock: RiverTime(friday), captured: RiverTime(friday))
            var request = URLRequest(url: URL(string: "https://river-proxy.river-proxy.workers.dev/plan")!)
            request.httpMethod = "POST"
            request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["systemPrompt":StreamDialogue.stream + ConversationMemory.capturePrompt + StreamMemory.instructions, "brainDump":input])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let result = StreamDialogue.read(data, message: text, meeting: false) else {
                print("Evaluation failed", (response as? HTTPURLResponse)?.statusCode ?? -1)
                exit(1)
            }
            print(String(decoding: data, as: UTF8.self))
            if text == query && (!result.reply.contains("9") || result.mode != .talk) { exit(1) }
            if text != gym && thread(text, friday, data: data)?.kind == .routine { exit(1) }
        }
    }
}

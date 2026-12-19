// swiftc River/Models/{DailyRhythm,StreamPolicy}.swift River/Services/StreamMemory.swift Checks/OpeningChecks.swift -o /tmp/river-open && /tmp/river-open
import Foundation

@main struct OpeningChecks {
    @MainActor static func main() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        calendar.locale = Locale(identifier: "en_IN")
        func day(_ hour: Int, _ minute: Int = 0, _ date: Int = 15) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: date, hour: hour, minute: minute))!
        }
        let memory = StreamMemory(directory: directory, defaults: defaults, now: day(8))
        memory.enable()
        let original = StreamOpening(cue: .idea, memoryID: nil, wording: "Where did you leave it?")
        precondition(original.questionForReply("In my sketchbook.") == original.wording)
        precondition(original.questionForReply("Different topic. Buy coffee.") == nil)
        let version = memory.dialogueVersion
        var resume = StreamCheckpoint(generation: memory.generation!, version: version,
                                      opening: original, draft: "Still working", updated: day(8))
        precondition(resume.valid(generation: memory.generation, version: version, now: day(10)))
        precondition(!resume.valid(generation: nil, version: version, now: day(10)))
        precondition(!resume.valid(generation: UUID(), version: version, now: day(10)))
        precondition(!resume.valid(generation: memory.generation, version: "changed", now: day(10)))
        precondition(!resume.valid(generation: memory.generation, version: version, now: day(9,0,16)))
        resume.opening = nil
        resume.introduction = Introduction(prompt: "How do you unwind?", summary: "I run.")
        resume.reviewing = true
        resume.edit = "I swim."
        let restored = try! JSONDecoder().decode(StreamCheckpoint.self, from: JSONEncoder().encode(resume))
        precondition(restored == resume)
        precondition(restored.valid(generation: memory.generation, version: version, now: day(9,0,16)))
        precondition(!restored.valid(generation: memory.generation, version: version, now: day(9,0,22)))
        func remember(_ words: String, _ kind: StreamMemory.Kind = .routine) -> UUID {
            let id = UUID()
            memory.remember(.init(id: id, date: day(8,0,14), kind: kind, words: words, question: nil),
                            token: memory.generation, now: day(8))
            return id
        }
        func visit(_ date: Date, fresh: Bool = false, reminder: Bool = false) -> StreamOpening? {
            if fresh { StreamOpening.reset(defaults) }
            return StreamOpening.visit(memory: memory, now: date, calendar: calendar,
                                       imminentReminder: reminder, defaults: defaults)
        }
        precondition(StreamOpening.acceptsHelp("Yes, please."))
        precondition(!StreamOpening.acceptsHelp("Yes, but remind me to call Sam."))
        _ = remember("I decided to take the train.", .decision)
        precondition(visit(day(8), fresh: true)?.cue == .morning)
        let source = StreamOpening.TaskSource(id: UUID(), fingerprint: Data([42]), time: day(10),
                                              expires: day(10), zone: calendar.timeZone.identifier, deadline: true)
        func timed(_ date: Date, reminder: Bool = false) -> StreamOpening? {
            StreamOpening.visit(memory: memory, now: date, calendar: calendar,
                                imminentReminder: reminder, task: source, defaults: defaults)
        }
        StreamOpening.reset(defaults)
        precondition(timed(day(8), reminder: true) == nil)
        let invitation = timed(day(8))!
        precondition(invitation.cue == .deadline && invitation.question.contains("10"))
        precondition(timed(day(8,3)) == invitation && visit(day(8,5)) == nil)
        precondition(timed(day(9))?.task == nil)
        precondition(!invitation.valid(in: memory, now: day(10)))
        let block = StreamOpening.TaskSource(id: UUID(), fingerprint: Data([43]), time: day(9),
                                             expires: day(9,15), zone: calendar.timeZone.identifier, deadline: false)
        StreamOpening.reset(defaults)
        let scheduled = StreamOpening.visit(memory: memory, now: day(8,55), calendar: calendar,
                                             task: block, defaults: defaults)
        precondition(scheduled?.cue == .plannedStart && scheduled?.question.contains("9") == true)
        precondition(timed(day(8,56)) == nil)
        let choice = remember("I am choosing a course.", .decision)
        _ = remember("I usually go to bed at 11 pm.")
        precondition(visit(day(23))?.cue == .night)
        _ = remember("I usually wake up at 6:30 am.")
        precondition(visit(day(23), fresh: true) == nil)
        precondition(visit(day(22,55), fresh: true) != nil && visit(day(23)) == nil)
        precondition(visit(day(0), fresh: true) == nil)
        precondition(visit(day(6,29), fresh: true) == nil)
        precondition(visit(day(6,30), fresh: true)?.memoryID == choice)
        let focus = remember("I work best in the mornings on weekdays.", .preference)
        precondition(visit(day(8), fresh: true)?.memoryID == focus)
        precondition(visit(day(8,0,20), fresh: true)?.memoryID == choice)
        let work = remember("I start work at 10 am on weekdays.")
        let before = visit(day(9), fresh: true)!
        precondition(before.cue == .beforeWork && before.memoryID == work)
        precondition(visit(day(9,5)) == before)
        precondition(visit(day(10), fresh: true)?.cue == .focusWindow)
        precondition(visit(day(9), fresh: true, reminder: true) == nil)
        precondition(visit(day(9), fresh: true) != nil)
        StreamOpening.dismiss(now: day(9), defaults: defaults)
        precondition(visit(day(12,59)) == nil)
        precondition(visit(day(13)) != nil)
        precondition(visit(day(8), fresh: true) != nil)
        precondition(visit(day(9)) != nil)
        precondition(visit(day(10)) == nil)
        precondition(visit(day(11)) != nil)
        memory.recordMessage(at: day(7,0,12))
        precondition(visit(day(9), fresh: true)?.cue == .afterBreak)
        memory.disable()
        precondition(!before.valid(in: memory, now: day(9)))
        precondition(visit(day(9))?.cue == .morning)
        memory.enable()
        _ = remember("I usually go to bed at 08:00.")
        _ = remember("I usually wake up at 16:00.")
        precondition(visit(day(13), fresh: true) == nil)
        precondition(visit(day(17), fresh: true) != nil)
        print("Opening checks passed")
    }
}

import Foundation

/// A local interpretation of a person's own words. No observation of app
/// usage, inferred free time, recurring task, notification or calendar block.
struct DailyRhythm: Equatable, Sendable {
    enum Activity: String, Sendable {
        case wake, bedtime, focus, gym, run, workout, write, walk, swim, remote, workStart, workEnd, meeting, classTime
    }
    enum Days: Equatable, Sendable {
        case daily, weekdays, weekends, weekday(Int)
    }
    let activity: Activity
    let days: Days
    var preference: Bool { activity == .focus }

    var specificity: Int {
        switch days {
        case .daily: 0
        case .weekdays, .weekends: 1
        case .weekday: 2
        }
    }

    func applies(_ date: Date, calendar: Calendar = .current) -> Bool {
        switch days {
        case .daily: true
        case .weekdays: !calendar.isDateInWeekend(date)
        case .weekends: calendar.isDateInWeekend(date)
        case .weekday(let day): calendar.component(.weekday, from: date) == day
        }
    }

    static func normalized(_ words: String) -> String {
        words.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".! "))
    }

    // Require the whole statement. A model label alone cannot turn a goal,
    // an experiment, someone else's routine or an exception into a pattern.
    static func read(_ words: String) -> Self? {
        guard words.count <= 180 else { return nil }
        var text = normalized(words)
        if let prefix = text.firstMatch(of: #/^on (weekdays|weekends|mondays|tuesdays|wednesdays|thursdays|fridays|saturdays|sundays),? (i .+)$/#) {
            text = String(prefix.2) + " on " + prefix.1
        }
        guard text.hasPrefix("i ") else { return nil }
        text.removeFirst(2)
        let usual = text.hasPrefix("usually ")
        if usual { text.removeFirst(8) }
        let verbs: [(String, Activity)] = [
            ("wake up", .wake), ("get up", .wake), ("go to bed", .bedtime), ("go to sleep", .bedtime),
            ("work best", .focus), ("do my best creative work", .focus), ("do my best work", .focus),
            ("prefer working", .focus), ("prefer writing", .focus), ("prefer doing creative work", .focus),
            ("prefer", .focus), ("go to the gym", .gym), ("run", .run), ("work out", .workout),
            ("write", .write), ("go for a walk", .walk), ("swim", .swim), ("work from home", .remote),
            ("start work", .workStart), ("finish work", .workEnd), ("have a team meeting", .meeting),
            ("have class", .classTime)
        ]
        guard let (verb, activity) = verbs.first(where: { text.hasPrefix($0.0 + " ") }) else { return nil }
        text.removeFirst(verb.count + 1)
        let names = ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"]
        var scope: Days?
        if let match = text.firstMatch(of: #/\b(?:(on|every) )?(weekday|weekend|day|monday|tuesday|wednesday|thursday|friday|saturday|sunday)(s?)\b/#) {
            guard match.1 == "every" || match.3 == "s" || usual ||
                  match.2 == "weekday" || match.2 == "weekend" else { return nil }
            switch match.2 {
            case "day":
                guard match.1 == "every" else { return nil }
                scope = .daily
            case "weekday": scope = .weekdays
            case "weekend": scope = .weekends
            default:
                guard let index = names.firstIndex(of: String(match.2)) else { return nil }
                scope = .weekday(index + 1)
            }
            text.removeSubrange(match.range)
            text = normalized(text)
        }
        let period = text.wholeMatch(of: #/(?:(?:in the|every|at) )?(morning|evening|afternoon|night)s?/#) != nil
        let hour = text.wholeMatch(of: #/(?:(?:at|around|by) )?(?:(?:0?[1-9]|1[0-2])(?::[0-5][0-9])? ?[ap]m|(?:[01][0-9]|2[0-3]):[0-5][0-9]|noon|midnight)/#) != nil
        guard period || hour || (scope != nil && text.isEmpty && activity != .focus) else { return nil }
        guard scope != nil || usual || activity == .focus || text.hasPrefix("every ") ||
              text.hasSuffix("s") else { return nil }
        return Self(activity: activity, days: scope ?? .daily)
    }

    // Only after read(_:) has validated the whole statement. Clock details do
    // not participate in equality, so a changed time replaces the old one.
    static func minute(in words: String) -> Int? {
        let text = normalized(words)
        if text.contains("midnight") { return 0 }
        if text.contains("noon") { return 720 }
        guard let time = text.firstMatch(of: #/\b([0-9]{1,2})(?::([0-9]{2}))? *(am|pm)?\b/#),
              var hour = Int(time.1) else { return nil }
        if let meridiem = time.3 { hour = hour % 12 + (meridiem == "pm" ? 12 : 0) }
        else if time.2 == nil { return nil }
        return hour * 60 + (time.2.flatMap { Int($0) } ?? 0)
    }

    static let guidance = routineGuidance(clarify: true)

    static func routineGuidance(clarify: Bool) -> String {
        let question = clarify ? " Ask one short question only if uncertainty affects the next step." : ""
        return """
        Treat stated routines as context and preferred hours as flexible. Protect an established commitment
        when suggesting a time. Never infer its duration or assume the rest of the day is free.
        A goal, trial, single event or temporary exception is not a routine. Respect today's exception.
        The latest correction wins.\(question)
        Never turn a routine into a recurring task, reminder or habit check-in.
        """
    }
}

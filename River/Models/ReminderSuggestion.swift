import Foundation

/// A proposal anchored to capture, never to the time the queue finished sorting.
struct ReminderSuggestion {
    let day: Date
    let time: Date?
    let preparation: Bool
    var deadline: Date? = nil

    struct FollowUp: Equatable {
        let start: Date
        let check: Date
    }

    func followUp(title: String, zone: String?, now: Date,
                  currentZone: String = TimeZone.current.identifier) -> FollowUp? {
        guard let zone, zone == currentZone, let tz = TimeZone(identifier: zone),
              let start = time, let deadline, start > now.addingTimeInterval(60) else { return nil }
        let words = title.lowercased().split { !$0.isLetter }.map(String.init)
        let work = ["prepare","draft","write","finish","complete","submit","file","review","create","design","build"]
        let deliverables = ["proposal","report","deck","presentation","application","brief","draft","contract","slides","assignment","paper","budget","essay","portfolio"]
        guard let verb = words.first, words.count > 1,
              work.contains(verb) || (["send","share","email","deliver"].contains(verb)
                && words.contains(where: deliverables.contains)) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        let check = deadline.addingTimeInterval(-7200)
        guard calendar.isDate(check, inSameDayAs: deadline),
              (8..<21).contains(calendar.component(.hour, from: check)),
              check.timeIntervalSince(start) >= 86400 else { return nil }
        return FollowUp(start: start, check: check)
    }

    // Only retain the event's date words, never the rest of the capture.
    // A correction like "the day before, not on Friday" isn't itself evidence
    // for Friday. A separate positive mention must establish that event.
    static func eventAnchor(for phrase: String?, in source: String) -> String? {
        guard let phrase, let link = relation(phrase) else { return nil }
        let text = SmartReminderPolicy.normalized(source)
        let days = #/\b(today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b/#
        guard text.contains(SmartReminderPolicy.normalized(phrase)) else { return nil }
        let references = text.matches(of: days)
        guard let first = references.first, references.allSatisfy({ $0.1 == first.1 }),
              link.anchor == nil || link.anchor == String(first.1),
              text.matches(of: #/\bdays? (?:before|after)\b/#).count == 1,
              !text.contains("?"),
              !text.contains("/"),
              text.firstMatch(of: #/\b[0-9]{1,2}(st|nd|rd|th)\b/#) == nil,
              text.firstMatch(of: #/\b(next|last|this coming|each|every|yesterday|instead|unless|if|maybe|might|either|or|cancelled|canceled|moved|rescheduled|week|month|weeks|months|january|february|march|april|may|june|july|august|september|october|november|december)\b/#) == nil else { return nil }
        let day = String(first.1)
        let correction = ", not on " + day
        var positive = text
        if positive.hasSuffix(correction) { positive.removeLast(correction.count) }
        guard positive.matches(of: days).count == 1,
              positive.firstMatch(of: #/\b(not|never|no|don't|won't|was|did|had)\b/#) == nil,
              let range = positive.range(of: link.core, options: .literal),
              positive[..<range.lowerBound].last.map({ !$0.isLetter }) ?? true,
              positive[range.upperBound...].first.map({ !$0.isLetter }) ?? true else { return nil }
        // A later, unrelated sentence must not supply the missing date.
        if first.range.lowerBound >= range.upperBound {
            let between = positive[range.upperBound..<first.range.lowerBound]
            guard between == " " else { return nil }
        }
        // Don't turn a truncated "two days before" or a business-day
        // instruction into a one-day shift.
        let prefix = positive[..<range.lowerBound]
        if prefix.firstMatch(of: #/\b(business|working|calendar|two|three|four|five|six|seven|[0-9]+) $/#) != nil { return nil }
        return day
    }

    private static func relation(_ phrase: String) -> (core: String, delta: Int, anchor: String?, clock: String?)? {
        let text = SmartReminderPolicy.normalized(phrase)
        guard let m = text.wholeMatch(of: #/((?:the |a |one |1 )?day|(?:two|three|four|five|six|seven|[2-7]) days) (before|after)(?: (today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday))?(?: at ([0-9:apm. ]+|noon))?(?:, not on (?:monday|tuesday|wednesday|thursday|friday|saturday|sunday))?/#) else { return nil }
        let number = String(m.1.split(separator: " ")[0])
        let counts = ["two":2, "three":3, "four":4, "five":5, "six":6, "seven":7]
        let delta = (Int(number) ?? counts[number] ?? 1) * (m.2 == "before" ? -1 : 1)
        return (String(m.1) + " " + m.2, delta, m.3.map(String.init), m.4.map(String.init))
    }

    private static func span(_ text: String) -> Int? {
        guard let match = text.wholeMatch(of: #/(a|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|[0-9]{1,3}) (days?|weeks?)/#) else { return nil }
        let words = ["a", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
        guard let count = Int(match.1) ?? words.firstIndex(of: String(match.1)).map({ max(1, $0) }),
              count > 0 else { return nil }
        let days = count * (match.2.hasPrefix("week") ? 7 : 1)
        return days <= 365 ? days : nil
    }

    static func minimumDays(_ phrase: String?) -> Int? {
        guard let phrase, let m = SmartReminderPolicy.normalized(phrase).wholeMatch(
            of: #/(?:for )?at least (.+?)(?: before .+)?/#) else { return nil }
        return span(String(m.1))
    }

    static func deadlineDays(_ phrase: String?) -> Int? {
        guard let phrase, let m = SmartReminderPolicy.normalized(phrase).wholeMatch(
            of: #/within (?:the )?(?:next )?(.+)/#) else { return nil }
        return span(String(m.1))
    }

    static func resolve(_ phrase: String?, captured: Date?, zone: String?, eventAnchor: String? = nil) -> Self? {
        guard let phrase, let captured, let zone, let tz = TimeZone(identifier: zone) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        let text = phrase.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,!?"))
        if let days = deadlineDays(phrase),
           let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: captured)) {
            return Self(day: day, time: nil, preparation: false)
        }
        if let eventAnchor, let link = relation(text) {
            guard let event = resolve(eventAnchor, captured: captured, zone: zone),
                  let day = calendar.date(byAdding: .day, value: link.delta, to: event.day),
                  day >= calendar.startOfDay(for: captured) else { return nil }
            // This is the actual task day. Do not apply a second preparation offset.
            // In "the day before Friday at noon", noon can refer to Friday.
            // Only offer a clock that is directly attached to the offset.
            let time = link.anchor == nil ? link.clock.flatMap {
                resolve("today at " + $0, captured: day, zone: zone)?.time
            } : nil
            return Self(day: day, time: time, preparation: false)
        }
        if let m = text.wholeMatch(of: #/in ([0-9]{1,3}) (minute|hour)s?/#),
           let n = Int(m.1), n > 0 {
            let seconds = n * (m.2 == "hour" ? 3600 : 60)
            let instant = Date(timeIntervalSince1970: ceil(captured.timeIntervalSince1970 / 60) * 60 + Double(seconds))
            return Self(day: instant, time: instant, preparation: false)
        }
        guard let match = text.wholeMatch(of: #/(?:(by|before|on) )?(today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)(?:,? (?:at )?(.+))?/#) else { return nil }
        let offset: Int
        switch match.2 {
        case "today": offset = 0
        case "tomorrow": offset = 1
        default:
            let names = ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"]
            guard let index = names.firstIndex(of: String(match.2)) else { return nil }
            offset = (index + 1 - calendar.component(.weekday, from: captured) + 7) % 7
            guard offset > 0 else { return nil }
        }
        guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: captured)) else { return nil }
        let early = match.1 == "by" || match.1 == "before"
        let clock = match.3.map(String.init)
        let parsed = clock.flatMap(components)
        guard clock == nil || parsed != nil else { return nil }
        let target = early ? calendar.date(byAdding: .day, value: -1, to: day) : day
        func instant(_ date: Date?, _ parts: (Int, Int)?) -> Date? {
            guard let date, let (hour, minute) = parts else { return nil }
            let first = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date, matchingPolicy: .strict)
            let last = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date, matchingPolicy: .strict, repeatedTimePolicy: .last)
            guard let first, first == last, calendar.isDate(first, inSameDayAs: date) else { return nil }
            return first
        }
        let exact = clock == "noon" || clock?.contains(where: \.isNumber) == true
        return Self(day: day, time: instant(target, early ? (9, 0) : parsed), preparation: early,
                    deadline: early && exact ? instant(day, parsed) : nil)
    }

    struct Move: Equatable {
        let phrase: String
        let anchor: String?
        let day: Date
        let time: Date?
        let reminder: Date?

        var label: String {
            let date = day.formatted(.dateTime.weekday(.wide).month().day().year())
            guard let time else { return date }
            return date + " at " + time.formatted(date: .omitted, time: .shortened)
        }
    }

    /// Rebase the offset on the new event date. The old event's weekday,
    /// clock and correction suffix cannot be copied into the updated task.
    static func move(to value: String, event: Bool, phrase: String?, anchor: String?,
                     captured: Date, zone: String, previous: Date?, paired: Bool) -> Move? {
        let destination = SmartReminderPolicy.normalized(value)
        var updated = value
        var newAnchor: String?
        if event {
            guard anchor != nil, let phrase, let link = relation(phrase),
                  destination.wholeMatch(of: #/(today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)/#) != nil else { return nil }
            updated = link.core + (link.anchor == nil ? link.clock.map { " at " + $0 } ?? "" : "")
            newAnchor = destination
        }
        guard let timing = resolve(updated, captured: captured, zone: zone, eventAnchor: newAnchor),
              !timing.preparation, let tz = TimeZone(identifier: zone) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        let day = calendar.startOfDay(for: timing.day)
        guard timing.time.map({ $0 > captured }) ?? true else { return nil }
        var reminder: Date?
        // Only carry an existing single alert. Never grant notification consent
        // by moving a task. Preserve local clock time across DST when unique.
        if let previous, !paired {
            if !event, let time = timing.time {
                reminder = time
            } else {
                let hour = calendar.component(.hour, from: previous)
                let minute = calendar.component(.minute, from: previous)
                let clock = String(format: "%d:%02d %@", (hour + 11) % 12 + 1, minute, hour < 12 ? "am" : "pm")
                reminder = resolve("today at " + clock, captured: day, zone: zone)?.time
            }
            if let date = reminder, date <= captured { reminder = nil }
        }
        return Move(phrase: updated, anchor: newAnchor, day: day, time: timing.time, reminder: reminder)
    }

    private static func components(_ text: String) -> (Int, Int)? {
        switch text {
        case "morning": return (9, 0)
        case "noon": return (12, 0)
        case "afternoon": return (13, 0)
        case "evening": return (18, 0)
        default:
            guard let m = text.wholeMatch(of: #/([0-9]{1,2})(?::([0-5][0-9]))? ?([ap]\.?m)?/#),
                  let h = Int(m.1), h < 24 else { return nil }
            let minute = m.2.flatMap { Int($0) } ?? 0
            if let period = m.3 {
                guard (1...12).contains(h) else { return nil }
                return (h % 12 + (period.first == "p" ? 12 : 0), minute)
            }
            guard h > 12 || (m.2 != nil && (h == 0 || m.1.first == "0")) else { return nil }
            return (h, minute)
        }
    }
}

/// A model can extract a phrase, but only matching words in a direct commitment
/// can trigger an alert. Unknown language and ambiguous scope stay manual.
enum SmartReminderPolicy {
    static let key = "river.smartReminders.consent"
    static let declined = "off"

    // The token identifies a period of enabled reminders, independent of iOS alert access.
    // Never replace an explicit off choice or reactivate a previous capture's token.
    static func initializeDefault(in defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: key) == nil else { return }
        defaults.set(UUID().uuidString, forKey: key)
    }

    static var consent: String? {
        guard let value = UserDefaults.standard.string(forKey: key),
              UUID(uuidString: value) != nil else { return nil }
        return value
    }

    static func normalized(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,! "))
    }

    static func candidate(source: String, title: String, phrase: String?,
                          captured: Date, zone: String, now: Date = .now,
                          currentZone: String = TimeZone.current.identifier, trailingIdea: String? = nil) -> Date? {
        guard let phrase, currentZone == zone, captured <= now,
              let timeZone = TimeZone(identifier: zone),
              let timing = ReminderSuggestion.resolve(phrase, captured: captured, zone: zone),
              let time = timing.time, time > now.addingTimeInterval(60) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard (8..<21).contains(calendar.component(.hour, from: time)) else { return nil }

        var text = normalized(source)
        // A separate, source-matched idea can follow a promise. Do not strip
        // corrections, qualifiers or another instruction from the capture.
        if let trailingIdea {
            let idea = normalized(trailingIdea)
            let suffix = ". " + idea
            let qualifiers: Set<String> = ["no", "not", "never", "instead", "change", "cancel", "skip",
                "wrong", "actually", "unless", "if", "forget", "later", "earlier", "delay", "ignore",
                "move", "wait", "stop", "hold", "postpone", "reminder", "remind", "reschedule"]
            let ideaWords = Set(idea.split(separator: " ").map(String.init))
            if text.hasSuffix(suffix), !idea.isEmpty, ideaWords.isDisjoint(with: qualifiers),
               idea.allSatisfy({ $0.isLetter || $0.isWhitespace }),
               ideaWords.isDisjoint(with: normalized(title).split(separator: " ").filter({ $0.count >= 4 }).map(String.init)) {
                text.removeLast(suffix.count)
            }
        }
        let action = normalized(title)
        let when = normalized(phrase)
        guard !text.contains("?"), !text.contains("\""), !text.contains("“"),
              !text.contains("”"), !text.contains(";"), !text.contains(": "),
              !source.contains("\n"), !text.contains(","),
              !action.isEmpty, !when.isEmpty else { return nil }
        let words = Set(text.split { !$0.isLetter && $0 != "'" }.map(String.init))
        let unsafe: Set<String> = ["not","no","don't","dont","never","can't","cannot","won't","wouldn't",
            "shouldn't","if","unless","maybe","might","could","perhaps","possibly","probably","consider",
            "skip","cancel","cancelled","canceled","forget","done","finished","already","instead","except",
            "every","each","weekly","daily","either","or","but","and","actually","ignore","tentative"]
        guard words.isDisjoint(with: unsafe) else { return nil }
        // A broad time like “morning” and a guessed hour still need confirmation.
        if timing.preparation {
            guard when.wholeMatch(of: #/(by|before) (tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)/#) != nil else { return nil }
        } else if !when.contains(where: \.isNumber) && !when.hasSuffix(" noon") {
            return nil
        }
        let actions: Set<String> = ["call","send","email","text","pay","buy","pick","collect",
            "submit","finish","book","meet","return","review","write","bring","renew","order",
            "reply","check","take","drop","visit","schedule","prepare","complete","share","file"]
        guard let verb = action.split(separator: " ").first.map(String.init),
              actions.contains(verb), action.contains(" ") else { return nil }
        let suffix = " " + when
        let base = action.hasSuffix(suffix) ? String(action.dropLast(suffix.count)) : action
        guard !base.contains(when), !base.contains(".") else { return nil }
        let forms = ["", "i need to ", "i have to ", "i will ", "i'll ", "i must ",
                     "i promised to ", "remind me to ", "please remind me to "]
        let statement = base + suffix
        if forms.contains(where: { text == $0 + statement }) { return time }
        // “I promised Mira the proposal by Friday” → “Send Mira the proposal”.
        if base.hasPrefix("send "), text == "i promised " + statement.dropFirst(5) { return time }
        return nil
    }
}

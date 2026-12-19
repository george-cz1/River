// swiftc River/Models/ReminderSuggestion.swift Checks/ReminderSuggestionChecks.swift -o /tmp/river-check && /tmp/river-check
import Foundation

@main
enum ReminderSuggestionChecks {
    static func main() {
        let suite = "river.reminders.test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        SmartReminderPolicy.initializeDefault(in: defaults)
        let initial = defaults.string(forKey: SmartReminderPolicy.key)!
        precondition(UUID(uuidString: initial) != nil)
        SmartReminderPolicy.initializeDefault(in: defaults)
        precondition(defaults.string(forKey: SmartReminderPolicy.key) == initial)
        defaults.set(SmartReminderPolicy.declined, forKey: SmartReminderPolicy.key)
        SmartReminderPolicy.initializeDefault(in: defaults)
        precondition(defaults.string(forKey: SmartReminderPolicy.key) == SmartReminderPolicy.declined)
        let iso = ISO8601DateFormatter()
        func resolve(_ text: String, _ date: String = "2026-12-14T18:00:00+05:30",
                     _ zone: String = "Asia/Kolkata") -> ReminderSuggestion? {
            ReminderSuggestion.resolve(text, captured: iso.date(from: date), zone: zone)
        }
        func linked(_ source: String, _ phrase: String, _ date: String = "2026-12-15T09:00:00+05:30",
                    _ zone: String = "Asia/Kolkata") -> ReminderSuggestion? {
            let anchor = ReminderSuggestion.eventAnchor(for: phrase, in: source)
            return ReminderSuggestion.resolve(phrase, captured: iso.date(from: date), zone: zone, eventAnchor: anchor)
        }
        let reviews = "On Friday I have two reviews. I need to send the figures the day before, not on Friday."
        for phrase in ["the day before", "the day before, not on Friday"] {
            let result = linked(reviews, phrase)
            precondition(result?.day == iso.date(from: "2026-12-17T00:00:00+05:30"))
            precondition(result?.time == nil && result?.preparation == false && result?.deadline == nil)
        }
        let meeting = "I have a meeting on Friday and need to prepare the presentation the day before."
        precondition(linked(meeting, "the day before")?.day == linked(reviews, "the day before")?.day)
        precondition(linked("Friday at noon is the review. Send it two days before at 3 pm.", "two days before at 3 pm")?.time == iso.date(from: "2026-12-16T15:00:00+05:30"))
        precondition(linked("Call the day after tomorrow", "the day after tomorrow")?.day == iso.date(from: "2026-12-17T00:00:00+05:30"))
        precondition(linked("Call the day after Sunday", "the day after Sunday", "2026-03-06T10:00:00-05:00", "America/New_York")?.day == iso.date(from:"2026-03-09T00:00:00-04:00"))
        precondition(linked("Call the day after tomorrow", "the day after tomorrow", "2026-12-30T21:00:00Z", "UTC")?.day == iso.date(from:"2027-01-01T00:00:00Z"))
        for source in ["Send it the day before.", "Send it the day before, not on Friday.",
                       "Friday or Monday. Send it the day before.", "Next Friday. Send it the day before.",
                       "Friday and Saturday. Send it the day before.", "Friday. Send it the day before if ready.",
                       "Tuesday. Send it the day before.", "Friday. Send it the day before. Call the day after."] {
            precondition(linked(source, "the day before") == nil, source)
        }
        precondition(linked("Friday. Send it the day before.", "the day before at 3 pm") == nil)
        precondition(linked("Call the day before Friday at noon", "the day before Friday at noon")?.time == nil)
        precondition(linked("Send it the day before. Buy flowers Friday.", "the day before") == nil)
        precondition(linked("The meeting is Friday the 25th. Prepare the day before.", "the day before") == nil)
        precondition(resolve("the day before") == nil)
        func moved(_ day: String, previous: Date? = nil, paired: Bool = false) -> ReminderSuggestion.Move? {
            ReminderSuggestion.move(to: day, event: true, phrase: "the day before, not on Friday",
                anchor: "friday", captured: iso.date(from: "2026-12-15T09:00:00+05:30")!,
                zone: "Asia/Kolkata", previous: previous, paired: paired)
        }
        let oldAlert = iso.date(from: "2026-12-17T13:30:00+05:30")!
        let sunday = moved("Monday", previous: oldAlert)
        precondition(sunday?.day == iso.date(from: "2026-12-20T00:00:00+05:30"))
        precondition(sunday?.phrase == "the day before" && sunday?.anchor == "monday")
        precondition(sunday?.reminder == iso.date(from: "2026-12-20T13:30:00+05:30"))
        precondition(moved("Monday")?.reminder == nil && moved("Monday", previous: oldAlert, paired: true)?.reminder == nil)
        precondition(moved("next Monday") == nil && moved("today") == nil && moved("Monday or Tuesday") == nil)
        precondition(resolve("within the next two weeks", "2026-03-02T23:30:00-05:00", "America/New_York")?.day == iso.date(from:"2026-03-16T00:00:00-04:00"))
        precondition(resolve("within 3 days", "2026-12-30T23:30:00Z", "UTC")?.day == iso.date(from:"2027-01-02T00:00:00Z"))
        precondition(resolve("within a few days") == nil && resolve("within 0 days") == nil)
        precondition(resolve("for at least a week") == nil && resolve("in two weeks") == nil)
        let cases = [
            ("tomorrow morning", "2026-12-15T09:00:00+05:30"),
            ("Tomorrow at 10:30 a.m.", "2026-12-15T10:30:00+05:30"),
            ("tomorrow evening", "2026-12-15T18:00:00+05:30"),
            ("on Friday at 12 pm", "2026-12-18T12:00:00+05:30"),
            ("by Friday", "2026-12-17T09:00:00+05:30"),
            ("in 45 minutes", "2026-12-14T18:45:00+05:30"),
            ("in 8 hours", "2026-12-15T02:00:00+05:30"),
            ("Tuesday at 12:10 AM", "2026-12-15T00:10:00+05:30"),
            ("tomorrow at 17:30", "2026-12-15T17:30:00+05:30")
        ]
        for (text, expected) in cases {
            precondition(resolve(text)?.time == iso.date(from: expected), text)
        }
        precondition(resolve("by Friday")?.preparation == true)
        precondition(resolve("by Friday")?.day == iso.date(from: "2026-12-18T00:00:00+05:30"))
        for text in ["tomorrow", "Monday", "Friday", "next Friday", "maybe tomorrow morning",
                     "tomorrow at 10", "tomorrow at 25:00", "every Friday", "in 0 minutes", ""] {
            precondition(resolve(text)?.time == nil, text)
        }
        precondition(resolve("tomorrow at 2:30 AM", "2026-03-07T12:00:00-05:00", "America/New_York")?.time == nil)
        precondition(resolve("tomorrow at 1:30 AM", "2026-10-31T12:00:00-04:00", "America/New_York")?.time == nil)
        precondition(resolve("tomorrow morning", "2026-12-31T23:50:00Z", "UTC")?.time == iso.date(from: "2027-01-01T09:00:00Z"))
        let monday = iso.date(from: "2026-12-14T11:00:00+05:30")!
        func pair(_ phrase: String, title: String = "Send Mira the proposal",
                  now: Date? = nil, zone: String = "Asia/Kolkata") -> ReminderSuggestion.FollowUp? {
            resolve(phrase)?.followUp(title: title, zone: "Asia/Kolkata", now: now ?? monday, currentZone: zone)
        }
        let noon = "by Friday at noon"
        precondition(pair(noon)?.start == iso.date(from: "2026-12-17T09:00:00+05:30"))
        precondition(pair(noon)?.check == iso.date(from: "2026-12-18T10:00:00+05:30"))
        precondition(pair("before Friday at 3:30 pm", title: "Draft a brief")?.check == iso.date(from: "2026-12-18T13:30:00+05:30"))
        for phrase in ["by Friday", "by Friday afternoon", "Friday at noon", "by Friday at 9 am",
                       "by Friday at 11 pm", "by Friday at 1 am", "in 45 minutes"] {
            precondition(pair(phrase) == nil, phrase)
        }
        precondition(pair(noon, title: "Call Dad") == nil)
        precondition(pair(noon, title: "Send Mira a text") == nil)
        precondition(pair(noon, zone: "UTC") == nil)
        precondition(pair(noon, now: iso.date(from: "2026-12-17T10:00:00+05:30")) == nil)
        func automatic(_ source: String, _ phrase: String, title: String = "Call Maya", now: Date? = nil,
                       zone: String = "Asia/Kolkata") -> Date? {
            SmartReminderPolicy.candidate(source: source, title: title, phrase: phrase, captured: monday,
                                          zone: "Asia/Kolkata", now: now ?? monday, currentZone: zone)
        }
        let ten = iso.date(from: "2026-12-15T10:00:00+05:30")!
        let exact = "tomorrow at 10 am"
        let call = "Call Maya " + exact
        precondition(automatic(call, exact) == ten)
        precondition(automatic("I’ll call Maya tomorrow at 10 am.", exact) == ten)
        precondition(automatic("I need to call Maya tomorrow at 10 am", exact) == ten)
        precondition(automatic("Call Maya in 45 minutes", "in 45 minutes") == monday.addingTimeInterval(2700))
        precondition(automatic("I promised Mira the proposal by Friday.", "by Friday", title: "Send Mira the proposal") == iso.date(from:"2026-12-17T09:00:00+05:30"))
        // The mixed onboarding example needs confirmation even with smart reminders enabled.
        let proposal = "Mira needs the proposal by Friday. I’m worried it’s too long. I’ve decided to cut the intro. Maybe tell a customer story?"
        precondition(automatic(proposal, "by Friday", title: "Send Mira the proposal") == nil)
        precondition(resolve("by Friday")?.time == iso.date(from: "2026-12-17T09:00:00+05:30"))
        precondition(automatic(call, exact, now: ten) == nil)
        precondition(automatic(call, exact, zone: "Europe/London") == nil)
        precondition(automatic(call, exact, title: "Call Sam") == nil)
        for text in ["Don't " + call, "I might " + call, "Sam will " + call, call + " if possible",
                     call + "?", "Remind me not to " + call, call + ". Actually, cancel that.",
                     "I already called Maya. " + call, "I'd like to " + call,
                     "Pick up bread and " + call, "He said “" + call + "”"] {
            precondition(automatic(text, exact) == nil, text)
        }
        for phrase in ["tomorrow", "tomorrow morning", "tomorrow at 10", "tomorrow at 11 pm",
                       "tomorrow at 7 am", "in 1 minute", "by tomorrow at 9 am", "next Friday"] {
            precondition(automatic("Call Maya " + phrase, phrase) == nil, phrase)
        }
        func mixed(_ idea: String) -> Date? {
            SmartReminderPolicy.candidate(source: "I promised Mira the proposal by Friday. " + idea,
                title: "Send Mira the proposal", phrase: "by Friday", captured: monday, zone: "Asia/Kolkata",
                now: monday, currentZone: "Asia/Kolkata", trailingIdea: idea)
        }
        precondition(mixed("A podcast could be fun.") == iso.date(from:"2026-12-17T09:00:00+05:30"))
        precondition(mixed("Actually cancel that.") == nil)
        precondition(mixed("Maybe wait on the proposal.") == nil)
        print("Reminder checks passed")
    }
}

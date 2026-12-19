// swiftc River/Models/DailyRhythm.swift River/Models/StreamPolicy.swift River/Services/StreamMemory.swift Checks/TemporalChecks.swift -o /tmp/river-time && /tmp/river-time
import Foundation

@main enum TemporalChecks {
    @MainActor static func main() async throws {
        func instant(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
        let date = instant("2026-12-15T13:00:00Z")
        let zones: [(String, RiverTime.Period, String)] = [
            ("America/New_York", .morning, "Tuesday 2026-12-15T08:00"),
            ("Europe/London", .afternoon, "Tuesday 2026-12-15T13:00"),
            ("Asia/Kolkata", .evening, "Tuesday 2026-12-15T18:30"),
            ("Asia/Kathmandu", .evening, "Tuesday 2026-12-15T18:45"),
            ("Pacific/Auckland", .night, "Wednesday 2026-12-16T02:00")
        ]
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let memory = StreamMemory(directory: .temporaryDirectory.appendingPathComponent(suite), defaults: defaults)
        for (name, period, prefix) in zones {
            let clock = RiverTime(date, zone: TimeZone(identifier: name)!)
            print(clock.description)
            precondition(clock.period == period && clock.description.hasPrefix(prefix))
            StreamOpening.reset(defaults)
            let opening = StreamOpening.visit(memory: memory, now: date, calendar: clock.calendar, defaults: defaults)
            precondition(opening?.cue.rawValue == period.rawValue)
        }
        let ny = TimeZone(identifier: "America/New_York")!
        for (before, after, minutes) in [
            ("2026-03-08T05:00:00Z", "2026-03-09T04:00:00Z", 1380),
            ("2026-11-01T04:00:00Z", "2026-11-02T05:00:00Z", 1500),
            ("2026-12-16T04:55:00Z", "2026-12-16T05:05:00Z", 10)
        ] {
            let prior = StreamMemory.Entry(id: UUID(), date: instant(before), kind: .idea, words: "A pocket guide")
            let hints = StreamMemory.hints([prior], now: instant(after), zone: ny)
            precondition(hints.first?["daysAgo"] == "1" && hints.first?["minutesAgo"] == String(minutes))
            precondition(StreamMemory.hints([prior], now: prior.expires, zone: ny).isEmpty)
        }

        let sent = RiverTime(instant("2026-12-16T04:55:00Z"), zone: ny)
        let now = RiverTime(instant("2026-12-16T17:00:00Z"), zone: TimeZone(identifier: "Asia/Kathmandu")!)
        let previous = sent.instant.addingTimeInterval(-600)
        precondition(sent.minutesSince(now.instant) == nil)
        let message = "Which weekday did I mean by tomorrow when I sent this message?"
        let input = try StreamDialogue.input(message, recent: [], introduction: nil, clock: now,
                                             captured: sent, previousMessage: previous)
        let body = try JSONSerialization.jsonObject(with: Data(input.utf8)) as! [String: Any]
        precondition(body["localNow"] as? String == now.description)
        precondition(body["sentAt"] as? String == sent.description)
        precondition(body["minutesSincePriorMessageAtSend"] as? Int == 10)
        print("Temporal checks passed")
        guard CommandLine.arguments.contains("--live") else { return }
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".river-private/river-evaluation.txt")
        let key = try String(contentsOf: file, encoding: .utf8)
        for (question, expected) in [(message, "Wednesday"), ("What city time zone am I in now?", "Kathmandu")] {
            let payload = try StreamDialogue.input(question, recent: [], introduction: nil, clock: now, captured: sent)
            var request = URLRequest(url: URL(string: "https://river-proxy.river-proxy.workers.dev/plan")!)
            request.httpMethod = "POST"
            request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["systemPrompt": StreamDialogue.stream, "brainDump": payload])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let result = StreamDialogue.read(data, message: question, meeting: false) else {
                print("Evaluation failed", (response as? HTTPURLResponse)?.statusCode ?? -1)
                exit(1)
            }
            print(result.reply)
            guard result.mode == .talk, result.reply.localizedCaseInsensitiveContains(expected) else { exit(1) }
        }
    }
}

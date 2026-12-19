import Foundation
import CryptoKit

/// Local wall-clock ranges. Recurring hours follow the phone's time zone.
/// A single date is a civil day, not a rolling 24-hour interval.
struct ScheduleWindow: Codable, Equatable, Identifiable {
    static let key = "river.schedule.windows.v1"
    var id = UUID()
    var days: [Int]
    var date: String?
    var start: Int
    var end: Int
    var busy: Bool

    static func dayKey(_ date: Date, _ calendar: Calendar) -> String {
        let d = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", d.year!, d.month!, d.day!)
    }

    func applies(_ day: Date, _ calendar: Calendar) -> Bool {
        if let date { return date == Self.dayKey(day, calendar) }
        return days.contains(calendar.component(.weekday, from: day))
    }

    static func read(_ data: Data) -> [Self] {
        (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }

    @MainActor static func add(_ window: Self) {
        let defaults = UserDefaults.standard
        let existing = read(defaults.data(forKey: key) ?? Data())
        guard !existing.contains(where: {
            $0.date == window.date && $0.days == window.days && $0.start == window.start &&
            $0.end == window.end && $0.busy == window.busy
        }) else { return }
        if let data = try? JSONEncoder().encode(existing + [window]) { defaults.set(data, forKey: key) }
    }

    static func parse(_ message: String, at date: Date, zone: String) -> Self? {
        guard message.count < 160 else { return nil }
        let text = DailyRhythm.normalized(message)
            .replacingOccurrences(of: "a.m.", with: "am")
            .replacingOccurrences(of: "p.m.", with: "pm")
        guard let tz = TimeZone(identifier: zone),
              let match = text.wholeMatch(of: #/i(?: am|'m) (free|available|busy) from (.+?) (?:to|until) (.+?) (?:on )?(weekdays|weekends|every day|today|tomorrow|mondays|tuesdays|wednesdays|thursdays|fridays|saturdays|sundays)/#) else { return nil }
        func minute(_ input: Substring) -> Int? {
            guard input.wholeMatch(of: #/(?:0?[1-9]|1[0-2])(?::[0-5][0-9])? ?[ap]m|(?:[01][0-9]|2[0-3]):[0-5][0-9]|noon|midnight/#) != nil else { return nil }
            return DailyRhythm.minute(in: String(input))
        }
        guard let start = minute(match.2), let end = minute(match.3), start < end else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        var days = [Int]()
        var single: String?
        switch match.4 {
        case "weekdays": days = [2,3,4,5,6]
        case "weekends": days = [7,1]
        case "every day": days = [2,3,4,5,6,7,1]
        case "today", "tomorrow":
            guard let day = cal.date(byAdding: .day, value: match.4 == "today" ? 0 : 1, to: date) else { return nil }
            single = dayKey(day, cal)
        default:
            guard let index = ["sundays","mondays","tuesdays","wednesdays","thursdays","fridays","saturdays"].firstIndex(of: String(match.4)) else { return nil }
            days = [index + 1]
        }
        return Self(days: days, date: single, start: start, end: end, busy: match.1 == "busy")
    }
}

struct WeekSchedule {
    static let dayCount = 14
    struct Block: Identifiable {
        let id: UUID
        let title: String
        let start: Date
        let end: Date
        let conditional: Bool
        var movedFrom: Date?
        var adjusted = false
    }
    struct Gap: Identifiable {
        let id: UUID
        let title: String
        let reason: String
    }
    var blocks = [Block]()
    var gaps = [Gap]()
    var needsRoutineEnd = false
    var skippedClockChange = false

    private struct Job {
        let task: FocusTask
        let dependencies: Set<UUID>
        var earliest: Date
        var limit: Date
        var fixed: Date?
        var problem: String?
        var minutes: Int = 0
    }

    /// Never slide a clock time into another day or silently choose one of
    /// the two occurrences of a repeated local time.
    private static func instant(_ minute: Int, _ day: Date, _ cal: Calendar) -> Date? {
        if minute == 1440 { return cal.date(byAdding: .day, value: 1, to: day) }
        guard (0..<1440).contains(minute) else { return nil }
        func match(_ policy: Calendar.RepeatedTimePolicy) -> Date? {
            cal.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day,
                     matchingPolicy: .strict, repeatedTimePolicy: policy)
        }
        guard let first = match(.first), first == match(.last), cal.isDate(first, inSameDayAs: day) else { return nil }
        return first
    }

    private static func merged(_ ranges: [DateInterval]) -> [DateInterval] {
        var result = [DateInterval]()
        for range in ranges.sorted(by: { $0.start < $1.start }) {
            if let last = result.last, last.end >= range.start {
                result[result.count - 1] = DateInterval(start: last.start, end: max(last.end, range.end))
            } else { result.append(range) }
        }
        return result
    }

    private static func remove(_ range: DateInterval, from free: inout [DateInterval]) {
        var next = [DateInterval]()
        for item in free {
            if item.end <= range.start || item.start >= range.end { next.append(item); continue }
            if item.start < range.start { next.append(DateInterval(start: item.start, end: range.start)) }
            if item.end > range.end { next.append(DateInterval(start: range.end, end: item.end)) }
        }
        free = next
    }

    struct Repair {
        let starts: [UUID: Date]
        let durations: [UUID: Int]
        let reserved: [UUID: DateInterval]
        let limits: [UUID: Date]
        let expires: Date
    }

    static func draft(tasks: [FocusTask], windows: [ScheduleWindow], routines: [String] = [],
                      priority: [UUID] = [], now: Date = .now, zone: TimeZone = .current, repair: Repair? = nil,
                      learning: ScheduleLearning? = nil, suspendedUntil: [String: Date] = [:]) -> Self {
        var plan = Self()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let today = cal.startOfDay(for: now)
        let horizon = cal.date(byAdding: .day, value: dayCount, to: today)!
        let earliest = Date(timeIntervalSince1970: ceil(now.timeIntervalSince1970 / 300) * 300)
        let pause: TimeInterval = 600
        var free = [DateInterval]()
        let patterns = routines.compactMap { text -> (DailyRhythm, Int, Date)? in
            guard let rhythm = DailyRhythm.read(text), let minute = DailyRhythm.minute(in: text) else { return nil }
            return (rhythm, minute, suspendedUntil[DailyRhythm.normalized(text)] ?? .distantPast)
        }.sorted { $0.0.specificity > $1.0.specificity }
        for offset in 0..<dayCount {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            var available = [DateInterval](), protected = [DateInterval]()
            var invalidBusy = false
            for window in windows where window.applies(day, cal) {
                guard let start = instant(window.start, day, cal), let end = instant(window.end, day, cal),
                      end > start, end.timeIntervalSince(start) == Double(window.end - window.start) * 60 else {
                    plan.skippedClockChange = true
                    if window.busy { invalidBusy = true }
                    continue
                }
                if window.busy { protected.append(DateInterval(start: start, end: end)) }
                else if end > earliest { available.append(DateInterval(start: start, end: end)) }
            }
            guard !invalidBusy else { continue }
            available = merged(available)
            for busy in merged(protected) { remove(busy, from: &available) }
            var seen = Set<DailyRhythm.Activity>()
            for (pattern, minute, resumes) in patterns where day >= resumes && pattern.applies(day, calendar: cal) {
                guard seen.insert(pattern.activity).inserted else { continue }
                guard let time = instant(minute, day, cal) else {
                    available.removeAll()
                    plan.skippedClockChange = true
                    break
                }
                switch pattern.activity {
                case .wake: remove(DateInterval(start: day, end: time), from: &available)
                case .bedtime:
                    if minute >= 720, let end = instant(1440, day, cal) { remove(DateInterval(start: time, end: end), from: &available) }
                case .focus, .remote, .workStart, .workEnd: continue
                default:
                    // No invented duration. A precise busy window can supply the end.
                    if let overlap = available.first(where: { $0.start <= time && time < $0.end }) {
                        remove(DateInterval(start: time, end: overlap.end), from: &available)
                        plan.needsRoutineEnd = true
                    }
                }
            }
            // Clip past time last so we still see routines already in progress.
            for item in available where item.end > earliest {
                free.append(DateInterval(start: max(item.start, earliest), end: item.end))
            }
        }

        var finished = [UUID: Date]()
        if let repair {
            for (id, interval) in repair.reserved {
                let end = interval.end.addingTimeInterval(pause)
                finished[id] = end
                remove(DateInterval(start: interval.start.addingTimeInterval(-pause), end: end), from: &free)
            }
        }
        let open = tasks.filter { !$0.isCompleted }
        let ids = Set(open.map(\.id))
        let eligible = open.filter { $0.excludedFromPlanning != true }
        let groups = Dictionary(grouping: eligible, by: \.id)
        let parents = Set(open.filter(\.isProjectStep).compactMap(\.projectID))
        func deadline(_ task: FocusTask) -> Date? {
            guard let phrase = task.timingPhrase, let timing = task.reminderTiming,
                  timing.preparation || ReminderSuggestion.deadlineDays(phrase) != nil else { return nil }
            if let exact = timing.deadline { return exact }
            if SmartReminderPolicy.normalized(phrase).hasPrefix("before ") { return timing.day }
            var origin = cal
            if let zone = task.captureTimeZone.flatMap(TimeZone.init(identifier:)) { origin.timeZone = zone }
            return origin.date(byAdding: .day, value: 1, to: timing.day)
        }
        func uncertainTime(_ task: FocusTask) -> Bool {
            guard let phrase = task.timingPhrase else { return false }
            if phrase.lowercased().firstMatch(of: #/\b(morning|afternoon|evening|tonight)\b/#) != nil { return true }
            guard let timing = task.reminderTiming else { return true }
            return timing.preparation && timing.deadline == nil &&
                (phrase.contains(where: \.isNumber) || phrase.lowercased().contains("noon"))
        }
        var jobs = [UUID: Job]()
        for task in eligible where !parents.contains(task.id) {
            if let repair, repair.starts[task.id] == nil { continue }
            let goal = task.projectID.flatMap { groups[$0]?.first }
            var job = Job(task: task, dependencies: ids.intersection(task.prerequisiteIDs), earliest: earliest,
                          limit: min(deadline(task) ?? .distantFuture, goal.flatMap(deadline) ?? .distantFuture))
            if let repair {
                job.limit = min(job.limit, repair.expires, repair.limits[task.id] ?? .distantFuture)
                job.earliest = max(earliest, repair.starts[task.id] ?? earliest)
            }
            if groups[task.id]?.count != 1 { job.problem = "Check duplicate tasks" }
            else if let wait = task.waitingFor { job.problem = "Waiting for " + wait }
            else if let days = ReminderSuggestion.minimumDays(task.timingPhrase) {
                job.problem = "Needs at least \(days) days. Confirm when this is finished."
            } else if uncertainTime(task) {
                job.problem = "Check the time · " + (task.timingPhrase ?? "")
            } else if let goal, uncertainTime(goal) {
                job.problem = "Check the project date"
            } else if let phrase = task.timingPhrase, deadline(task) == nil {
                if let timing = task.reminderTiming, task.captureTimeZone == zone.identifier {
                    let day = cal.startOfDay(for: timing.day)
                    job.earliest = max(job.earliest, day)
                    job.limit = min(job.limit, cal.date(byAdding: .day, value: 1, to: day)!)
                    if let time = timing.time { job.fixed = time }
                } else { job.problem = "Check the time · " + phrase }
            }
            job.minutes = repair?.durations[task.id] ?? task.estimatedMinutes
            if job.fixed == nil, repair == nil, let learning {
                job.minutes = learning.minutes(for: task)
            }
            if job.problem == nil && !(1...1440).contains(job.minutes) { job.problem = "Needs a time estimate" }
            if job.problem == nil && job.limit <= earliest { job.problem = "The date has passed" }
            jobs[task.id] = job
        }

        // Pass time pressure back to prerequisites, then schedule only after
        // every unresolved predecessor has a real slot in this draft.
        var successors = [UUID: [UUID]]()
        var pending = [UUID: Int]()
        for (id, job) in jobs {
            pending[id] = job.dependencies.filter { finished[$0] == nil }.count
            for dep in job.dependencies where finished[dep] == nil { successors[dep, default: []].append(id) }
        }
        var leaves = jobs.keys.filter { successors[$0] == nil }
        var counts = successors.mapValues(\.count)
        while let id = leaves.popLast(), let job = jobs[id] {
            let latest = job.fixed ?? job.limit.addingTimeInterval(-Double(min(1440, max(0, job.minutes))) * 60)
            for dep in job.dependencies where jobs[dep] != nil {
                let limit = min(jobs[dep]!.limit, latest.addingTimeInterval(-pause))
                jobs[dep]?.limit = limit
                counts[dep, default: 0] -= 1
                if counts[dep] == 0 { leaves.append(dep) }
            }
        }
        var ready = pending.compactMap { $0.value == 0 ? $0.key : nil }
        func precedes(_ a: UUID, _ b: UUID) -> Bool {
            let x = jobs[a]!, y = jobs[b]!
            if (x.fixed != nil) != (y.fixed != nil) { return x.fixed != nil }
            if x.limit != y.limit { return x.limit < y.limit }
            let p = priority.firstIndex(of: a) ?? Int.max, q = priority.firstIndex(of: b) ?? Int.max
            if p != q { return p < q }
            return x.task.sortOrder == y.task.sortOrder ? a.uuidString < b.uuidString : x.task.sortOrder < y.task.sortOrder
        }
        let target = learning?.dailyMinutes(before: now)
        var workload = [Date: Int]()
        var resolved = Set<UUID>()
        ready.sort { precedes($1, $0) }
        while let id = ready.popLast() {
            guard let job = jobs[id] else { continue }
            resolved.insert(id)
            let task = job.task
            let after = job.dependencies.compactMap { finished[$0] }.max() ?? job.earliest
            var slot: DateInterval?
            if job.problem == nil {
                for window in free {
                    let start = job.fixed ?? max(window.start, job.earliest, after)
                    let end = start.addingTimeInterval(Double(job.minutes) * 60)
                    if start >= window.start && start >= job.earliest && start >= after && end <= min(window.end, job.limit) {
                        let candidate = DateInterval(start: start, end: end)
                        if let target, job.fixed == nil, job.limit > horizon, successors[id] == nil,
                           workload[cal.startOfDay(for: start), default: 0] + job.minutes > target {
                            if slot == nil { slot = candidate }
                            continue
                        }
                        slot = candidate
                        break
                    }
                }
            }
            guard let slot else {
                let reason = job.problem ?? (job.limit <= horizon ? "Doesn’t fit before the deadline or requested time" : "No open stretch long enough")
                plan.gaps.append(Gap(id: id, title: task.title, reason: reason))
                continue
            }
            workload[cal.startOfDay(for: slot.start), default: 0] += job.minutes
            plan.blocks.append(Block(id: id, title: task.title, start: slot.start, end: slot.end,
                                     conditional: !job.dependencies.isEmpty, adjusted: task.estimatedMinutes != job.minutes))
            finished[id] = slot.end.addingTimeInterval(pause)
            remove(DateInterval(start: slot.start.addingTimeInterval(-pause), end: slot.end.addingTimeInterval(pause)), from: &free)
            for next in successors[id] ?? [] {
                pending[next, default: 0] -= 1
                if pending[next] == 0 {
                    var low = 0, high = ready.count
                    while low < high {
                        let mid = (low + high) / 2
                        if precedes(next, ready[mid]) { low = mid + 1 } else { high = mid }
                    }
                    ready.insert(next, at: low)
                }
            }
        }
        for job in jobs.values where !resolved.contains(job.task.id) {
            plan.gaps.append(Gap(id: job.task.id, title: job.task.title, reason: "Waiting on an earlier step"))
        }
        plan.blocks.sort { $0.start < $1.start }
        plan.gaps.sort { $0.title < $1.title }
        return plan
    }
}

/// A rolling draft can span three calendar weeks. Keep the two partial
/// weeks aligned to Monday and never present an unavailable date as empty.
struct DraftWeek {
    let today: Date
    let selected: Date
    let days: [Date]
    let range: Range<Date>
    private let calendar: Calendar
    private let groups: [Date: [WeekSchedule.Block]]

    init(_ plan: WeekSchedule, now: Date, selection: Date?, zone: TimeZone = .current) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        calendar = cal
        let start = cal.startOfDay(for: now)
        today = start
        let span = start..<cal.date(byAdding: .day, value: WeekSchedule.dayCount, to: start)!
        range = span
        let day = selection.map { cal.startOfDay(for: $0) }.flatMap { span.contains($0) ? $0 : nil } ?? start
        selected = day
        let offset = (cal.component(.weekday, from: day) + 5) % 7
        days = (0..<7).map { cal.date(byAdding: .day, value: $0 - offset, to: day)! }
        groups = Dictionary(grouping: plan.blocks) { cal.startOfDay(for: $0.start) }
    }

    func blocks(on day: Date) -> [WeekSchedule.Block] { groups[day] ?? [] }

    func minutes(on day: Date) -> Int {
        blocks(on: day).reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }
    }

    func adjacent(forward: Bool) -> Date? {
        let available = days.compactMap { calendar.date(byAdding: .day, value: forward ? 7 : -7, to: $0) }
            .filter { range.contains($0) }
        if available.contains(today) { return today }
        return available.first { !blocks(on: $0).isEmpty } ?? available.first
    }
}

/// Only stable references, time slots and revision digests leave the preview.
/// Reconstruct display text and readiness using the live task inventory.
struct FlowSchedule: Codable {
    static let key = "river.flow.schedule.v1"

    private struct Slot: Codable {
        let id: UUID
        let start: Date
        let end: Date
        let revision: Data
        var movedFrom: Date?
        var unplaced: Bool?
    }

    private var slots: [Slot]
    // Schedules saved before this option existed keep their original behavior.
    var automatic: Bool?
    private var restUntil: Date?
    private let zoneID: String
    private let expires: Date
    private let hoursDigest: Data

    private static func revision(_ task: FocusTask, goal: FocusTask?) -> Data {
        let fields: [String?] = [task.title, task.timingPhrase, task.timingAnchor, task.captureTimeZone,
                      task.capturedAt?.description, task.projectID?.uuidString, String(task.estimatedMinutes),
                      task.prerequisiteData?.base64EncodedString(), goal?.timingPhrase, goal?.timingAnchor,
                      goal?.captureTimeZone, goal?.capturedAt?.description]
        return Data(SHA256.hash(data: (try? JSONEncoder().encode(fields)) ?? Data()))
    }

    init?(draft: WeekSchedule, tasks: [FocusTask], hours: Data, now: Date, zone: TimeZone = .current) {
        let inventory = Dictionary(grouping: tasks, by: \.id)
        guard !draft.blocks.isEmpty else { return nil }
        var accepted = [Slot]()
        for block in draft.blocks {
            guard let matches = inventory[block.id], matches.count == 1, let task = matches.first,
                  !task.isCompleted, task.excludedFromPlanning != true, block.end > now else { return nil }
            let goal = task.projectID.flatMap { inventory[$0]?.first }
            accepted.append(Slot(id: task.id, start: block.start, end: block.end,
                                 revision: Self.revision(task, goal: goal)))
        }
        slots = accepted
        automatic = true
        zoneID = zone.identifier
        expires = DraftWeek(draft, now: now, selection: nil, zone: zone).range.upperBound
        hoursDigest = Data(SHA256.hash(data: hours))
    }

    static func read(_ data: Data, hours: Data, now: Date, zone: TimeZone = .current) -> Self? {
        guard !data.isEmpty, let saved = try? JSONDecoder().decode(Self.self, from: data),
              saved.zoneID == zone.identifier, now < saved.expires,
              saved.hoursDigest == Data(SHA256.hash(data: hours)) else { return nil }
        return saved
    }

    /// One read-only suggestion for a fresh Stream visit. A scheduled alert,
    /// a date without a time and an estimated duration are never deadlines.
    struct Invitation: Equatable {
        let id: UUID
        let fingerprint: Data
        let time: Date
        let expires: Date
        let deadline: Bool
    }

    static func invitation(tasks: [FocusTask], schedule: Self?, alerts: Set<UUID>,
                           now: Date, zone: TimeZone = .current) -> Invitation? {
        let open = tasks.filter { !$0.isCompleted }
        let groups = Dictionary(grouping: open, by: \.id)
        let ready = FocusTask.actionable(open).filter {
            groups[$0.id]?.count == 1 && $0.excludedFromPlanning != true &&
                !alerts.contains($0.id) && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        func offer(_ task: FocusTask, time: Date, until: Date, deadline: Bool) -> Invitation {
            let goal = task.projectID.flatMap { groups[$0]?.first }
            return Invitation(id: task.id, fingerprint: revision(task, goal: goal),
                              time: time, expires: until, deadline: deadline)
        }
        let window = now.addingTimeInterval(3 * 3600)
        let deadlines = ready.compactMap { task -> Invitation? in
            guard task.timingPhrase != nil, task.captureTimeZone == zone.identifier, let captured = task.capturedAt,
                  now.timeIntervalSince(captured) >= 1800,
                  let due = task.reminderTiming?.deadline, due > now, due <= window else { return nil }
            return offer(task, time: due, until: due, deadline: true)
        }.sorted { $0.time < $1.time }
        if let first = deadlines.first {
            // Two commitments with the same clock time would make the question ambiguous.
            return deadlines.dropFirst().first?.time == first.time ? nil : first
        }
        guard let schedule, schedule.zoneID == zone.identifier, now < schedule.expires,
              let block = schedule.remaining(tasks: open, now: now).nextReady,
              block.start.timeIntervalSince(now) <= 600, block.start.addingTimeInterval(900) > now,
              let task = ready.first(where: { $0.id == block.id }),
              task.reminderTiming?.deadline.map({ $0 > now }) != false else { return nil }
        return offer(task, time: block.start, until: min(block.end, block.start.addingTimeInterval(900)), deadline: false)
    }

    func remaining(tasks: [FocusTask], now: Date) -> WeekSchedule {
        let open = tasks.filter { !$0.isCompleted }
        let inventory = Dictionary(grouping: open, by: \.id)
        let parents = Set(open.filter(\.isProjectStep).compactMap(\.projectID))
        let byID = Dictionary(grouping: slots, by: \.id)
        var plan = WeekSchedule()
        for (id, matches) in inventory {
            guard let task = matches.first, task.excludedFromPlanning != true, !parents.contains(id) else { continue }
            let goal = task.projectID.flatMap { inventory[$0]?.first }
            let reason: String
            if matches.count != 1 { reason = "Check duplicate tasks" }
            else if let wait = task.waitingFor { reason = "Waiting for " + wait }
            else if let slot = byID[id]?.first {
                if slot.revision != Self.revision(task, goal: goal) { reason = "Task changed" }
                else if slot.unplaced == true { reason = "No room left in this plan" }
                else if slot.end <= now { reason = "Time passed" }
                else {
                    let blocked = task.prerequisiteIDs.contains { inventory[$0] != nil }
                    plan.blocks.append(.init(id: id, title: task.title, start: slot.start, end: slot.end, conditional: blocked, movedFrom: slot.movedFrom,
                                             adjusted: slot.end.timeIntervalSince(slot.start) != Double(task.estimatedMinutes) * 60))
                    continue
                }
            } else { reason = "Outside this plan" }
            plan.gaps.append(.init(id: id, title: task.title, reason: reason))
        }
        plan.blocks.sort { $0.start < $1.start }
        plan.gaps.sort { $0.title < $1.title }
        return plan
    }
}

extension WeekSchedule {
    /// A future slot is a preview. A blocked step never becomes actionable
    /// just because a predecessor's reserved time has elapsed.
    var nextReady: Block? { blocks.first { !$0.conditional } }
}

extension FlowSchedule {
    func needsRefresh(at now: Date, focusEnded: Bool, tasks: [FocusTask]) -> Bool {
        guard automatic == true else { return false }
        let open = Set(tasks.lazy.filter { !$0.isCompleted && $0.excludedFromPlanning != true }.map(\.id))
        return slots.contains {
            open.contains($0.id) && ($0.end <= now || $0.unplaced == true || (focusEnded && $0.start < now))
        }
    }

    /// Only repair accepted work. Pin unrelated blocks, reserve explicit clock
    /// commitments, and propagate a delay through downstream steps.
    func replanned(tasks: [FocusTask], hours: Data, routines: [String], now: Date,
                   zone: TimeZone = .current, focusing: Bool = false,
                   focusEnded: Bool = false, previousFocus: String? = nil, suspendedUntil: [String: Date] = [:]) -> Self? {
        guard automatic == true, !focusing, zone.identifier == zoneID, now < expires,
              hoursDigest == Data(SHA256.hash(data: hours)),
              slots.contains(where: { $0.end <= now || $0.unplaced == true || (focusEnded && $0.start < now) })
        else { return nil }

        let open = tasks.filter { !$0.isCompleted }
        let inventory = Dictionary(grouping: open, by: \.id)
        var reserved = [UUID: DateInterval]()
        var flexible = [UUID: Date]()
        var successors = [UUID: [UUID]]()
        var affected = Set<UUID>()
        var limits = [UUID: Date]()
        for slot in slots {
            guard let matches = inventory[slot.id], matches.count == 1, let task = matches.first,
                  task.excludedFromPlanning != true, task.waitingFor == nil,
                  slot.revision == Self.revision(task, goal: task.projectID.flatMap { inventory[$0]?.first })
            else { continue }
            let timing = task.reminderTiming
            if timing?.time != nil && timing?.preparation == false {
                for id in task.prerequisiteIDs {
                    limits[id] = min(limits[id] ?? .distantFuture, slot.start.addingTimeInterval(-600))
                }
            } else {
                flexible[slot.id] = slot.start
                for id in task.prerequisiteIDs { successors[id, default: []].append(slot.id) }
                // Stopping a timer early leaves the rest of its own slot available.
                let interrupted = focusEnded && slot.start < now && task.title != previousFocus
                if slot.end <= now || slot.unplaced == true || interrupted {
                    affected.insert(slot.id)
                }
            }
            if slot.end > now && slot.unplaced != true {
                reserved[slot.id] = DateInterval(start: slot.start, end: slot.end)
            }
        }
        guard !affected.isEmpty else { return nil }
        var queue = Array(affected)
        while let id = queue.popLast() {
            reserved[id] = nil
            for next in successors[id] ?? [] where affected.insert(next).inserted { queue.append(next) }
        }
        let repair = WeekSchedule.Repair(starts: flexible.filter { affected.contains($0.key) },
                                         durations: Dictionary(uniqueKeysWithValues: slots.map {
                                             ($0.id, Int($0.end.timeIntervalSince($0.start) / 60))
                                         }), reserved: reserved, limits: limits, expires: expires)
        let earliest = max(restUntil ?? now, focusEnded ? now.addingTimeInterval(600) : now)
        let draft = WeekSchedule.draft(tasks: open, windows: ScheduleWindow.read(hours), routines: routines,
                                       priority: slots.map(\.id), now: earliest, zone: zone, repair: repair, suspendedUntil: suspendedUntil)
        let proposed = Dictionary(uniqueKeysWithValues: draft.blocks.map { ($0.id, $0) })
        var changed = false
        var updated = self
        updated.restUntil = earliest > now ? earliest : nil
        for (index, slot) in slots.enumerated() where affected.contains(slot.id) {
            if let block = proposed[slot.id] {
                guard slot.start != block.start || slot.unplaced == true else { continue }
                updated.slots[index] = Slot(id: slot.id, start: block.start, end: block.end,
                                            revision: slot.revision, movedFrom: slot.start)
            } else if slot.unplaced != true {
                updated.slots[index].unplaced = true
            } else { continue }
            changed = true
        }
        return changed ? updated : nil
    }
}

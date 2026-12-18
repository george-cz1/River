import Foundation

/// Only completed timed work contributes. Keep raw observations off the network
/// and out of SwiftData, including any synced task or journal content.
struct ScheduleLearning: Codable {
    static let key = "river.focus.learning.v1"
    static let tokenKey = "river.focus.learning.token"
    private struct Sample: Codable {
        let id: UUID
        let day: String
        let end: Date
        var seconds: Int
        var completed = false
        var category: String?
        var estimate: Int?
    }
    private var samples: [Sample] = []

    static var token: String? { UserDefaults.standard.string(forKey: tokenKey) }

    static func setEnabled(_ enabled: Bool) {
        let defaults = UserDefaults.standard
        if enabled {
            if token == nil { defaults.set(UUID().uuidString, forKey: tokenKey) }
        } else {
            defaults.removeObject(forKey: tokenKey)
            defaults.removeObject(forKey: key)
        }
    }

    static func read(_ data: Data, now: Date) -> Self {
        guard var value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        value.samples.removeAll { now.timeIntervalSince($0.end) > 60 * 86400 || $0.end > now }
        return value
    }

    private static func update(_ change: (inout Self) -> Void) {
        guard token != nil else { return }
        let defaults = UserDefaults.standard
        var value = read(defaults.data(forKey: key) ?? Data(), now: .now)
        change(&value)
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    static func finishSession(_ state: TimerState) {
        guard let token, state.learningToken == token, let id = state.focusTaskID,
              let start = state.focusStartedAt else { return }
        update { $0.record(id: id, start: start, end: Date(), seconds: state.measuredWorkSeconds) }
    }

    static func complete(_ task: FocusTask) {
        guard task.isCompleted else { return }
        update { $0.confirm(task, at: .now) }
    }

    static func forget(_ id: UUID) {
        update { $0.samples.removeAll { $0.id == id } }
    }

    mutating func record(id: UUID, start: Date, end: Date, seconds: Int) {
        let cal = Calendar(identifier: .gregorian)
        guard seconds > 0, seconds <= 8 * 3600, end.timeIntervalSince(start) >= Double(seconds) - 2,
              cal.isDate(start, inSameDayAs: end) else { return }
        let day = ScheduleWindow.dayKey(end, cal)
        let prior = samples.last { $0.id == id && !$0.completed && $0.day == day }
        samples.removeAll { $0.id == id }
        samples.append(Sample(id: id, day: day, end: end, seconds: seconds + (prior?.seconds ?? 0)))
        if samples.count > 200 { samples.removeFirst(samples.count - 200) }
    }

    mutating func confirm(_ task: FocusTask, at now: Date) {
        guard let i = samples.lastIndex(where: { $0.id == task.id && !$0.completed }) else { return }
        guard task.isCompleted, !task.isProjectGoal, task.excludedFromPlanning != true,
              (0...300).contains(now.timeIntervalSince(samples[i].end)),
              (120...28800).contains(samples[i].seconds) else {
            samples.remove(at: i)
            return
        }
        samples[i].completed = true
        if let estimate = task.originalModelMinutes, estimate == task.estimatedMinutes, estimate > 0 {
            samples[i].category = task.aiCategory
            samples[i].estimate = estimate
        }
    }

    var completedCount: Int { samples.filter(\.completed).count }

    /// Typical busy-day workload is a preference, never an enforced limit.
    func dailyMinutes(before now: Date) -> Int? {
        let today = ScheduleWindow.dayKey(now, Calendar(identifier: .gregorian))
        let days = Dictionary(grouping: samples.filter { $0.completed && $0.day < today }, by: \.day)
        let totals = days.values.filter { $0.count >= 2 }.map { day in
            day.reduce(0) { $0 + $1.seconds } / 60
        }.sorted()
        guard totals.count >= 5 else { return nil }
        return max(90, totals[(totals.count - 1) * 3 / 4])
    }

    func minutes(for task: FocusTask) -> Int {
        let base = task.estimatedMinutes
        guard let category = task.aiCategory, base == task.originalModelMinutes,
              (5...480).contains(base), task.excludedFromPlanning != true else { return base }
        let ratios = samples.suffix(100).compactMap { sample -> Double? in
            guard sample.completed, sample.category == category, let estimate = sample.estimate,
                  estimate >= 5, sample.id != task.id else { return nil }
            return Double(sample.seconds) / (60 * Double(estimate))
        }.sorted()
        guard ratios.count >= 5 else { return base }
        let median = (ratios[ratios.count / 2] + ratios[(ratios.count - 1) / 2]) / 2
        let factor = max(0.8, min(1.5, (1 + median) / 2))
        return Int((Double(base) * factor).rounded())
    }
}

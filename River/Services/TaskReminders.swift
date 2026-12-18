import SwiftUI
import SwiftData
@preconcurrency import UserNotifications

/// Local one-shot alerts. The pending request on this iPhone is the receipt.
/// Synced tasks alone never grant another device permission to schedule.
@MainActor @Observable
final class TaskReminders {
    static let shared = TaskReminders()
    nonisolated static let prefix = "river.commitment."
    private let center = UNUserNotificationCenter.current()
    private(set) var pending: [UUID: Date] = [:]
    private(set) var checks: [UUID: Date] = [:]
    private var incomplete = Set<UUID>()
    private var pairRevisions: [UUID: String] = [:]
    nonisolated private static let suffix = ".check"

    func next(_ id: UUID, after now: Date = .now) -> Date? {
        if let first = pending[id], first > now { return first }
        if let last = checks[id], last > now { return last }
        return nil
    }

    private(set) var authorization: UNAuthorizationStatus?
    private(set) var allowed = false

    func askForNotificationsIfNeeded() async {
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = await PlanningNotificationService.shared.requestAuthorization()
        }
        await refresh()
    }

    private(set) var busy = Set<UUID>()
    private(set) var automatic: [UUID: String] = [:]
    private(set) var automaticErrors: [UUID: String] = [:]
    private var reserved = Set<Date>()
    private var cancelled = Set<UUID>()
    private var snapshotVersion = 0
    // Remember a choice on this phone only. Never re-prompt immediately after turning an alert off.
    private var answered = UserDefaults.standard.stringArray(forKey: "river.reminders.answered") ?? []
    func hasAnswered(_ id: UUID) -> Bool { answered.contains(id.uuidString) }

    func dismissSuggestion(_ id: UUID) {
        guard !hasAnswered(id) else { return }
        answered = Array((answered + [id.uuidString]).suffix(256))
        UserDefaults.standard.set(answered, forKey: "river.reminders.answered")
    }

    var opened: UUID?
    var removalWarning = false

    nonisolated static func taskID(_ identifier: String) -> UUID? {
        guard identifier.hasPrefix(prefix) else { return nil }
        var value = identifier.dropFirst(prefix.count)
        if value.hasSuffix(suffix) { value = value.dropLast(suffix.count) }
        return UUID(uuidString: String(value))
    }

    func refresh() async {
        snapshotVersion += 1
        let version = snapshotVersion
        let settings = await center.notificationSettings()
        let requests = await center.pendingNotificationRequests()
        guard version == snapshotVersion else { return }
        authorization = settings.authorizationStatus
        allowed = settings.authorizationStatus == .authorized && settings.alertSetting == .enabled
        automatic = requests.reduce(into: [:]) { result, request in
            if let id = Self.taskID(request.identifier),
               let revision = request.content.userInfo["automatic"] as? String {
                result[id] = revision
            }
        }
        var dates: [UUID: Date] = [:]
        var finals: [UUID: Date] = [:]
        var revisions: [UUID: String] = [:]
        var expectedStarts: [UUID: Date] = [:]
        for request in requests {
            guard let id = Self.taskID(request.identifier),
                  let trigger = request.trigger as? UNCalendarNotificationTrigger,
                  let date = trigger.nextTriggerDate() else { continue }
            dates[id] = min(dates[id] ?? date, date)
            if request.identifier.hasSuffix(Self.suffix) { finals[id] = date }
            if let revision = request.content.userInfo["pair"] as? String,
               let start = request.content.userInfo["start"] as? Double {
                revisions[id] = revision
                expectedStarts[id] = Date(timeIntervalSince1970: start)
            }
        }
        // If scheduling was interrupted between adds, retire the orphan.
        let now = Date()
        incomplete = Set(expectedStarts.compactMap { id, start in
            finals[id] == nil || (start > now && dates[id] != start) ? id : nil
        })
        pending = dates
        checks = finals
        pairRevisions = revisions
    }

    static func revision(_ task: FocusTask) -> String {
        DayPlan.digest([task.title, task.timingPhrase ?? "", task.captureTimeZone ?? "",
                        String(task.capturedAt?.timeIntervalSince1970 ?? 0)])
    }

    // Only new, visible Stream submissions carry a consent stamp. Recovery of
    // older records, synced tasks and captures made while alerts were off never qualify.
    func consider(_ task: FocusTask, source: String, consent: String?, trailingIdea: String?) async {
        guard let consent, SmartReminderPolicy.consent == consent,
              let captured = task.capturedAt, let zone = task.captureTimeZone,
              let date = SmartReminderPolicy.candidate(source: source, title: task.title,
                  phrase: task.timingPhrase, captured: captured, zone: zone, trailingIdea: trailingIdea),
              !hasAnswered(task.id), pending[task.id] == nil else { return }
        do {
            try await schedule(task, at: date, automaticConsent: consent)
        } catch {
            await refresh()
            if pending[task.id] == nil && !task.isCompleted && task.modelContext != nil {
                if automaticErrors.count >= 128 { automaticErrors.removeAll() }
                automaticErrors[task.id] = error.localizedDescription
            }
        }
    }

    private static func trigger(_ date: Date) throws -> (UNCalendarNotificationTrigger, Date) {
        // Use an absolute instant so travelling cannot shift a confirmed alert.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var parts = calendar.dateComponents([.year,.month,.day,.hour,.minute], from: date)
        parts.timeZone = calendar.timeZone
        parts.second = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        guard let expected = calendar.date(from: parts), expected > Date(),
              trigger.nextTriggerDate() == expected else { throw Failure.past }
        return (trigger, expected)
    }

    func schedulePair(_ task: FocusTask, plan: ReminderSuggestion.FollowUp) async throws {
        let id = task.id
        let revision = Self.revision(task)
        let key = Self.prefix + id.uuidString
        let dates: Set<Date> = [plan.start, plan.check]
        guard busy.insert(id).inserted else { throw Failure.busy }
        defer { busy.remove(id); cancelled.remove(id) }
        guard reserved.isDisjoint(with: dates) else { throw Failure.conflict }
        reserved.formUnion(dates)
        defer { reserved.subtract(dates) }

        func validate() throws {
            guard !cancelled.contains(id), task.modelContext != nil, !task.isCompleted,
                  Self.revision(task) == revision,
                  task.reminderTiming?.followUp(title: task.title, zone: task.captureTimeZone, now: .now) == plan
            else { throw Failure.changed }
        }
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        let authorization = await center.notificationSettings()
        guard authorization.authorizationStatus == .authorized,
              authorization.alertSetting == .enabled else { throw Failure.disabled }
        let existing = await center.pendingNotificationRequests()
        try validate()
        guard !hasAnswered(id), !existing.contains(where: { Self.taskID($0.identifier) == id }) else { throw Failure.changed }
        guard existing.count <= 62 else { throw Failure.capacity }
        for request in existing {
            if let time = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(),
               dates.contains(time) { throw Failure.conflict }
        }
        let entries = [(key, plan.start), (key + Self.suffix, plan.check)]
        do {
            for (identifier, date) in entries {
                try validate()
                let content = UNMutableNotificationContent()
                content.title = "River"
                content.body = date == plan.start ? "Time to get started. Open Flow for details." : "Still on your list? Open Flow to check."
                content.sound = .default
                content.userInfo = ["pair": revision, "start": plan.start.timeIntervalSince1970, "check": plan.check.timeIntervalSince1970]
                let (trigger, _) = try Self.trigger(date)
                try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            }
            let verified = await center.pendingNotificationRequests()
            let latest = await center.notificationSettings()
            try validate()
            guard latest.authorizationStatus == .authorized, latest.alertSetting == .enabled else { throw Failure.disabled }
            for (identifier, date) in entries {
                guard let request = verified.first(where: { $0.identifier == identifier }),
                      request.content.userInfo["pair"] as? String == revision,
                      (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() == date else {
                    throw Failure.unverified
                }
            }
        } catch {
            cancel(id)
            throw error
        }
        snapshotVersion += 1
        pending[id] = plan.start
        checks[id] = plan.check
        incomplete.remove(id)
        pairRevisions[id] = revision
        automaticErrors[id] = nil
        allowed = true
        dismissSuggestion(id)
    }

    func schedule(_ task: FocusTask, at date: Date, automaticConsent: String? = nil) async throws {
        let revision = Self.revision(task)
        guard reserved.insert(date).inserted else { throw Failure.conflict }
        defer { reserved.remove(date) }
        let id = task.id
        guard busy.insert(id).inserted else { throw Failure.busy }
        defer { busy.remove(id); cancelled.remove(id) }
        let settings = await center.notificationSettings()
        if automaticConsent == nil && settings.authorizationStatus == .notDetermined {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        let authorization = await center.notificationSettings()
        guard authorization.authorizationStatus == .authorized,
              authorization.alertSetting == .enabled else { throw Failure.disabled }
        guard !cancelled.contains(id), task.modelContext != nil, !task.isCompleted else { throw Failure.closed }

        let (trigger, expected) = try Self.trigger(date)
        let key = Self.prefix + id.uuidString
        let content = UNMutableNotificationContent()
        if let automaticConsent {
            let requests = await center.pendingNotificationRequests()
            guard SmartReminderPolicy.consent == automaticConsent,
                  !cancelled.contains(id), !hasAnswered(id),
                  task.captureTimeZone == TimeZone.current.identifier,
                  Self.revision(task) == revision, !task.isCompleted, task.modelContext != nil else { throw Failure.changed }
            guard !requests.contains(where: { request in
                Self.taskID(request.identifier) == id || (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() == expected
            }) else { throw Failure.conflict }
            content.userInfo = ["automatic": revision]
        }
        content.title = "River"
        content.body = "You have a reminder. Open Flow to see it."
        content.sound = .default
        let request = UNNotificationRequest(identifier: key, content: content, trigger: trigger)
        try await center.add(request)
        // A manual edit replaces the whole sequence with the chosen time.
        let finalKey = key + Self.suffix
        center.removePendingNotificationRequests(withIdentifiers: [finalKey])
        center.removeDeliveredNotifications(withIdentifiers: [finalKey])
        let check = await center.pendingNotificationRequests()
        guard !check.contains(where: { $0.identifier == finalKey }) else {
            cancel(id)
            throw Failure.unverified
        }
        checks[id] = nil
        incomplete.remove(id)
        pairRevisions[id] = nil
        if cancelled.contains(id) || task.modelContext == nil || task.isCompleted {
            cancel(id)
            throw Failure.closed
        }
        if let automaticConsent, SmartReminderPolicy.consent != automaticConsent || Self.revision(task) != revision {
            cancel(id)
            throw Failure.changed
        }
        guard let actual = check.first(where: { $0.identifier == key })?.trigger as? UNCalendarNotificationTrigger,
              actual.nextTriggerDate() == expected else { throw Failure.unverified }
        snapshotVersion += 1
        automatic[id] = automaticConsent == nil ? nil : revision
        automaticErrors[id] = nil
        pending[id] = expected
        dismissSuggestion(id)
        allowed = true
        center.removeDeliveredNotifications(withIdentifiers: [key])
    }

    func cancel(_ id: UUID) {
        if busy.contains(id) { cancelled.insert(id) }
        let key = Self.prefix + id.uuidString
        let keys = [key, key + Self.suffix]
        checks[id] = nil
        incomplete.remove(id)
        pairRevisions[id] = nil
        snapshotVersion += 1
        automatic[id] = nil
        automaticErrors[id] = nil
        pending[id] = nil
        center.removePendingNotificationRequests(withIdentifiers: keys)
        center.removeDeliveredNotifications(withIdentifiers: keys)
        Task {
            let requests = await center.pendingNotificationRequests()
            let delivered = await center.deliveredNotifications()
            if !busy.contains(id), pending[id] == nil,
               requests.contains(where: { keys.contains($0.identifier) }) ||
               delivered.contains(where: { keys.contains($0.request.identifier) }) {
                removalWarning = true
            }
            await refresh()
        }
    }

    /// Called after store changes, foregrounding and sync. Never touch timer or planning alerts.
    func reconcile(in context: ModelContext) async {
        await refresh()
        let delivered = await center.deliveredNotifications()
        let ids = Set(pending.keys).union(busy).union(delivered.compactMap { Self.taskID($0.request.identifier) })
        guard !ids.isEmpty, !Task.isCancelled else { return }
        let keys = Array(ids)
        let descriptor = FetchDescriptor<FocusTask>(predicate: #Predicate { keys.contains($0.id) && !$0.isCompleted })
        guard let active = try? context.fetch(descriptor) else { return }
        for id in ids.subtracting(active.map(\.id)) { cancel(id) }
        for task in active {
            if let revision = pairRevisions[task.id] ?? automatic[task.id], !busy.contains(task.id),
               incomplete.contains(task.id) || revision != Self.revision(task) {
                cancel(task.id)
                automaticErrors[task.id] = "This task changed. Check the reminder time."
            }
        }
    }

    enum Failure: LocalizedError {
        case capacity, busy, disabled, past, closed, unverified, conflict, changed
        var errorDescription: String? {
            switch self {
            case .capacity: "There isn’t room for two more alerts. Try one reminder."
            case .conflict: "There’s already a reminder at this time. Choose another time."
            case .changed: "I couldn’t set this reminder. Check the time."
            case .busy: "This reminder is still updating."
            case .disabled: "Alerts are off. Allow River notifications in Settings."
            case .past: "Choose a time later than now."
            case .closed: "This task is no longer open."
            case .unverified: "Couldn’t confirm the reminder. Check the time in Flow."
            }
        }
    }
}

final class RiverNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = RiverNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler(TaskReminders.taskID(notification.request.identifier) == nil ? [] : [.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let id = TaskReminders.taskID(response.notification.request.identifier) {
            Task { @MainActor in TaskReminders.shared.opened = id }
        }
        completionHandler()
    }
}

import Foundation
import UserNotifications

@Observable
@MainActor
final class PlanningNotificationService {
    static let shared = PlanningNotificationService()

    private static let notificationID = "com.george.river.planningRitual"

    private let prompts = [
        "Ready to plan your day?",
        "What's on your mind this morning?",
        "Let's map out today.",
        "Morning — time to set your course.",
        "What matters most today?",
    ]

    private(set) var isAuthorized = false

    private init() {}

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: UserDefaultsKeys.planningRitualEnabled)
    }

    var scheduledHour: Int {
        let stored = UserDefaults.standard.integer(forKey: UserDefaultsKeys.planningRitualHour)
        return stored == 0 ? 8 : stored
    }

    var scheduledMinute: Int {
        UserDefaults.standard.integer(forKey: UserDefaultsKeys.planningRitualMinute)
    }

    func checkAuthorization() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        isAuthorized = settings.authorizationStatus == .authorized
    }

    func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            isAuthorized = granted
            return granted
        } catch {
            return false
        }
    }

    func enable(hour: Int = 8, minute: Int = 0) async {
        UserDefaults.standard.set(true, forKey: UserDefaultsKeys.planningRitualEnabled)
        UserDefaults.standard.set(hour, forKey: UserDefaultsKeys.planningRitualHour)
        UserDefaults.standard.set(minute, forKey: UserDefaultsKeys.planningRitualMinute)

        if !isAuthorized {
            _ = await requestAuthorization()
        }

        await scheduleNotification(hour: hour, minute: minute)
    }

    func disable() {
        UserDefaults.standard.set(false, forKey: UserDefaultsKeys.planningRitualEnabled)
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [Self.notificationID]
        )
    }

    func updateTime(hour: Int, minute: Int) async {
        UserDefaults.standard.set(hour, forKey: UserDefaultsKeys.planningRitualHour)
        UserDefaults.standard.set(minute, forKey: UserDefaultsKeys.planningRitualMinute)
        if isEnabled {
            await scheduleNotification(hour: hour, minute: minute)
        }
    }

    func rescheduleIfNeeded() async {
        guard isEnabled else { return }
        await scheduleNotification(hour: scheduledHour, minute: scheduledMinute)
    }

    private func scheduleNotification(hour: Int, minute: Int) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])

        let content = UNMutableNotificationContent()
        content.title = "River"
        content.body = prompts.randomElement() ?? prompts[0]
        content.sound = .default
        content.userInfo = ["deepLink": "river://plan"]

        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger)

        try? await center.add(request)
    }
}

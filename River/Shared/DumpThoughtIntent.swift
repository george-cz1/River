#if os(iOS)
import AppIntents
import Foundation

/// A thought captured outside the app, waiting to be sorted when River next opens.
struct PendingThought: Codable, Sendable, Equatable {
    let text: String
    let timestamp: Date
    var retryCount: Int = 0

    init(text: String, timestamp: Date, retryCount: Int = 0) {
        self.text = text
        self.timestamp = timestamp
        self.retryCount = retryCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text)
        timestamp = try c.decode(Date.self, forKey: .timestamp)
        retryCount = try c.decodeIfPresent(Int.self, forKey: .retryCount) ?? 0
    }
}

/// Queue of pending thoughts stored in App Group UserDefaults as JSON-encoded entries.
enum PendingThoughtStore {
    static let key = "pendingThoughts"

    static func enqueue(_ thought: PendingThought) {
        guard let defaults = AppGroup.userDefaults,
              let data = try? JSONEncoder().encode(thought) else { return }
        var queue = defaults.array(forKey: key) as? [Data] ?? []
        queue.append(data)
        defaults.set(queue, forKey: key)
    }

    /// Returns all queued thoughts (oldest first) and clears the queue.
    static func drain() -> [PendingThought] {
        guard let defaults = AppGroup.userDefaults,
              let queue = defaults.array(forKey: key) as? [Data] else { return [] }
        defaults.removeObject(forKey: key)
        return queue.compactMap { try? JSONDecoder().decode(PendingThought.self, from: $0) }
    }
}

struct DumpThoughtIntent: AppIntent {
    static let title: LocalizedStringResource = "Dump Thought to River"
    static let description = IntentDescription("Capture a thought for River to sort")

    @Parameter(title: "Thought", requestValueDialog: "What's on your mind?")
    var thought: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        // No inline text (e.g. "Dump to River" via Siri): ask for it instead of capturing nothing.
        guard let text = thought?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            throw $thought.needsValueError("What's on your mind?")
        }

        PendingThoughtStore.enqueue(PendingThought(text: text, timestamp: Date()))

        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(NotificationNames.pendingThoughtAdded as CFString),
            nil,
            nil,
            true
        )

        return .result(dialog: "Got it. River will sort it.")
    }
}
#endif

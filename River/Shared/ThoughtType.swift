import SwiftUI

/// Classification of a brain-dump thought, assigned by the AI planner.
enum ThoughtType: String, Codable, CaseIterable, Sendable {
    case task, reminder, idea, worry, reflection, gratitude, venting, decision

    // MARK: - Palette (semantic to the journal, independent of the theme system)

    private static let sageHex = "#7FA88C"
    private static let orangeHex = "#E8954A"
    private static let goldHex = "#D4A843"
    private static let softRedHex = "#D86F6F"
    private static let purpleHex = "#9B7FC9"
    private static let greenHex = "#5DAA6E"
    private static let greyHex = "#8E8E93"
    private static let blueHex = "#5B8FD9"

    var displayName: String {
        switch self {
        case .task: "Task"
        case .reminder: "Reminder"
        case .idea: "Idea"
        case .worry: "Worry"
        case .reflection: "Reflection"
        case .gratitude: "Gratitude"
        case .venting: "Venting"
        case .decision: "Decision"
        }
    }

    var color: Color {
        switch self {
        case .task: Color(hex: Self.sageHex)
        case .reminder: Color(hex: Self.orangeHex)
        case .idea: Color(hex: Self.goldHex)
        case .worry: Color(hex: Self.softRedHex)
        case .reflection: Color(hex: Self.purpleHex)
        case .gratitude: Color(hex: Self.greenHex)
        case .venting: Color(hex: Self.greyHex)
        case .decision: Color(hex: Self.blueHex)
        }
    }

    var sfSymbol: String {
        switch self {
        case .task: "checkmark.circle"
        case .reminder: "bell"
        case .idea: "lightbulb"
        case .worry: "cloud.rain"
        case .reflection: "moon.stars"
        case .gratitude: "heart"
        case .venting: "wind"
        case .decision: "arrow.triangle.branch"
        }
    }

    /// Maps an AI response label to a case. Unknown labels fall back to `.reflection`.
    init?(fromAILabel label: String) {
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self = ThoughtType(rawValue: normalized) ?? .reflection
    }
}

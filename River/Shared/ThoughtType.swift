import SwiftUI

/// Classification of a brain-dump thought, assigned by the AI planner.
enum ThoughtType: String, Codable, CaseIterable, Sendable {
    case task, reminder, idea, worry, reflection, gratitude, venting, decision

    // MARK: - Palette (semantic to the journal, independent of the theme system)

    private static let blackHex = "#1A1A1A"
    private static let tealHex = "#2DB5A0"
    private static let goldHex = "#D4A843"
    private static let softRedHex = "#C97064"
    private static let purpleHex = "#9080C0"
    private static let greenHex = "#5AAF7A"
    private static let greyHex = "#AAAAAA"
    private static let blueHex = "#5A8FCC"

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
        case .task: Color(hex: Self.blackHex)
        case .reminder: Color(hex: Self.tealHex)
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

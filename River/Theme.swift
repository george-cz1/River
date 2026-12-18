import SwiftUI

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - App Colors

enum AppColors {
    static let background = adaptiveColor(light: "FFFFFF", dark: "111111")
    static let textPrimary = adaptiveColor(light: "1A1A1A", dark: "F0F0F0")
    static let textSecondary = adaptiveColor(light: "686868", dark: "ABABAB")
    static let textMuted = adaptiveColor(light: "707070", dark: "A0A0A0")
    static let surface = adaptiveColor(light: "F6F6F6", dark: "1A1A1A")
    static let divider = adaptiveColor(light: "F0F0F0", dark: "222222")
    static let accent = adaptiveColor(light: "1A1A1A", dark: "F0F0F0")
    static let accentForeground = adaptiveColor(light: "FFFFFF", dark: "111111")

    static let completed = Color(hex: "8E8E93")
    static let destructive = Color(hex: "C97064")
    static let breakPhase = Color(hex: "4A8B9C")

    // Legacy aliases — point to the new fixed tokens so existing call sites compile
    static var sage: Color { accent }
    static var sageSoft: Color { surface }
    static var river: Color { accent }
    static var riverSoft: Color { surface }
    static var focusBlue: Color { accent }
    static var focusBlueSoft: Color { surface }
    static var workPhase: Color { accent }
    static let success = Color(hex: "4A8B9C")
    static let border = divider
    static let stone = Color(hex: "6B7B7C")
    static let sand = stone
}

// MARK: - App Typography

enum AppFonts {
    static let prompt = Font.system(.title, weight: .light)
    static let journalBody = Font.body
    static func timerDisplay(size: CGFloat = 64) -> Font {
        .custom("CormorantGaramond-Light", size: size)
    }

    static func display(size: CGFloat = 28) -> Font {
        .system(size: size, weight: .light)
    }

    static let title = Font.system(size: 22, weight: .semibold)
    static let headline = Font.system(size: 17, weight: .medium)
    static let body = Font.system(size: 17, weight: .regular)
    static let caption = Font.system(size: 12, weight: .regular)
    static let caption2 = Font.system(size: 11, weight: .regular)
}

// MARK: - View Modifiers

struct CardStyle: ViewModifier {
    var showBorder: Bool = false

    func body(content: Content) -> some View {
        content
            .background(AppColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                showBorder
                    ? RoundedRectangle(cornerRadius: 16)
                        .stroke(AppColors.divider, lineWidth: 1)
                    : nil
            )
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var isFullWidth: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFonts.headline)
            .foregroundStyle(AppColors.accentForeground)
            .frame(maxWidth: isFullWidth ? .infinity : nil)
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
            .background(AppColors.accent.opacity(configuration.isPressed ? 0.85 : 1.0))
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFonts.headline)
            .foregroundStyle(AppColors.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
            .background(AppColors.textSecondary.opacity(configuration.isPressed ? 0.06 : 0.04))
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

extension View {
    func cardStyle() -> some View {
        modifier(CardStyle())
    }
}

import SwiftUI

/// Brief success state shown after saving. Auto-dismisses after 2 seconds or on tap.
struct ConfirmationView: View {
    let taskCount: Int
    let thoughtCount: Int
    let onDismiss: () -> Void

    @State private var appeared = false
    @State private var dismissed = false

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(AppColors.sage)
                Text("Captured, sorted, you're free.")
                    .font(AppFonts.timerDisplay(size: 28))
                    .foregroundStyle(AppColors.textPrimary)
                    .multilineTextAlignment(.center)
                if !summary.isEmpty {
                    Text(summary)
                        .font(AppFonts.body)
                        .foregroundStyle(AppColors.textSecondary)
                }
            }
            .padding(32)
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared ? 1 : 0.96)
        }
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }
        .onAppear {
            withAnimation(.easeOut(duration: 0.5)) { appeared = true }
        }
        .task {
            try? await Task.sleep(for: .seconds(2))
            dismiss()
        }
    }

    private var summary: String {
        var parts: [String] = []
        if taskCount > 0 { parts.append("\(taskCount) \(taskCount == 1 ? "task" : "tasks") added") }
        if thoughtCount > 0 { parts.append("\(thoughtCount) \(thoughtCount == 1 ? "thought" : "thoughts") captured") }
        return parts.joined(separator: ", ")
    }

    private func dismiss() {
        guard !dismissed else { return }
        dismissed = true
        onDismiss()
    }
}

import SwiftUI

struct ProUpgradeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(PurchaseManager.self) private var purchaseManager

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    Text("River Pro").tourStyle(.title).accessibilityAddTraits(.isHeader)
                    feature("Speak your mind", "Say it all at once. River puts tasks in Flow and notes in Thoughts.")
                    feature("Plan together", "Choose where to start. Ask River about notes you’ve saved.")
                    feature("Focus your way", "Add as many tasks as you need. Set a timer and block distractions.")
                    feature("Look back", "Review your focus sessions and time spent.")
                    VStack(spacing: 14) {
                        if purchaseManager.isPro {
                            Text("River Pro is active")
                        } else {
                            Button {
                                Task { await purchaseManager.purchaseDevicePro() }
                            } label: {
                                Text("Get River Pro")
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .foregroundStyle(AppColors.accentForeground)
                                    .background(AppColors.accent, in: Capsule())
                            }
                            Text("One-time purchase for iPhone.")
                                .tourStyle(.caption)
                            Button("Restore purchases") {
                                Task { await purchaseManager.restorePurchases() }
                            }
                            if purchaseManager.isLoading { ProgressView() }
                            if let error = purchaseManager.error {
                                Text(error).tourStyle(.caption)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .disabled(purchaseManager.isLoading)
                }
                .padding(28)
            }
            .background(AppColors.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .tint(AppColors.accent)
    }

    private func feature(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).tourStyle(.emphasis)
            Text(detail).tourStyle(.body)
        }
    }
}

import SwiftUI
import SwiftData

/// Compact type picker for a journal entry. Tapping a chip reclassifies the entry and dismisses.
struct ReclassifySheet: View {
    let entry: JournalEntry

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 130), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(entry.text)
                        .font(AppFonts.body)
                        .foregroundStyle(AppColors.textSecondary)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                        ForEach(ThoughtType.allCases, id: \.self) { type in
                            chip(for: type)
                        }
                    }
                }
                .padding(20)
            }
            .background(AppColors.background.ignoresSafeArea())
            .navigationTitle("Reclassify")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private func chip(for type: ThoughtType) -> some View {
        let isCurrent = entry.resolvedType == type
        return Button {
            select(type)
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(type.color)
                    .frame(width: 10, height: 10)
                Text(type.displayName)
                    .font(AppFonts.headline)
                    .foregroundStyle(AppColors.textPrimary)
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(type.color)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Capsule().fill(isCurrent ? type.color.opacity(0.18) : AppColors.surface)
            )
            .overlay(
                Capsule().stroke(isCurrent ? type.color : AppColors.border, lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(type.displayName)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private func select(_ type: ThoughtType) {
        if entry.resolvedType != type {
            entry.userOverriddenType = type.rawValue
            if type == .task {
                modelContext.insert(FocusTask(title: entry.text))
            }
            try? modelContext.save()
        }
        dismiss()
    }
}

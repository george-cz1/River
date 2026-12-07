import SwiftUI
import SwiftData

/// A single quiet journal line: color dot, text, relative time. Tap to expand.
struct JournalEntryRow: View {
    let entry: JournalEntry
    @Environment(\.modelContext) private var modelContext
    @State private var isExpanded = false
    @State private var isReclassifying = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Circle()
                .fill(entry.resolvedType.color)
                .frame(width: 10, height: 10)
                .padding(.top, 7)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(entry.text)
                        .font(AppFonts.body)
                        .foregroundStyle(AppColors.textPrimary)
                        .lineLimit(isExpanded ? nil : 2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !isExpanded {
                        Text(relativeTimestamp)
                            .font(AppFonts.caption)
                            .foregroundStyle(AppColors.textSecondary)
                    }
                }

                if isExpanded {
                    Text("\(entry.resolvedType.displayName) · \(entry.createdAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                }
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if entry.resolvedType != .task {
                Button {
                    moveToTasks()
                } label: {
                    Label("Move to Tasks", systemImage: "checklist")
                }
                .tint(AppColors.sage)
            }
        }
        .contextMenu {
            Button {
                isReclassifying = true
            } label: {
                Label("Reclassify", systemImage: "tag")
            }
        }
        .sheet(isPresented: $isReclassifying) {
            ReclassifySheet(entry: entry)
        }
    }

    private var relativeTimestamp: String {
        if Calendar.current.isDateInYesterday(entry.createdAt) { return "Yesterday" }
        if Date().timeIntervalSince(entry.createdAt) < 60 { return "Just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: entry.createdAt, relativeTo: Date())
    }

    private func moveToTasks() {
        entry.userOverriddenType = ThoughtType.task.rawValue
        modelContext.insert(FocusTask(title: entry.text))
        try? modelContext.save()
    }
}

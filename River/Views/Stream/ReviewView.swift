import SwiftUI
import SwiftData

/// Shows AI classification results: proposed tasks (approve / edit / reject) and a
/// summary of auto-approved journal entries.
struct ReviewView: View {
    let result: ClassificationResult
    let transcript: String
    /// Called after saving with (tasks added, thoughts captured).
    let onSaved: (Int, Int) -> Void
    let onDiscard: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Query private var existingTasks: [FocusTask]

    @State private var tasks: [ProposedTask]
    @State private var excluded: Set<UUID> = []
    @State private var expandedGroups: Set<ThoughtType> = []
    @State private var showTranscript = false

    init(result: ClassificationResult, transcript: String, onSaved: @escaping (Int, Int) -> Void, onDiscard: @escaping () -> Void) {
        self.result = result
        self.transcript = transcript
        self.onSaved = onSaved
        self.onDiscard = onDiscard
        _tasks = State(initialValue: result.tasks)
    }

    private var approvedCount: Int { tasks.filter { !excluded.contains($0.id) }.count }

    private var groupedThoughts: [(type: ThoughtType, items: [ClassifiedThought])] {
        ThoughtType.allCases.compactMap { type in
            let items = result.journalEntries.filter { $0.type == type }
            return items.isEmpty ? nil : (type, items)
        }
    }

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        header
                        if !tasks.isEmpty { tasksSection }
                        if !result.journalEntries.isEmpty { journalSection }
                        if tasks.isEmpty && result.journalEntries.isEmpty {
                            Text("Nothing to sort this time.")
                                .font(AppFonts.body)
                                .foregroundStyle(AppColors.textSecondary)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 40)
                    .padding(.bottom, 24)
                }
                footer
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Here's what I heard")
                .font(AppFonts.display(size: 28))
                .foregroundStyle(AppColors.textPrimary)
            if !transcript.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showTranscript.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "quote.opening")
                            .font(.caption2)
                        Text(showTranscript ? "Hide transcript" : "Show transcript")
                            .font(AppFonts.caption)
                        Image(systemName: showTranscript ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                    }
                    .foregroundStyle(AppColors.textSecondary)
                }
                .buttonStyle(.plain)
                if showTranscript {
                    Text(transcript)
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColors.textSecondary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            if let acknowledged = result.acknowledged {
                Text(acknowledged)
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textSecondary)
            }
        }
    }

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tasks")
                .font(AppFonts.headline)
                .foregroundStyle(AppColors.textSecondary)
            ForEach($tasks) { $task in
                ReviewTaskRow(
                    task: $task,
                    isIncluded: !excluded.contains(task.id),
                    onToggle: { toggle(task.id) }
                )
            }
            if result.deferredCount > 0 {
                Text("\(result.deferredCount) more saved for later")
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
        }
    }

    private var journalSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Captured in your journal")
                .font(AppFonts.headline)
                .foregroundStyle(AppColors.textSecondary)
            ForEach(groupedThoughts, id: \.type) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if expandedGroups.contains(group.type) {
                                expandedGroups.remove(group.type)
                            } else {
                                expandedGroups.insert(group.type)
                            }
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Circle().fill(group.type.color).frame(width: 10, height: 10)
                            Text(groupLabel(group.type, count: group.items.count))
                                .font(AppFonts.body)
                                .foregroundStyle(AppColors.textPrimary)
                            Spacer()
                            Image(systemName: expandedGroups.contains(group.type) ? "chevron.up" : "chevron.down")
                                .font(.caption)
                                .foregroundStyle(AppColors.textSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if expandedGroups.contains(group.type) {
                        ForEach(group.items) { item in
                            Text(item.text)
                                .font(AppFonts.caption)
                                .foregroundStyle(AppColors.textSecondary)
                                .padding(.leading, 20)
                        }
                    }
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Button(action: save) {
                Text(primaryTitle)
                    .font(AppFonts.headline)
                    .foregroundStyle(AppColors.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(AppColors.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)

            Button("Discard", action: onDiscard)
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    // MARK: - Helpers

    private var primaryTitle: String {
        if tasks.isEmpty { return "Done" }
        if approvedCount == 0 { return "Save thoughts" }
        if approvedCount == tasks.count { return "Add all to Today" }
        return "Add \(approvedCount) to Today"
    }

    private func groupLabel(_ type: ThoughtType, count: Int) -> String {
        let name = type.displayName.lowercased()
        let plural = count == 1 ? name : (name == "venting" || name == "gratitude" ? name : name + "s")
        return "\(count) \(plural) captured"
    }

    private func toggle(_ id: UUID) {
        withAnimation(.easeInOut(duration: 0.15)) {
            if excluded.contains(id) { excluded.remove(id) } else { excluded.insert(id) }
        }
    }

    private func save() {
        let base = (existingTasks.map(\.sortOrder).max() ?? 0) + 1
        let approved = tasks.filter {
            !excluded.contains($0.id) && !$0.title.trimmingCharacters(in: .whitespaces).isEmpty
        }
        for (index, proposed) in approved.enumerated() {
            modelContext.insert(FocusTask(from: proposed, sortOrder: base + index))
        }
        for thought in result.journalEntries {
            modelContext.insert(JournalEntry(text: thought.text, type: thought.type))
        }
        try? modelContext.save()
        onSaved(approved.count, result.journalEntries.count)
    }
}

// MARK: - Task Row

private struct ReviewTaskRow: View {
    @Binding var task: ProposedTask
    let isIncluded: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: isIncluded ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isIncluded ? AppColors.accent : AppColors.textSecondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isIncluded ? "Exclude task" : "Include task")

            TextField("Task title", text: $task.title, axis: .vertical)
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textPrimary)
                .strikethrough(!isIncluded)
                .disabled(!isIncluded)

            Text("\(task.estimatedMinutes)m")
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
                .monospacedDigit()
        }
        .padding(16)
        .background(AppColors.background)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppColors.divider, lineWidth: 1))
        .opacity(isIncluded ? 1 : 0.5)
    }
}

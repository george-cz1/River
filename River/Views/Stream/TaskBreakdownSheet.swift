import SwiftUI
import SwiftData

/// Offers to break a large multi-step task into concrete, Pomodoro-sized steps.
/// Shows the first few steps with approve/defer controls; approved steps become `FocusTask`s
/// sequenced right after the parent.
struct TaskBreakdownSheet: View {
    let task: FocusTask

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]

    private enum Phase {
        case prompt
        case loading
        case review([ProposedTask])
        case failed(String)
    }

    private static let visibleStepCount = 3

    @State private var phase: Phase = .prompt
    /// IDs of proposed steps the user has deferred (not added to the queue).
    @State private var deferredIDs: Set<UUID> = []
    @State private var markParentDone = true

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 20) {
                header
                switch phase {
                case .prompt: promptView
                case .loading: loadingView
                case .review(let steps): reviewView(steps)
                case .failed(let message): failedView(message)
                }
                Spacer(minLength: 0)
            }
            .padding(24)
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Sections

    private var header: some View {
        Text(task.title)
            .font(AppFonts.display(size: 22))
            .foregroundStyle(AppColors.textPrimary)
            .lineLimit(3)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var promptView: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("This is a big one. Want me to break it down?")
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textSecondary)

            VStack(spacing: 12) {
                Button {
                    Task { await loadBreakdown() }
                } label: {
                    Text("Yes, break it down")
                        .font(AppFonts.headline)
                        .foregroundStyle(AppColors.accentForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AppColors.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                Button {
                    task.isMultiStep = false
                    dismiss()
                } label: {
                    Text("No, I'll work on it as-is")
                        .font(AppFonts.headline)
                        .foregroundStyle(AppColors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
            }
        }
    }

    private var loadingView: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text("Finding a way in...")
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }

    private func failedView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(message)
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textSecondary)
            Button("Try again") { Task { await loadBreakdown() } }
                .font(AppFonts.headline)
                .foregroundStyle(AppColors.accent)
            Button("Close") { dismiss() }
                .font(AppFonts.headline)
                .foregroundStyle(AppColors.textSecondary)
        }
    }

    private func reviewView(_ steps: [ProposedTask]) -> some View {
        let visible = Array(steps.prefix(Self.visibleStepCount))
        let later = Array(steps.dropFirst(Self.visibleStepCount))
        let approved = visible.filter { !deferredIDs.contains($0.id) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Start with these")
                    .font(AppFonts.headline)
                    .foregroundStyle(AppColors.textPrimary)

                ForEach(visible) { step in
                    stepRow(step)
                }

                if !later.isEmpty {
                    Text("Saved for later (\(later.count))")
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .padding(.top, 8)
                    ForEach(later) { step in
                        Text(step.title)
                            .font(AppFonts.caption)
                            .foregroundStyle(AppColors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Toggle("Mark the original as done", isOn: $markParentDone)
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textPrimary)
                    .tint(AppColors.accent)
                    .padding(.top, 8)

                Button {
                    commit(approved)
                } label: {
                    Text(approved.isEmpty ? "Add nothing" : "Add \(approved.count) \(approved.count == 1 ? "step" : "steps")")
                        .font(AppFonts.headline)
                        .foregroundStyle(AppColors.accentForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(approved.isEmpty ? AppColors.divider : AppColors.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(approved.isEmpty)
                .padding(.top, 8)
            }
        }
    }

    private func stepRow(_ step: ProposedTask) -> some View {
        let isDeferred = deferredIDs.contains(step.id)
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(step.title)
                    .font(AppFonts.body)
                    .foregroundStyle(isDeferred ? AppColors.textSecondary : AppColors.textPrimary)
                    .strikethrough(isDeferred)
                Text("\(step.estimatedMinutes) min")
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                if isDeferred { deferredIDs.remove(step.id) } else { deferredIDs.insert(step.id) }
            } label: {
                Text(isDeferred ? "Add" : "Defer")
                    .font(AppFonts.caption)
                    .foregroundStyle(isDeferred ? AppColors.accent : AppColors.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .overlay(Capsule().stroke(AppColors.divider, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(AppColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppColors.divider, lineWidth: 1))
    }

    // MARK: - Actions

    private func loadBreakdown() async {
        phase = .loading
        let context = PlanningContext.current(openTaskCount: openTasks.count)
        do {
            let steps = try await AIPlanningService.shared.breakdownTask(title: task.title, context: context)
            guard !steps.isEmpty else {
                phase = .failed(AIPlanningService.PlanningError.invalidResponse.localizedDescription)
                return
            }
            phase = .review(steps)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func commit(_ approved: [ProposedTask]) {
        guard !approved.isEmpty else { return }
        let parentOrder = task.sortOrder
        // Make room directly after the parent so the steps queue up right behind it.
        let allTasks = (try? modelContext.fetch(FetchDescriptor<FocusTask>())) ?? []
        for other in allTasks where other.sortOrder > parentOrder && other.id != task.id {
            other.sortOrder += approved.count
        }
        for (index, step) in approved.enumerated() {
            var proposed = step
            proposed.isMultiStep = false
            modelContext.insert(FocusTask(from: proposed, sortOrder: parentOrder + 1 + index))
        }
        task.isMultiStep = false
        if markParentDone { task.isCompleted = true }
        dismiss()
    }
}

import SwiftUI

struct FocusView: View {
    @State private var timerService = FocusTimerService.shared
    @State private var previousCompletedCount = 0
    @State private var showQuickDump = false
    @State private var showTaskQueue = false

    var onClose: () -> Void = {}

    var body: some View {
        Group {
            if timerService.isFocusing {
                activeTimerView
            } else {
                noFocusState
            }
        }
        .sheet(isPresented: $showQuickDump) {
            QuickDumpSheet()
        }
        .sheet(isPresented: $showTaskQueue) {
            NavigationStack {
                TaskQueueContent(onTaskFocused: { showTaskQueue = false })
                    .navigationTitle("Tasks")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { showTaskQueue = false }
                        }
                    }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            timerService.handleAppForeground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            timerService.handleAppBackground()
        }
    }

    // MARK: - Active Timer

    private var activeTimerView: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 12) {
                Text(timerService.formattedTime)
                    .font(.system(size: 62, weight: .thin)).monospacedDigit()
                    .foregroundStyle(AppColors.textPrimary)

                if let title = timerService.focusedTaskTitle {
                    Text(title)
                        .font(AppFonts.body)
                        .foregroundStyle(AppColors.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }

                Text(timerService.timerPhase.displayName)
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }

            Spacer()

            HStack(spacing: 24) {
                actionCircle(icon: timerService.isTimerRunning ? "pause.fill" : "play.fill", filled: true) {
                    timerService.toggleTimer()
                }
                .accessibilityLabel(timerService.isTimerRunning ? "Pause" : "Resume")
                actionCircle(icon: "forward.fill", filled: false) {
                    timerService.skipPhase()
                }
                .accessibilityLabel("Skip phase")
                actionCircle(icon: "brain.head.profile", filled: false) {
                    showQuickDump = true
                }
                .accessibilityLabel("Quick dump")
            }

            Button("End Focus") {
                timerService.endFocus()
            }
            .font(AppFonts.caption)
            .foregroundStyle(AppColors.textSecondary)
            .accessibilityLabel("End focus session")
            .padding(.top, 24)
            .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColors.background)
        .onChange(of: timerService.completedPomodoros) { oldValue, newValue in
            if newValue > previousCompletedCount && newValue > 0 {
                let generator = UINotificationFeedbackGenerator()
                generator.notificationOccurred(.success)
            }
            previousCompletedCount = newValue
        }
    }

    private func actionCircle(icon: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(filled ? AppColors.accent : AppColors.surface)
                .frame(width: 48, height: 48)
                .overlay {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(filled ? AppColors.accentForeground : AppColors.textSecondary)
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - No Focus State

    private var noFocusState: some View {
        VStack(spacing: 24) {
            EmptyStateView(
                icon: "scope",
                title: "No active focus session",
                subtitle: "Pick a task from your queue to begin",
                iconSize: 56
            )
            HStack(spacing: 12) {
                Button { showTaskQueue = true } label: {
                    Label("Tasks", systemImage: "list.bullet")
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(AppColors.surface)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button { onClose() } label: {
                    Label("Back", systemImage: "chevron.left")
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(AppColors.surface)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColors.background)
    }
}

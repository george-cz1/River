import SwiftUI
import SwiftData

struct IdleView: View {
    @Binding var surfaceState: StreamView.SurfaceState

    @Environment(PurchaseManager.self) private var purchaseManager
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]

    private var timerService = FocusTimerService.shared

    @State private var isTyping = false
    @State private var typedText = ""
    @State private var showUpgrade = false
    @State private var showManualAdd = false
    @FocusState private var textFocused: Bool

    let onSubmitText: (String) -> Void
    let onOpenSettings: () -> Void

    init(
        surfaceState: Binding<StreamView.SurfaceState>,
        onSubmitText: @escaping (String) -> Void = { _ in },
        onOpenSettings: @escaping () -> Void = {}
    ) {
        _surfaceState = surfaceState
        self.onSubmitText = onSubmitText
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        ZStack {
            AppColors.background.ignoresSafeArea()

            VStack(spacing: 0) {
                topArea
                Spacer()
                centerContent
                Spacer()
                bottomPill
            }
            .padding(.horizontal, 24)
        }
        .sheet(isPresented: $showUpgrade) {
            ProUpgradeView()
        }
        .alert("Add a task", isPresented: $showManualAdd) {
            TextField("Task", text: $typedText)
            Button("Add") { addTask(from: typedText) }
            Button("Cancel", role: .cancel) { typedText = "" }
        }
    }

    // MARK: - Top

    private var topArea: some View {
        HStack {
            if PlanningNotificationService.shared.isEnabled && purchaseManager.isPro {
                Button { surfaceState = .planning } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sunrise.fill")
                        Text("Plan my day")
                    }
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.accent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(AppColors.surface)
                    .clipShape(Capsule())
                }
            }
            Spacer()
            Button { onOpenSettings() } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AppColors.textMuted)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
        }
        .overlay {
            if timerService.isFocusing {
                Button { surfaceState = .focus } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "timer")
                        Text("Return to focus")
                    }
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.accent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(AppColors.surface)
                    .clipShape(Capsule())
                }
            }
        }
    }

    // MARK: - Center

    private var centerContent: some View {
        VStack(spacing: 8) {
            Text("What's on your mind?")
                .font(AppFonts.display(size: 28))
                .foregroundStyle(AppColors.textPrimary)
                .multilineTextAlignment(.center)

            Text("tap to talk, or type")
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)

            WaveformView(state: .idle)
                .padding(.horizontal, -24)
                .padding(.vertical, 12)

            micButton
                .padding(.top, 8)

            if isTyping {
                typeField
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .padding(.top, 16)
            }
        }
    }

    private var micButton: some View {
        Button {
            if purchaseManager.isPro {
                surfaceState = .recording
            } else {
                showUpgrade = true
            }
        } label: {
            Circle()
                .fill(AppColors.accent)
                .frame(width: 56, height: 56)
                .overlay {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(AppColors.accentForeground)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start recording")
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5)
                .onEnded { _ in
                    if purchaseManager.isPro {
                        surfaceState = .unblocking
                    } else {
                        showUpgrade = true
                    }
                }
        )
    }

    // MARK: - Bottom

    private var bottomPill: some View {
        Group {
            if !isTyping {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { isTyping = true }
                    textFocused = true
                } label: {
                    HStack {
                        Text("Type a thought...")
                            .font(AppFonts.body)
                            .foregroundStyle(AppColors.textSecondary)
                        Spacer()
                    }
                    .padding(16)
                    .background(AppColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 8)
    }

    private var typeField: some View {
        HStack(spacing: 12) {
            TextField("Type a thought", text: $typedText, axis: .vertical)
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textPrimary)
                .focused($textFocused)
                .submitLabel(.done)
                .onSubmit { addTask(from: typedText) }
                .lineLimit(1...4)

            Button { addTask(from: typedText) } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(typedText.trimmingCharacters(in: .whitespaces).isEmpty
                                     ? AppColors.divider : AppColors.accent)
            }
            .disabled(typedText.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(16)
        .background(AppColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }

    // MARK: - Actions

    private func addTask(from text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        typedText = ""
        guard !trimmed.isEmpty else { return }
        if purchaseManager.isPro {
            textFocused = false
            withAnimation(.easeInOut(duration: 0.25)) { isTyping = false }
            onSubmitText(trimmed)
            return
        }
        let task = FocusTask(title: trimmed, sortOrder: openTasks.count)
        modelContext.insert(task)
        textFocused = false
        withAnimation(.easeInOut(duration: 0.25)) { isTyping = false }
    }
}

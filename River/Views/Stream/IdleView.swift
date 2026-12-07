import SwiftUI
import SwiftData

/// The calm front door: a single large mic button, a prompt, and quiet navigation.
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

    /// Called with typed text for AI classification (Pro users).
    let onSubmitText: (String) -> Void
    /// Called when the settings gear is tapped. StreamView presents SettingsView as a sheet.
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
                topBar
                Spacer()
                centerStack
                Spacer()
                bottomBar
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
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

    private var topBar: some View {
        VStack(spacing: 12) {
            HStack {
                Spacer()
                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(AppColors.textSecondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Settings")
            }

            if timerService.isFocusing {
                Button {
                    surfaceState = .focus
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "timer")
                        Text("Return to focus")
                    }
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.sage)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(AppColors.sageSoft)
                    .clipShape(Capsule())
                }
            }
        }
    }

    // MARK: - Center

    private var centerStack: some View {
        VStack(spacing: 40) {
            Text("What's on your mind?")
                .font(AppFonts.timerDisplay(size: 36))
                .foregroundStyle(AppColors.textPrimary)
                .multilineTextAlignment(.center)

            micButton

            if isTyping {
                typeField
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                VStack(spacing: 16) {
                    Button("Type instead") {
                        withAnimation(.easeInOut(duration: 0.25)) { isTyping = true }
                        textFocused = true
                    }
                    if purchaseManager.isPro {
                        Button("Help me think") {
                            // Unblock mode: deferred to a later task.
                        }
                    }
                }
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textSecondary)
                .buttonStyle(.plain)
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
            ZStack {
                Circle()
                    .fill(AppColors.sageSoft)
                    .frame(width: 168, height: 168)
                Circle()
                    .fill(AppColors.sage)
                    .frame(width: 120, height: 120)
                    .shadow(color: AppColors.sage.opacity(0.3), radius: 24, y: 8)
                Image(systemName: "mic.fill")
                    .font(.system(size: 40, weight: .regular))
                    .foregroundStyle(AppColors.surface)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start recording")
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

            Button {
                addTask(from: typedText)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(typedText.trimmingCharacters(in: .whitespaces).isEmpty
                                     ? AppColors.border : AppColors.sage)
            }
            .disabled(typedText.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(16)
        .background(AppColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }

    // MARK: - Bottom

    private var bottomBar: some View {
        HStack {
            Button {
                surfaceState = .journal
            } label: {
                Image(systemName: "book")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(AppColors.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Journal")

            Spacer()

            if !purchaseManager.isPro {
                Button {
                    showManualAdd = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(AppColors.sage)
                        .frame(width: 44, height: 44)
                        .background(AppColors.sageSoft)
                        .clipShape(Circle())
                }
                .accessibilityLabel("Add task")
                Spacer()
            }

            Button {
                surfaceState = .focus
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "list.bullet")
                    if !openTasks.isEmpty {
                        Text("\(openTasks.count)")
                            .font(AppFonts.caption)
                    }
                }
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(AppColors.textSecondary)
                .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Focus queue, \(openTasks.count) tasks")
        }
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

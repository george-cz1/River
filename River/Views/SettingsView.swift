import SwiftUI

struct SettingsView: View {
    @AppStorage(UserDefaultsKeys.workDuration) private var workDuration: Int = TimerDefaults.workDuration
    @AppStorage(UserDefaultsKeys.shortBreakDuration) private var shortBreakDuration: Int = TimerDefaults.shortBreakDuration
    @AppStorage(UserDefaultsKeys.longBreakDuration) private var longBreakDuration: Int = TimerDefaults.longBreakDuration
    @AppStorage(UserDefaultsKeys.pomodorosBeforeLongBreak) private var pomodorosBeforeLongBreak: Int = TimerDefaults.pomodorosBeforeLongBreak

    @Environment(PurchaseManager.self) private var purchaseManager
    @State private var showTour = false
    @State private var showingProUpgrade = false
    @Environment(\.dismiss) private var dismiss
    @State private var planning = PlanningNotificationService.shared
    @State private var reminderEnabled = PlanningNotificationService.shared.isEnabled
    @State private var reminderTime = Calendar.current.date(
        bySettingHour: PlanningNotificationService.shared.scheduledHour,
        minute: PlanningNotificationService.shared.scheduledMinute, second: 0, of: Date()
    ) ?? Date()
    @State private var updatingReminder = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("How River works") { showTour = true }
                }
                #if DEBUG
                Section("Developer") {
                    NavigationLink("Conversation history") { ConversationHistoryView() }
                }
                #endif
                Section("Planning") {
                    NavigationLink("What River remembers") { PlanningMemoryView() }
                    SmartReminderControl()
                    proControl("Daily reminder") {
                        Toggle("Daily reminder", isOn: $reminderEnabled)
                            .onChange(of: reminderEnabled) { _, _ in updateReminder() }
                            .disabled(updatingReminder)
                        if reminderEnabled {
                            DatePicker("Remind me at", selection: $reminderTime, displayedComponents: .hourAndMinute)
                                .onChange(of: reminderTime) { _, _ in updateReminder() }
                            if !planning.isAuthorized && !updatingReminder {
                                Button("Allow notifications in Settings") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                                }
                                .font(.subheadline)
                            }
                        }
                    }
                }
                Section("Focus") {
                    proControl("Focus timer", value: "\(workDuration / 60) min") {
                        NavigationLink {
                            timerSettings
                        } label: {
                            LabeledContent("Focus timer", value: "\(workDuration / 60) min")
                        }
                    }
                    proControl("Sounds & haptics") {
                        NavigationLink("Sounds & haptics") { SoundSettingsView() }
                    }
                    proControl("App blocking") {
                        NavigationLink("App blocking") { AppBlockingSettingsView() }
                    }
                }
                Section("Activity") {
                    proControl("Session history") {
                        NavigationLink("Session history") { HistoryView() }
                    }
                    NavigationLink("Deleted tasks") { DeletedTasksView() }
                }
                Section { RiverAccessSettings() }
                Section("Account") {
                    if purchaseManager.isPro {
                        LabeledContent(purchaseManager.isSync ? "River Sync" : "River Pro", value: accessStatus)
                    } else {
                        Button("Explore River Pro") { showingProUpgrade = true }
                        Button("Restore purchases") { Task { await purchaseManager.restorePurchases() } }
                            .disabled(purchaseManager.isLoading)
                        if let error = purchaseManager.error {
                            Text(error).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .riverSettingsList()
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showTour) {
                FirstVisit(replay: true) { showTour = false }
            }
            .sheet(isPresented: $showingProUpgrade) { ProUpgradeView() }
            .task(id: scenePhase) {
                if scenePhase == .active { await planning.checkAuthorization() }
            }
        }
        .tint(AppColors.accent)
    }

    @ViewBuilder private func proControl<Content: View>(
        _ title: String, value: String? = nil, @ViewBuilder content: () -> Content
    ) -> some View {
        if purchaseManager.isPro {
            content()
        } else {
            Button { showingProUpgrade = true } label: {
                HStack {
                    Text(title)
                    Spacer()
                    if let value { Text(value).foregroundStyle(.secondary) }
                    Text("Pro").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var accessStatus: String {
        #if DEBUG
        if purchaseManager.debugTier != .none { return "Debug" }
        #endif
        return "Active"
    }

    private var timerSettings: some View {
        List {
            Section("Duration") {
                DurationRow(label: "Focus", value: $workDuration, range: 1...60, presets: [15, 25, 45, 50])
                DurationRow(label: "Short break", value: $shortBreakDuration, range: 1...30, presets: [5, 10, 15])
                DurationRow(label: "Long break", value: $longBreakDuration, range: 5...60, presets: [15, 20, 30, 45])
            }
            Section("Rhythm") {
                Picker("Long break after", selection: $pomodorosBeforeLongBreak) {
                    ForEach(1...10, id: \.self) { count in
                        Text(count == 1 ? "1 session" : "\(count) sessions").tag(count)
                    }
                }
            }
        }
        .riverSettingsList()
        .navigationTitle("Focus timer")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func updateReminder() {
        guard reminderEnabled else { planning.disable(); return }
        guard !updatingReminder else { return }
        updatingReminder = true
        Task {
            defer { updatingReminder = false }
            repeat {
                let time = reminderTime
                let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                await planning.enable(hour: parts.hour ?? 8, minute: parts.minute ?? 0)
                if time == reminderTime { break }
            } while reminderEnabled
        }
    }
}

private struct DurationRow: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let presets: [Int]
    @State private var showingPicker = false

    var body: some View {
        Button { showingPicker = true } label: {
            LabeledContent(label, value: "\(value / 60) min")
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingPicker) {
            DurationPickerSheet(label: label, value: $value, range: range, presets: presets)
        }
    }
}

extension View {
    func riverSettingsList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 56)
            .environment(\.defaultMinListHeaderHeight, 48)
            .listRowSeparatorTint(AppColors.divider)
            .textCase(nil)
            .background(AppColors.background)
            .tint(AppColors.accent)
    }
}

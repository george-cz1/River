import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var open: [FocusTask]
    @State private var reminders = TaskReminders.shared
    @SceneStorage("flow.current") private var selection = ""
    @State private var conversation = StreamConversation()
    @State private var selectedTab: AppTab = .stream
    @State private var thoughtPath = [ThoughtRoute]()
    @State private var busyComposer = false

    enum AppTab: String, CaseIterable {
        case stream, journal, flow

        var label: String {
            switch self {
            case .stream: "Stream"
            case .journal: "Thoughts"
            case .flow: "Flow"
            }
        }

        var icon: String {
            switch self {
            case .stream: "waveform"
            case .journal: "book"
            case .flow: "list.bullet"
            }
        }
    }

    @AppStorage("river.firstVisit.complete") private var visited = false
    @State private var firstVisit: Bool?
    @AppStorage(Personalization.key) private var memoryChoice = ""

    var body: some View {
        Group {
            if firstVisit == true {
                FirstVisit(replay: false) {
                    visited = true
                    conversation.showFirstCue = true
                    firstVisit = false
                }
            } else if firstVisit == false || visited {
                if memoryChoice.isEmpty {
                    PersonalizationIntro()
                } else {
                    tabs
                }
            } else {
                Color.clear.onAppear {
                    guard firstVisit == nil else { return }
                    firstVisit = isNew
                    if firstVisit == false { visited = true }
                }
            }
        }
        #if DEBUG
        .task {
            // Explicit developer launches only. No conversation content in the setup check.
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-RiverRecordConversations") {
                ConversationHistory.shared.setEnabled(true)
            }
            guard args.contains("-RiverCheckSetup") else { return }
            await reminders.refresh()
            let permission: String
            switch reminders.authorization {
            case .authorized: permission = "authorized"
            case .denied: permission = "denied"
            case .notDetermined: permission = "undecided"
            case .provisional: permission = "provisional"
            default: permission = "other"
            }
            let flags = [
                "notifications": permission, "alerts": String(reminders.allowed),
                "smartReminders": String(SmartReminderPolicy.consent != nil),
                "welcome": String(firstVisit == true), "empty": String(isNew),
                "localTest": String(CloudSettingsManager.localTest),
                "logging": String(ConversationHistory.shared.enabled),
                "accessConfigured": String(RiverAccess.read() != nil)
            ]
            let url = URL.cachesDirectory.appendingPathComponent("RiverSetupCheck.json")
            try? JSONEncoder().encode(flags).write(to: url, options: [.atomic, .completeFileProtection])
        }
        #endif
        .onChange(of: reminders.opened, initial: true) { _, id in
            if id != nil { firstVisit = false; visited = true }
        }
    }

    // Never put a tour ahead of existing work or recovery. Fetch at most one row.
    private var isNew: Bool {
        func empty<T: PersistentModel>(_ type: T.Type) -> Bool {
            var request = FetchDescriptor<T>()
            request.fetchLimit = 1
            return (try? context.fetch(request).isEmpty) == true
        }
        let pending = URL.applicationSupportDirectory.appending(path: "PendingStream")
        return reminders.opened == nil && !FocusTimerService.shared.isFocusing
            && UserDefaults.standard.string(forKey: LearningConsent.nameKey) == nil
            && UserDefaults.standard.string(forKey: LearningConsent.key) == nil
            && AppGroup.userDefaults?.array(forKey: PendingThoughtStore.key)?.isEmpty != false
            && !FileManager.default.fileExists(atPath: pending.path)
            && empty(FocusTask.self) && empty(JournalEntry.self) && empty(CaptureImport.self)
            && empty(DeletedTask.self) && empty(SessionRecord.self)
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            Group {
                switch selectedTab {
                case .stream:
                    StreamView(conversation: conversation) {
                        selection = ""
                        selectedTab = .flow
                    }
                case .journal:
                    JournalStreamView(path: $thoughtPath, resume: { entry in
                        if let entry {
                            guard conversation.thought.isEmpty, conversation.heldAudio == nil else {
                                busyComposer = true
                                return
                            }
                            conversation.opening = nil
                            conversation.showFirstCue = false
                            conversation.surface = .continuing(entry.id)
                        }
                        selectedTab = .stream
                    }, openTask: { task in
                        selection = task.uuidString
                        selectedTab = .flow
                    })
                case .flow:
                    FlowTabView(selection: $selection) { source in
                        thoughtPath = [.detail(source)]
                        selectedTab = .journal
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            tabBar
        }
        .background { ScheduleRefresh(tasks: open) }
        #if DEBUG
        .task(id: phase) {
            guard phase == .active else { return }
            ConversationHistory.shared.reload()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                ConversationHistory.shared.prune()
            }
        }
        #endif
        .task(id: open.map { TaskReminders.revision($0) + $0.id.uuidString }) { await reminders.reconcile(in: context) }
        .onChange(of: phase) { _, phase in
            if phase == .active { Task { await reminders.reconcile(in: context) } }
        }
        .onChange(of: reminders.opened, initial: true) { _, id in
            guard let id else { return }
            reminders.opened = nil
            if open.contains(where: { $0.id == id }) {
                selection = id.uuidString
                selectedTab = .flow
            }
        }
        .alert("There’s an unfinished message in Stream.", isPresented: $busyComposer) {
            Button("Return to Stream") { selectedTab = .stream }
            Button("Cancel", role: .cancel) {}
        }
        .alert("The old reminder may still go off.",
               isPresented: $reminders.removalWarning) { Button("OK") {} }
    }

    private var tabBar: some View {
        HStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if tab == .journal && selectedTab == .journal { thoughtPath = [] }
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: .regular))
                        Text(tab.label)
                            .font(AppFonts.caption)
                    }
                    .foregroundStyle(selectedTab == tab ? AppColors.accent : .secondary)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(AppColors.background.ignoresSafeArea(edges: .bottom))
    }
}

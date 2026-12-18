import SwiftUI
import SwiftData

struct FlowTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: [SortDescriptor(\FocusTask.sortOrder), SortDescriptor(\FocusTask.createdAt)])
    private var tasks: [FocusTask]
    @Binding var selection: String
    let openThought: (UUID) -> Void
    @State private var timer = FocusTimerService.shared
    @State private var editingReminder: UUID?
    @State private var finishedID: UUID?
    @State private var sheet: Sheet?
    @State private var showingProjects = false
    @State private var projectID: UUID?
    @State private var newTitle = ""
    @State private var laterExpanded = false
    @State private var completedExpanded = false
    @State private var saveFailed = false

    private enum Sheet: Identifiable {
        case queue, add, settings, upgrade, breakdown(FocusTask)
        var id: String {
            switch self {
            case .queue: "queue"
            case .add: "add"
            case .settings: "settings"
            case .upgrade: "upgrade"
            case .breakdown(let task): task.id.uuidString
            }
        }
    }

    @State private var dayStore = DayPlanStore.shared
    @State private var today = Date()
    @State private var browsingDay: Date?
    @State private var showUnscheduled = StreamCaptures.shared.guidedDump?.reviewing == true
    @AppStorage(FlowSchedule.key) private var savedSchedule = Data()
    @AppStorage(ScheduleWindow.key) private var hours = Data()
    private var schedule: FlowSchedule? {
        FlowSchedule.read(savedSchedule, hours: hours, now: today)
    }
    private var nextBlock: WeekSchedule.Block? {
        schedule?.remaining(tasks: tasks, now: today).nextReady
    }
    private func timeLabel(_ block: WeekSchedule.Block) -> String {
        let day = Calendar.current.isDate(block.start, inSameDayAs: today)
            ? "Today" : block.start.formatted(.dateTime.weekday(.abbreviated).month().day())
        let prefix = block.start <= today ? "Now" : day
        return prefix + " · " + block.start.formatted(date: .omitted, time: .shortened) +
            " – " + block.end.formatted(date: .omitted, time: .shortened)
    }
    private var plannedIDs: [UUID] { dayStore.order(for: tasks, now: today) }
    private var open: [FocusTask] {
        let active = tasks.filter { !$0.isCompleted }
        let order = Dictionary(uniqueKeysWithValues: plannedIDs.enumerated().map { ($0.element, $0.offset) })
        guard !order.isEmpty else { return active }
        return active.sorted { (order[$0.id] ?? Int.max) < (order[$1.id] ?? Int.max) }
    }
    private var current: FocusTask? {
        let selected = open.first { $0.id.uuidString == selection }
        if let id = timer.state?.focusTaskID { return open.first { $0.id == id } }
        if let title = timer.focusedTaskTitle {
            return selected?.title == title ? selected : open.first { $0.title == title }
        }
        let ready = FocusTask.actionable(open)
        if let chosen = ready.first(where: { $0.id.uuidString == selection }) { return chosen }
        guard schedule != nil else { return ready.first }
        guard let block = nextBlock else { return nil }
        return ready.first { $0.id == block.id }
    }

    private var finished: FocusTask? {
        tasks.first { $0.id == finishedID && $0.isCompleted }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !timer.isFocusing {
                    Picker("Flow view", selection: $showingProjects) {
                        Text("Today & Week").tag(false)
                        Text("Projects").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20).padding(.vertical, 8)
                }
                if showingProjects && !timer.isFocusing {
                    projects
                } else {
                    dailyFlow
                }
            }
            .background(AppColors.background)
            .navigationDestination(item: $projectID) { id in
                projectDetail(id)
            }
            .navigationTitle("Flow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "ellipsis") { sheet = .settings }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add task", systemImage: "plus", action: add)
                }
            }
        }
        .tint(AppColors.accent)
        .sheet(item: $sheet) { item in
            switch item {
            case .settings: SettingsView()
            case .upgrade: ProUpgradeView()
            case .queue: queue
            case .breakdown(let task):
                TaskBreakdownSheet(task: task) { first in select(first) }
            case .add:
                AddTaskView(title: $newTitle) {
                    let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty else { return }
                    let task = FocusTask(title: title, sortOrder: (tasks.map(\.sortOrder).max() ?? 0) + 1)
                    context.insert(task)
                    if persist(), !timer.isFocusing { select(task) }
                }
            }
        }
        .alert("Couldn’t save the change. Please try again.", isPresented: $saveFailed) {}
        .task(id: scenePhase == .active && !savedSchedule.isEmpty) {
            guard scenePhase == .active, !savedSchedule.isEmpty else { return }
            while !Task.isCancelled {
                today = .now
                let seconds = 60 - today.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { today = .now; dayStore.expire(); timer.handleAppForeground() }
            if phase == .background { timer.handleAppBackground() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            today = .now
            dayStore.expire()
        }
        .onChange(of: selection) { _, _ in
            showingProjects = false
            projectID = nil
            editingReminder = nil
            finishedID = nil
            sheet = nil
        }
        .onChange(of: timer.isFocusing) { _, active in
            if active { finishedID = nil }
            else if schedule != nil && finishedID == nil { selection = "" }
        }
    }

    @ViewBuilder private var dailyFlow: some View {
        ScrollView {
            VStack(spacing: 18) {
                if !timer.isFocusing {
                    weekOverview
                    Divider()
                }
                if timer.isFocusing {
                    activeSession
                } else if let finished {
                    completion(finished)
                } else if let current {
                    suggestion(current)
                } else if schedule != nil && !open.isEmpty {
                    heading("Nothing else is ready.")
                    Text("Check Still open or review your plan.").foregroundStyle(.secondary)
                } else if !open.isEmpty {
                    heading("Waiting on a few things.")
                    Text("Open All tasks to see what’s holding them up.").foregroundStyle(.secondary)
                } else {
                    heading("Nothing waiting.")
                    primary("Add a task", action: add)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: finishedID)
        }
        .defaultScrollAnchor(timer.isFocusing ? .center : .top)
        .scrollBounceBehavior(.basedOnSize)

        HStack(spacing: 32) {
            NavigationLink { PlanAheadView(selection: $selection) } label: {
                Label("Plan ahead", systemImage: "calendar").frame(minHeight: 48)
            }
            Button { sheet = .queue } label: {
                Label("All tasks", systemImage: "list.bullet").frame(minHeight: 48)
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .padding(.bottom, 12)
    }

    @ViewBuilder private var weekOverview: some View {
        let plan = schedule?.remaining(tasks: open, now: today) ?? WeekSchedule()
        let week = DraftWeek(plan, now: today, selection: browsingDay)
        let blocks = week.blocks(on: week.selected)
        let scheduled = Set(plan.blocks.map(\.id))
        let parents = Set(open.filter(\.isProjectStep).compactMap(\.projectID))
        let unscheduled = open.filter {
            !scheduled.contains($0.id) && !parents.contains($0.id) && $0.excludedFromPlanning != true
        }
        // A single unscheduled suggestion already shows its status with the focus action.
        let showingOnlyItem = schedule == nil && finished == nil && unscheduled.count == 1
            && unscheduled.first?.id == current?.id
        VStack(alignment: .leading, spacing: 12) {
            WeekStrip(week: week, selection: $browsingDay)
            if schedule != nil {
                let date = week.selected.formatted(.dateTime.weekday(.wide).month().day())
                if blocks.isEmpty {
                    Text("Nothing scheduled for " + date + ".").foregroundStyle(.secondary)
                } else if week.selected == week.today {
                    DisclosureGroup("Today · " + FocusTask.effortLabel(week.minutes(on: week.selected))) {
                        agenda(blocks)
                    }
                } else {
                    Text(date).font(.headline).accessibilityAddTraits(.isHeader)
                    agenda(blocks)
                }
            } else {
                let free = ScheduleWindow.read(hours).contains { !$0.busy }
                if week.selected != week.today {
                    Text("Nothing scheduled for " + week.selected.formatted(.dateTime.weekday(.wide).month().day()) + ".")
                        .foregroundStyle(.secondary)
                }
                NavigationLink {
                    PlanAheadView(selection: $selection)
                } label: {
                    Label(free ? "Review my draft week" : "Add available hours", systemImage: "calendar.badge.plus")
                        .frame(minHeight: 44)
                }
            }
            if !unscheduled.isEmpty && !showingOnlyItem {
                DisclosureGroup("Still open (\(unscheduled.count))", isExpanded: $showUnscheduled) {
                    ForEach(unscheduled) { task in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title)
                            if let timing = task.timingContext { Text(timing).foregroundStyle(.secondary) }
                            Text(plan.gaps.first(where: { $0.id == task.id })?.reason
                                 ?? task.waitingFor.map { "Waiting for " + $0 } ?? "Needs a time")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                    }
                }
            }
        }
        .font(.subheadline)
        .multilineTextAlignment(.leading)
    }

    private func agenda(_ blocks: [WeekSchedule.Block]) -> some View {
        ForEach(blocks) { block in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(block.start, style: .time).monospacedDigit().foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(block.title)
                    if block.conditional, let task = open.first(where: { $0.id == block.id }) {
                        Text(task.blockedReason(in: open) ?? "Finish earlier steps first").foregroundStyle(.secondary)
                    }
                    if let old = block.movedFrom {
                        Text("Moved from " + old.formatted(date: .abbreviated, time: .shortened))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 5)
            .accessibilityElement(children: .combine)
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(AppFonts.prompt)
            .foregroundStyle(AppColors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.medium))
                .padding(.horizontal, 26)
                .frame(minHeight: 50)
                .foregroundStyle(AppColors.accentForeground)
                .background(AppColors.accent, in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
    }

    @ViewBuilder private func suggestion(_ task: FocusTask) -> some View {
        if browsingDay != nil {
            Text("Next in Flow").font(.headline)
        }
        if let source = task.sourceThoughtID {
            Button { openThought(source) } label: {
                Label {
                    TaskSubject(source: source, fallback: "Original thought")
                } icon: { Image(systemName: "book") }
            }
                .font(.footnote).foregroundStyle(.secondary).frame(minHeight: 44)
        }
        if task.isProjectStep, let goal = tasks.first(where: { $0.id == task.projectID && !$0.isCompleted && $0.isProjectGoal }) {
            Button { projectID = goal.id } label: {
                Label(goal.projectSummary, systemImage: "folder").font(.subheadline)
            }
        }
        let block = nextBlock
        let scheduled = block?.id == task.id
        if let block, scheduled {
            Text((block.movedFrom == nil ? "" : "Moved · ") + timeLabel(block))
                .font(.subheadline).foregroundStyle(.secondary)
        } else if schedule != nil {
            Button("Back to plan") { selection = "" }.frame(minHeight: 44)
        } else if plannedIDs.contains(task.id) {
            Text("Today’s plan").font(.footnote).foregroundStyle(.secondary)
        }
        if schedule == nil, let minutes = dayStore.slice(for: task, now: today) {
            Text("Start with \(minutes) min")
                .font(.subheadline).foregroundStyle(.secondary)
        } else {
            Menu {
                durationChoices(task)
            } label: {
                Text(scheduled && block?.adjusted == true
                     ? "Original estimate · " + FocusTask.effortLabel(task.estimatedMinutes)
                     : task.effortSummary ?? "Set time estimate")
                    .font(.subheadline).foregroundStyle(.secondary).frame(minHeight: 44)
            }
            .accessibilityLabel("Change time estimate for " + task.title)
            .accessibilityValue(task.effortSummary ?? "No estimate")
        }
        heading(task.title)
        if let phrase = task.timingContext {
            Text(phrase).font(.subheadline).foregroundStyle(.secondary)
        }
        if schedule == nil && task.excludedFromPlanning != true {
            Text("Needs a time").font(.subheadline).foregroundStyle(.secondary)
        }
        TaskReminderButton(task: task, editingID: $editingReminder)
            .id(task.id)
        primary(scheduled && (block?.start ?? today) > today ? "Start early" : "Start focus") {
            select(task)
            timer.startFocus(taskTitle: task.title, taskID: task.id)
            timer.startTimer()
        }
        Button("Mark done") { complete(task) }.frame(minHeight: 44)
        Button("Make it smaller") {
            sheet = purchases.isPro ? .breakdown(task) : .upgrade
        }
        .font(.subheadline).foregroundStyle(.secondary).frame(minHeight: 44)
    }

    @ViewBuilder private var activeSession: some View {
        Text(timer.focusedTaskTitle ?? "Focus").font(.headline)
        Text(timer.formattedTime)
            .font(.system(size: 62, weight: .thin)).monospacedDigit()
        Text(timer.timerPhase.displayName).font(.subheadline).foregroundStyle(.secondary)
        primary(timer.isTimerRunning ? "Pause" : timer.timerPhase == .idle ? "Start" : "Resume") {
            timer.toggleTimer()
        }
        if let current {
            Button("Mark done") { complete(current) }.frame(minHeight: 44)
        }
        Button("End focus") { timer.endFocus() }
            .font(.subheadline).foregroundStyle(.secondary).frame(minHeight: 44)
    }

    @ViewBuilder private func completion(_ task: FocusTask) -> some View {
        Image(systemName: "checkmark").font(.title2.weight(.light))
        heading("Done.")
        Text(task.title).foregroundStyle(.secondary)
        if !open.isEmpty {
            primary("What’s next?") { finishedID = nil }
        }
        Button("Undo") {
            task.setCompleted(false)
            if persist() { ScheduleLearning.forget(task.id); select(task) }
        }.frame(minHeight: 44)
    }

    private var queue: some View {
        NavigationStack {
            List {
                let focus = current
                if let focus {
                    let upcoming = !timer.isFocusing && nextBlock.map { $0.id == focus.id && $0.start > today } == true
                    Section(upcoming ? "Up next" : "Now") { row(focus) }
                }
                let others = open.filter { $0.id != focus?.id }
                let planned = Set(plannedIDs)
                let next = others.filter { planned.contains($0.id) }
                let unscheduled = others.filter { !planned.contains($0.id) }
                let roots = open.filter(\.isProjectGoal)
                let groups = Dictionary(grouping: unscheduled, by: \.projectID)
                let outstanding = Dictionary(grouping: open, by: \.projectID)
                let projects = roots.filter { groups[$0.id] != nil }
                let grouped = Set(projects.map(\.id))
                let later = unscheduled.filter { item in
                    guard let project = item.projectID else { return true }
                    return !grouped.contains(project)
                }
                ForEach(projects) { goal in
                    let members = groups[goal.id] ?? []
                    Section {
                        ForEach(members.filter(\.isProjectStep)) { row($0) }
                        if members.contains(where: { $0.id == goal.id }) { row(goal) }
                    } header: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(goal.projectSummary)
                            if let effort = FocusTask.totalEffort(outstanding[goal.id] ?? []) {
                                Text(effort).font(.footnote)
                            }
                        }.textCase(nil)
                    }
                }
                if !next.isEmpty {
                    Section("Today’s plan") { ForEach(next) { row($0) } }
                }
                if planned.isEmpty && !later.isEmpty {
                    Section("Next") { ForEach(later.prefix(2)) { row($0) } }
                }
                let remaining = later.dropFirst(planned.isEmpty ? 2 : 0)
                if !remaining.isEmpty {
                    DisclosureGroup("Later", isExpanded: $laterExpanded) {
                        ForEach(remaining) { row($0) }
                    }
                }
                let completed = tasks.filter(\.isCompleted)
                if !completed.isEmpty {
                    DisclosureGroup("Completed", isExpanded: $completedExpanded) {
                        ForEach(completed) { row($0) }
                    }
                }
                if tasks.isEmpty { Text("Nothing waiting.").foregroundStyle(.secondary) }
            }
            .listStyle(.plain)
            .navigationTitle("All tasks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Close") { sheet = nil } }
            }
            .alert("Couldn’t save the change. Please try again.", isPresented: $saveFailed) {}
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // A goal and its steps are the existing records. Scheduling never changes membership.
    @ViewBuilder private var projects: some View {
        let goals = tasks.filter(\.isProjectGoal)
        let grouped = Dictionary(grouping: tasks.filter(\.isProjectStep), by: \.projectID)
        if goals.isEmpty {
            ContentUnavailableView("No projects yet", systemImage: "folder",
                description: Text("When you break a task into steps, the goal and its steps appear here."))
        } else {
            List {
                ForEach([false, true], id: \.self) { done in
                    let matches = goals.filter { $0.isCompleted == done }
                    if !matches.isEmpty {
                        Section(done ? "Completed goals" : "Open goals") {
                            ForEach(matches) { goal in
                                let steps = grouped[goal.id] ?? []
                                Button { projectID = goal.id } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "folder").foregroundStyle(AppColors.accent)
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(goal.projectSummary).font(.headline)
                                            Text(progressLabel(steps)).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 6).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
    }

    private func progressLabel(_ steps: [FocusTask]) -> String {
        guard !steps.isEmpty else { return "No steps yet" }
        return "\(steps.filter(\.isCompleted).count) of \(steps.count) steps done"
    }

    @ViewBuilder private func projectDetail(_ id: UUID) -> some View {
        if let goal = tasks.first(where: { $0.id == id && $0.isProjectGoal }) {
            let steps = tasks.filter { $0.projectID == id && $0.isProjectStep }
            let blocks = schedule?.remaining(tasks: tasks, now: today).blocks ?? []
            let times = Dictionary(grouping: blocks, by: \.id)
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(goal.projectSummary).font(.title2.bold())
                        Text(progressLabel(steps)).foregroundStyle(.secondary)
                        if !steps.isEmpty {
                            ProgressView(value: Double(steps.filter(\.isCompleted).count), total: Double(steps.count))
                                .accessibilityHidden(true)
                        }
                    }.padding(.vertical, 6)
                }
                ForEach([false, true], id: \.self) { done in
                    let members = steps.filter { $0.isCompleted == done }
                    if !members.isEmpty {
                        Section(done ? "Completed" : "Open steps") {
                            ForEach(members) { step in
                                VStack(alignment: .leading, spacing: 0) {
                                    row(step)
                                    if !done {
                                        if let slots = times[step.id] {
                                            ForEach(slots) { slot in
                                                Label(timeLabel(slot), systemImage: "calendar")
                                            }
                                        } else {
                                            Text(plannedIDs.contains(step.id) ? "Today’s plan" : "Not scheduled")
                                        }
                                    }
                                }
                                .font(.subheadline)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Project")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("Project unavailable", systemImage: "folder")
        }
    }

    @ViewBuilder private func durationChoices(_ task: FocusTask) -> some View {
        ForEach([5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240], id: \.self) { minutes in
            Button(FocusTask.effortLabel(minutes)) {
                task.originalModelMinutes = nil
                task.estimatedMinutes = minutes
                _ = persist()
            }
        }
        Button("Clear estimate") {
            task.originalModelMinutes = nil
            task.estimatedMinutes = 0
            _ = persist()
        }
    }

    private func row(_ task: FocusTask) -> some View {
        let reason = task.blockedReason(in: tasks)
        let goal = task.isProjectGoal && tasks.contains { !$0.isCompleted && $0.isProjectStep && $0.projectID == task.id }
        return HStack(spacing: 8) {
            Button {
                toggleCompletion(task)
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle" : "circle")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(task.isCompleted ? "Restore \(task.title)" : "Complete \(task.title)")
            Button {
                select(task)
                sheet = nil
            } label: {
                VStack(alignment: .leading) {
                    Text(task.title).strikethrough(task.isCompleted)
                    if let source = task.sourceThoughtID {
                        TaskSubject(source: source).font(.caption).foregroundStyle(.secondary)
                    }
                    if task.isProjectGoal && !task.isCompleted {
                        Text("Project goal").font(.caption).foregroundStyle(.secondary)
                    }
                    if !task.isCompleted {
                        if let reason { Text(reason).font(.caption).foregroundStyle(.secondary) }
                        if let effort = task.effortSummary {
                            Text(effort).font(.caption).foregroundStyle(.secondary)
                        }
                        if let date = TaskReminders.shared.next(task.id) {
                            Label(TaskReminders.shared.allowed ? date.formatted() : "Alerts off", systemImage: "bell")
                                .font(.caption).foregroundStyle(.secondary)
                        } else if let phrase = task.timingContext {
                            Text(phrase).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .disabled(task.isCompleted || timer.isFocusing || reason != nil || goal)
            .accessibilityHint("Show as your current task")
            if !task.isCompleted && !task.isProjectGoal {
                Menu {
                    if reason != nil {
                        Button("Ready now") {
                            task.prerequisiteIDs = []
                            task.waitingFor = nil
                            _ = persist()
                        }
                    }
                    Menu("Time estimate") { durationChoices(task) }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Options for " + task.title)
            }
        }
        .buttonStyle(.plain)
        .swipeActions {
            Button("Delete", role: .destructive) {
                let active = timer.isFocusing && current?.id == task.id
                let id = task.id
                context.insert(DeletedTask(from: task))
                context.delete(task)
                if persist() {
                    TaskReminders.shared.cancel(id)
                    if active { timer.endFocus() }
                    ScheduleLearning.forget(id)
                }
            }
        }
    }

    private func add() {
        newTitle = ""
        sheet = !purchases.isPro && open.count >= 2 ? .upgrade : .add
    }

    private func select(_ task: FocusTask) {
        projectID = nil
        showingProjects = false
        selection = task.id.uuidString
        finishedID = nil
    }

    private func toggleCompletion(_ task: FocusTask) {
        if task.isCompleted {
            task.setCompleted(false)
            if persist() {
                ScheduleLearning.forget(task.id)
                if task.id == finishedID { finishedID = nil }
            }
        } else {
            complete(task)
        }
    }

    private func complete(_ task: FocusTask) {
        let wasCurrent = task.id == current?.id
        task.setCompleted(true)
        guard persist() else { return }
        TaskReminders.shared.cancel(task.id)
        if wasCurrent && timer.isFocusing { timer.endFocus() }
        ScheduleLearning.complete(task)
        guard wasCurrent else { return }
        finishedID = task.id
        sheet = nil
    }

    private func persist() -> Bool {
        do {
            try context.save()
            return true
        } catch {
            context.rollback()
            saveFailed = true
            return false
        }
    }
}

/// Observe only the linked note. An edit in Thoughts updates every visible reference.
struct TaskSubject: View {
    @Query private var entries: [JournalEntry]
    let fallback: String?

    init(source: UUID, fallback: String? = nil) {
        _entries = Query(filter: #Predicate<JournalEntry> { $0.id == source })
        self.fallback = fallback
    }

    var body: some View {
        if entries.count == 1, let note = entries.first, !SharedSubjects.visible(note).isEmpty {
            Text(verbatim: SharedSubjects.visible(note).joined(separator: " · ")).lineLimit(1)
        } else if let fallback {
            Text(verbatim: fallback)
        }
    }
}

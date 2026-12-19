import SwiftUI
import SwiftData

struct FlowTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: [SortDescriptor(\FocusTask.sortOrder), SortDescriptor(\FocusTask.createdAt)])
    private var tasks: [FocusTask]
    @Query(sort: [SortDescriptor(\Project.name), SortDescriptor(\Project.createdAt)])
    private var savedProjects: [Project]
    @Query(filter: #Predicate<JournalEntry> { $0.projectRecordID != nil }, sort: \JournalEntry.createdAt, order: .reverse)
    private var projectThoughts: [JournalEntry]
    @State private var creatingProject = false
    @State private var projectName = ""
    @State private var lastMove: ProjectMove?
    @Binding var selection: String
    let openThought: (UUID) -> Void
    @State private var timer = FocusTimerService.shared
    @State private var editingReminder: UUID?
    @State private var finishedID: UUID?
    @State private var sheet: Sheet?
    private enum Page: String, CaseIterable { case schedule = "Schedule", tasks = "Tasks", projects = "Projects" }
    private enum Filter: String, CaseIterable {
        case all = "All tasks", unscheduled = "Unscheduled", waiting = "Waiting", completed = "Completed"
    }
    @State private var page = Page.schedule
    @State private var filter = Filter.all
    @State private var projectID: UUID?
    @State private var newTitle = ""
    @State private var saveFailed = false

    private enum Sheet: Identifiable {
        case add, settings, upgrade, breakdown(FocusTask), move(FocusTask)
        var id: String {
            switch self {
            case .move(let goal): "move-" + goal.id.uuidString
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
                    Picker("Flow view", selection: $page) {
                        ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20).padding(.vertical, 8)
                }
                switch timer.isFocusing ? Page.schedule : page {
                case .schedule: dailyFlow
                case .tasks: taskList
                case .projects: projects
                }
            }
            .onChange(of: page) { _, next in
                if next != .tasks { filter = .all }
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
                    if page == .projects && !timer.isFocusing {
                        Button("New project", systemImage: "plus") {
                            projectName = ""
                            creatingProject = true
                        }
                    } else {
                        Button("Add task", systemImage: "plus", action: add)
                    }
                }
            }
        }
        .tint(AppColors.accent)
        .sheet(item: $sheet) { item in
            switch item {
            case .move(let goal): destinations(for: goal)
            case .settings: SettingsView()
            case .upgrade: ProUpgradeView()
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
            page = .schedule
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
                    Text("Check Tasks or adjust your week.").foregroundStyle(.secondary)
                } else if !open.isEmpty {
                    heading("Waiting on a few things.")
                    Text("Open Tasks to see what’s holding them up.").foregroundStyle(.secondary)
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
    }

    private var remainingPlan: WeekSchedule {
        schedule?.remaining(tasks: open, now: today) ?? WeekSchedule()
    }

    private func unscheduled(in plan: WeekSchedule) -> [FocusTask] {
        let scheduled = Set(plan.blocks.map(\.id))
        let active = open
        let parents = Set(active.filter(\.isProjectStep).compactMap(\.projectID))
        return active.filter {
            !scheduled.contains($0.id) && !parents.contains($0.id) && $0.excludedFromPlanning != true
        }
    }

    @ViewBuilder private var weekOverview: some View {
        let plan = remainingPlan
        let week = DraftWeek(plan, now: today, selection: browsingDay)
        let blocks = week.blocks(on: week.selected)
        let count = unscheduled(in: plan).count
        let free = ScheduleWindow.read(hours).contains { !$0.busy }
        let action = schedule != nil ? "Adjust week" : (free ? "Review plan" : "Plan my week")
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
            } else if week.selected != week.today {
                Text("Nothing scheduled for " + week.selected.formatted(.dateTime.weekday(.wide).month().day()) + ".")
                    .foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack { weekActions(action, count: count) }
                VStack(alignment: .leading) { weekActions(action, count: count) }
            }
        }
        .font(.subheadline)
        .multilineTextAlignment(.leading)
    }

    @ViewBuilder private func weekActions(_ title: String, count: Int) -> some View {
        NavigationLink {
            PlanAheadView(selection: $selection)
        } label: {
            Label(title, systemImage: "calendar").frame(minHeight: 44)
        }
        if count > 0 {
            Spacer(minLength: 0)
            Button {
                filter = .unscheduled
                page = .tasks
            } label: {
                Text("Still open (\(count))").frame(minHeight: 44)
            }
            .accessibilityHint("Show unscheduled tasks")
        }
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
            Button { projectID = folderID(goal) } label: {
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

    @ViewBuilder private var taskList: some View {
        let plan = remainingPlan
        let pending = open
        let completed = tasks.filter(\.isCompleted)
        let waiting = pending.filter { $0.blockedReason(in: tasks) != nil }
        let untimed = unscheduled(in: plan)
        let slots = Dictionary(grouping: plan.blocks, by: \.id)
        let gaps = Dictionary(grouping: plan.gaps, by: \.id)
        let goals = Dictionary(grouping: tasks.filter(\.isProjectGoal), by: \.id)
        let visible = switch filter {
        case .all: pending
        case .waiting: waiting
        case .unscheduled: untimed
        case .completed: completed
        }
        HStack {
            Menu {
                Picker("Show tasks", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } label: {
                Label(filter.rawValue, systemImage: "line.3.horizontal.decrease.circle")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("task-filter")
            Spacer()
            if filter != .all {
                Button("Show all") { filter = .all }.frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 20)
        List {
            if !visible.isEmpty {
                Section(filter == .all ? "Open" : filter.rawValue) {
                    ForEach(visible) { task in
                        VStack(alignment: .leading, spacing: 3) {
                            row(task)
                            if task.isProjectStep, let id = task.projectID, let goal = goals[id]?.first {
                                Button { projectID = folderID(goal) } label: {
                                    Label(goal.projectSummary, systemImage: "folder")
                                }.buttonStyle(.borderless).font(.footnote)
                            }
                            if let slot = slots[task.id]?.first {
                                Label(timeLabel(slot), systemImage: "calendar").font(.footnote)
                            } else if filter == .unscheduled, let reason = gaps[task.id]?.first?.reason,
                                      task.blockedReason(in: tasks) == nil {
                                Text(reason).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if filter == .all && !completed.isEmpty {
                Section("Completed") { ForEach(completed) { row($0) } }
            }
        }
        .listStyle(.plain)
        .overlay {
            if visible.isEmpty && (filter != .all || completed.isEmpty) {
                ContentUnavailableView(filter == .all ? "No tasks yet" : "No matching tasks",
                                       systemImage: "checklist")
            }
        }
    }

    private var goals: [FocusTask] { tasks.filter(\.isProjectGoal) }

    private func folderID(_ goal: FocusTask) -> UUID {
        savedProjects.first { $0.id == goal.projectRecordID }?.id ?? goal.id
    }

    private func projectRow(_ id: UUID, title: String, subtitle: String, icon: String) -> some View {
        Button { projectID = id } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(AppColors.accent)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle()).padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    private var projects: some View {
        let grouped = Dictionary(grouping: goals, by: \.projectRecordID)
        let ids = Set(savedProjects.map(\.id))
        let unfiled = goals.filter { goal in
            guard let id = goal.projectRecordID else { return true }
            return !ids.contains(id)
        }
        return List {
            if !savedProjects.isEmpty {
                Section("Projects") {
                    ForEach(savedProjects) { project in
                        let members = grouped[project.id] ?? []
                        let count = members.filter { !$0.isCompleted }.count
                        let status = members.isEmpty ? "No goals yet" :
                            count == 0 ? "All goals complete" : "\(count) open " + (count == 1 ? "goal" : "goals")
                        projectRow(project.id, title: project.name, subtitle: status, icon: "folder")
                    }
                }
            }
            if !unfiled.isEmpty {
                Section("Goals without a project") {
                    ForEach(unfiled) { goal in
                        let steps = tasks.filter { $0.projectID == goal.id && $0.isProjectStep }
                        projectRow(goal.id, title: goal.projectSummary,
                                   subtitle: goal.isCompleted ? "Goal completed" : progressLabel(steps), icon: "target")
                    }
                }
            }
            if savedProjects.isEmpty && unfiled.isEmpty {
                ContentUnavailableView("No projects yet", systemImage: "folder",
                    description: Text("Create a project to group related goals and their tasks."))
            }
        }
        .listStyle(.plain)
        .alert("New project", isPresented: $creatingProject) {
            TextField("Project name", text: $projectName)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                let name = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                context.insert(Project(id: UUID(), name: name))
                _ = persist()
            }.disabled(projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func progressLabel(_ steps: [FocusTask]) -> String {
        guard !steps.isEmpty else { return "No steps yet" }
        return "\(steps.filter(\.isCompleted).count) of \(steps.count) steps done"
    }

    @ViewBuilder private func projectDetail(_ id: UUID) -> some View {
        let project = savedProjects.first { $0.id == id }
        let members = goals.filter { project == nil ? $0.id == id : $0.projectRecordID == id }
        let times = Dictionary(grouping: remainingPlan.blocks, by: \.id)
        let steps = Dictionary(grouping: tasks.filter(\.isProjectStep), by: \.projectID)
        List {
            if let project {
                Section {
                    Text(project.name).font(.title2.bold())
                    if let summary = project.summary, !summary.isEmpty { Text(summary) }
                    if let end = project.endDate {
                        Label(end.formatted(date: .long, time: .omitted), systemImage: "calendar")
                    }
                    if members.isEmpty && !tasks.contains(where: { $0.projectRecordID == id }) &&
                        !projectThoughts.contains(where: { $0.projectRecordID == id }) {
                        Text("Related work from Stream will appear here.").foregroundStyle(.secondary)
                    }
                }
            } else if members.isEmpty {
                Text("This goal is no longer available.")
            }
            ForEach([false, true], id: \.self) { done in
                ForEach(members.filter { $0.isCompleted == done }) { goal in
                    goalSection(goal, steps: steps[goal.id] ?? [], times: times)
                }
            }
            if project != nil {
                let independent = tasks.filter { $0.projectRecordID == id && $0.projectID == nil }
                let notes = projectThoughts.filter { $0.projectRecordID == id }
                if !independent.isEmpty {
                    Section("Tasks") { ForEach(independent) { row($0) } }
                }
                if !notes.isEmpty {
                    Section("Thoughts") {
                        ForEach(notes) { note in
                            Button { openThought(note.id) } label: {
                                Text(verbatim: note.text).lineLimit(3).multilineTextAlignment(.leading)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(project == nil ? "Goal" : "Project")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let move = lastMove, move.targetID == id {
                HStack {
                    Text("Goal and steps moved").font(.subheadline)
                    Spacer()
                    Button("Undo move") { undoMove(move) }.frame(minHeight: 44)
                }.padding(.horizontal).background(.regularMaterial)
            }
        }
    }

    private func goalSection(_ goal: FocusTask, steps: [FocusTask], times: [UUID: [WeekSchedule.Block]]) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(goal.projectSummary).font(.headline)
                Text(progressLabel(steps)).foregroundStyle(.secondary).font(.subheadline)
                if !steps.isEmpty {
                    ProgressView(value: Double(steps.filter(\.isCompleted).count), total: Double(steps.count))
                        .accessibilityHidden(true)
                }
                Button("Move into a project") { sheet = .move(goal) }
                    .buttonStyle(.borderless).font(.subheadline).frame(minHeight: 44)
                    .accessibilityIdentifier("move-" + goal.title)
            }
            ForEach([false, true], id: \.self) { done in
                ForEach(steps.filter { $0.isCompleted == done }) { step in
                    VStack(alignment: .leading, spacing: 0) {
                        row(step)
                        if !done {
                            if let slot = times[step.id]?.first {
                                Label(timeLabel(slot), systemImage: "calendar")
                            } else {
                                Text(plannedIDs.contains(step.id) ? "Today’s plan" : "Not scheduled")
                            }
                        }
                    }.font(.subheadline)
                }
            }
        } header: {
            Text(goal.isCompleted ? "Completed goal" : "Open goal")
        }
    }

    private func destinations(for goal: FocusTask) -> some View {
        let targets = savedProjects.filter { $0.id != goal.projectRecordID && $0.resolvedStatus != .done }
        return NavigationStack {
            List {
                Section {
                    Text(goal.title).font(.headline)
                    Text("All steps move with this goal, including completed ones.").foregroundStyle(.secondary)
                }
                Section("Move to") {
                    ForEach(targets) { target in
                        Button {
                            sheet = nil
                            do {
                                guard let move = try ProjectUpgrade.move(goal: goal.id, into: target.id, in: context)
                                else { saveFailed = true; return }
                                lastMove = move
                                projectID = target.id
                            } catch {
                                context.rollback()
                                saveFailed = true
                            }
                        } label: {
                            VStack(alignment: .leading) {
                                Label(target.name, systemImage: "folder")
                                if let first = goals.first(where: { $0.projectRecordID == target.id }) {
                                    Text(first.title).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if targets.isEmpty {
                        Text("Use + in Projects to create a destination first.")
                    }
                }
            }
            .navigationTitle("Move into a project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { sheet = nil } }
        }
    }

    private func undoMove(_ move: ProjectMove) {
        do {
            try ProjectUpgrade.undo(move, in: context)
            lastMove = nil
            projectID = nil
        } catch {
            context.rollback()
            saveFailed = true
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
        page = .schedule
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

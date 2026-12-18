import SwiftUI
import SwiftData

struct PlanAheadView: View {
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }, sort: \FocusTask.sortOrder)
    private var tasks: [FocusTask]
    @Query(filter: #Predicate<JournalEntry> { $0.useForPlanning == true || $0.learnedGeneration != nil },
           sort: \JournalEntry.createdAt, order: .reverse)
    private var entries: [JournalEntry]
    @AppStorage(LearningConsent.key) private var generation = ""
    @AppStorage(ScheduleWindow.key) private var data = Data()
    @State private var expanded = false
    @AppStorage(FlowSchedule.key) private var saved = Data()
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: String
    @State private var reviewing = false
    @State private var failed = false
    @State private var automatic = true
    @AppStorage(ScheduleLearning.tokenKey) private var learningToken: String?
    @AppStorage(ScheduleLearning.key) private var observations = Data()

    private func learning(at now: Date) -> ScheduleLearning? {
        learningToken == nil ? nil : ScheduleLearning.read(observations, now: now)
    }

    private func draft(_ windows: [ScheduleWindow], at now: Date) -> WeekSchedule {
        let routines = ScheduleRoutines.read(entries, generation: generation, now: now)
        return WeekSchedule.draft(tasks: tasks, windows: windows, routines: routines,
                                  priority: DayPlanStore.shared.order(for: tasks, now: now), now: now, learning: learning(at: now),
                                  suspendedUntil: StreamMemory.shared.suspendedUntil(at: now))
    }

    var body: some View {
        let windows = ScheduleWindow.read(data)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if windows.contains(where: { !$0.busy }) {
                    TimelineView(.everyMinute) { tick in
                        let now = tick.date
                        let active = FlowSchedule.read(saved, hours: data, now: now)
                        let following = !reviewing && active != nil
                        let plan = following ? active!.remaining(tasks: tasks, now: now) : draft(windows, at: now)
                        WeekPreview(plan: plan, now: now, following: following, tasks: tasks) {
                            if following, let active {
                                Toggle("Move missed tasks", isOn: Binding(
                                    get: { active.automatic == true },
                                    set: { value in
                                        var updated = active
                                        updated.automatic = value
                                        if let encoded = try? JSONEncoder().encode(updated) { saved = encoded }
                                        else { failed = true }
                                    }))
                                Button("Review a new draft") { automatic = active.automatic == true; reviewing = true }
                                Button("Stop using this plan") { saved = Data() }
                                    .foregroundStyle(.secondary)
                            } else {
                                if !plan.blocks.isEmpty {
                                    Toggle("Move missed tasks", isOn: $automatic)
                                    Button(active == nil ? "Use in Flow" : "Replace plan in Flow") {
                                        guard var schedule = FlowSchedule(draft: plan, tasks: tasks, hours: data, now: .now) else {
                                            failed = true
                                            return
                                        }
                                        schedule.automatic = automatic
                                        guard let encoded = try? JSONEncoder().encode(schedule) else {
                                            failed = true
                                            return
                                        }
                                        saved = encoded
                                        if !FocusTimerService.shared.isFocusing { selection = "" }
                                        dismiss()
                                    }
                                    .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                                }
                                if active != nil { Button("Keep current plan") { reviewing = false } }
                            }
                        }
                    }
                    Divider()
                    DisclosureGroup("Your hours", isExpanded: $expanded) {
                        hours(windows)
                    }
                } else {
                    Text("When can I plan your tasks?").font(AppFonts.prompt)
                    Text("Pick a time you usually have free. You can add more later.").foregroundStyle(.secondary)
                    hours(windows)
                }
                if let profile = learning(at: .now), let target = profile.dailyMinutes(before: .now) {
                    Text("Based on your focus time, I’ll aim for about " + FocusTask.effortLabel(target) + " of work a day.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .background(AppColors.background)
        .navigationTitle("Plan ahead")
        .alert("I couldn’t save these times. Check the draft and try again.", isPresented: $failed) {}
        .navigationBarTitleDisplayMode(.inline)
    }

    private func hours(_ windows: [ScheduleWindow]) -> some View {
        VStack(spacing: 14) {
            if !saved.isEmpty {
                Text("Changing your hours will return this plan to a draft.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(windows) { window in
                HStack {
                    Text(window.label)
                    Spacer()
                    Button {
                        data = (try? JSONEncoder().encode(windows.filter { $0.id != window.id })) ?? data
                    } label: {
                        Image(systemName: "minus.circle").frame(width: 44, height: 44)
                    }.accessibilityLabel("Remove " + window.label)
                }
            }
            HoursEditor { window in
                ScheduleWindow.add(window)
                expanded = false
            }
        }
        .padding(.top, 8)
    }

}

private struct WeekPreview<Actions: View>: View {
    let plan: WeekSchedule
    let now: Date
    let following: Bool
    let tasks: [FocusTask]
    @ViewBuilder let actions: () -> Actions
    @State private var selection: Date?

    var body: some View {
        let week = DraftWeek(plan, now: now, selection: selection)
        let day = week.selected
        let blocks = week.blocks(on: day)
        VStack(alignment: .leading, spacing: 18) {
            WeekStrip(week: week, selection: $selection)
            VStack(alignment: .leading, spacing: 5) {
                Text(day, format: .dateTime.weekday(.wide).day().month())
                    .font(AppFonts.prompt).accessibilityAddTraits(.isHeader)
                if !blocks.isEmpty {
                    Text("\(blocks.count) \(blocks.count == 1 ? "task" : "tasks") · " +
                         FocusTask.effortLabel(week.minutes(on: day)) + " of work")
                        .foregroundStyle(.secondary)
                } else {
                    Text(!following && plan.blocks.isEmpty && !plan.gaps.isEmpty ? "Nothing fits yet. See what’s still open below." : "Nothing planned for this day.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)
            ForEach(blocks) { block in
                VStack(alignment: .leading, spacing: 4) {
                    Text(block.start.formatted(date: .omitted, time: .shortened) + " – " +
                         block.end.formatted(date: .omitted, time: .shortened))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(block.title)
                    if let source = tasks.first(where: { $0.id == block.id })?.sourceThoughtID {
                        TaskSubject(source: source).font(.caption).foregroundStyle(.secondary)
                    }
                    if block.adjusted {
                        Text("Based on your focus time").font(.caption).foregroundStyle(.secondary)
                    }
                    if let previous = block.movedFrom {
                        Text("Moved from " + previous.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if block.conditional { Text("After earlier steps").font(.caption).foregroundStyle(.secondary) }
                }
                .accessibilityElement(children: .combine)
            }
            if plan.needsRoutineEnd {
                Text("I stopped at the start of a routine. Add its busy hours so I know when it ends.")
            }
            if plan.skippedClockChange { Text("I skipped hours affected by a clock change.") }
            Text(following ? "Flow is using this plan." : "Use all 14 days in Flow. Your reminders won’t change.")
                .font(.footnote).foregroundStyle(.secondary)
            actions().frame(minHeight: 44)
            if !plan.gaps.isEmpty {
                Divider()
                DisclosureGroup("Still open (\(plan.gaps.count))") {
                    ForEach(plan.gaps) { gap in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(gap.title)
                            Text(gap.reason).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    }
                }
            }
        }
    }

}

/// A day selection only changes the preview. It never starts or switches work.
struct WeekStrip: View {
    let week: DraftWeek
    @Binding var selection: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let day = week.selected
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                Text(day, format: .dateTime.month(.wide).year())
                    .font(.title3.weight(.medium))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if day != week.today {
                    Button("Today") { selection = nil }
                        .font(.subheadline).frame(minHeight: 44)
                }
                arrow(week, forward: false)
                arrow(week, forward: true)
            }
            HStack(spacing: 0) {
                ForEach(week.days, id: \.self) { date in
                    dayButton(date, in: week)
                }
            }
            .padding(.horizontal, -12)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }

    private func arrow(_ week: DraftWeek, forward: Bool) -> some View {
        let target = week.adjacent(forward: forward)
        return Button {
            selection = target == week.today ? nil : target
        } label: {
            Image(systemName: forward ? "chevron.forward" : "chevron.backward")
                .font(.subheadline.weight(.medium)).frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(target == nil)
        .accessibilityLabel(forward ? "Next week" : "Previous week")
    }

    private func workload(_ minutes: Int) -> String {
        if minutes == 0 { return "–" }
        if minutes < 60 { return "\(minutes)m" }
        if minutes.isMultiple(of: 60) { return "\(minutes / 60)h" }
        return "\(minutes / 60)h\(minutes % 60)"
    }

    private func dayButton(_ date: Date, in week: DraftWeek) -> some View {
        let selected = date == week.selected
        let enabled = week.range.contains(date)
        let minutes = week.minutes(on: date)
        let label = date.formatted(.dateTime.weekday(.wide).month().day())
        return Button {
            selection = date == week.today ? nil : date
        } label: {
            VStack(spacing: 6) {
                Text(date, format: .dateTime.weekday(typeSize.isAccessibilitySize ? .narrow : .abbreviated))
                    .font(.caption).lineLimit(1).minimumScaleFactor(0.65)
                    .foregroundStyle(.secondary)
                Text(date, format: .dateTime.day())
                    .font(.body.weight(date == week.today ? .bold : .regular))
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .frame(width: 34, height: 34)
                    .foregroundStyle(selected ? AppColors.background : Color.primary)
                    .background { if selected { Circle().fill(Color.primary) } }
                Text(!enabled ? " " : workload(minutes))
                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .accessibilityLabel((date == week.today ? "Today, " : "") + label)
        .accessibilityValue(!enabled ? "Outside draft" : minutes > 0 ? FocusTask.effortLabel(minutes) + " of work" : "Nothing planned")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("draft-day-" + ScheduleWindow.dayKey(date, Calendar(identifier: .gregorian)))
    }

}

private extension ScheduleWindow {
    var label: String {
        let period: String
        switch days {
        case [2,3,4,5,6]: period = "Weekdays"
        case [7,1]: period = "Weekends"
        case [2,3,4,5,6,7,1]: period = "Every day"
        default:
            if let first = days.first, (1...7).contains(first) {
                period = Calendar.current.weekdaySymbols[first - 1]
            } else { period = date ?? "" }
        }
        func clock(_ minutes: Int) -> String {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(secondsFromGMT: 0)!
            let formatter = DateFormatter()
            formatter.timeZone = cal.timeZone
            formatter.timeStyle = .short
            return formatter.string(from: Date(timeIntervalSince1970: Double(minutes * 60)))
        }
        return (busy ? "Busy" : "Free") + " · " + period + "\n" + clock(start) + " – " + clock(end)
    }
}

private struct HoursEditor: View {
    let save: (ScheduleWindow) -> Void
    @State private var busy = false
    @State private var scope = 0
    @State private var date = Date()
    @State private var start = Calendar.current.date(from: DateComponents(hour: 9)) ?? Date()
    @State private var end = Calendar.current.date(from: DateComponents(hour: 12)) ?? Date()
    private let options = [[2,3,4,5,6],[7,1],[2,3,4,5,6,7,1],[],[2],[3],[4],[5],[6],[7],[1]]

    private func minutes(_ date: Date) -> Int {
        Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
    }

    var body: some View {
        Picker("Availability", selection: $busy) {
            Text("Free").tag(false)
            Text("Busy").tag(true)
        }.pickerStyle(.segmented)
        HStack {
            Text("When")
            Spacer()
            Picker("When", selection: $scope) {
                Text("Weekdays").tag(0)
                Text("Weekends").tag(1)
                Text("Every day").tag(2)
                Text("One date").tag(3)
                ForEach(4...10, id: \.self) { i in
                    Text(Calendar.current.weekdaySymbols[options[i][0] - 1]).tag(i)
                }
            }.labelsHidden()
        }
        if scope == 3 { DatePicker("Date", selection: $date, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date) }
        DatePicker("From", selection: $start, displayedComponents: .hourAndMinute)
        DatePicker("Until", selection: $end, displayedComponents: .hourAndMinute)
        if minutes(start) >= minutes(end) {
            Text("Choose a later end time on the same day.").font(.footnote)
        }
        Button("Add hours") {
            let key = scope == 3 ? ScheduleWindow.dayKey(date, Calendar(identifier: .gregorian)) : nil
            save(ScheduleWindow(days: options[scope], date: key, start: minutes(start), end: minutes(end), busy: busy))
        }
        .disabled(minutes(start) >= minutes(end))
        .frame(minHeight: 44)
    }
}


@MainActor private enum ScheduleRoutines {
    static func read(_ entries: [JournalEntry], generation: String, now: Date) -> [String] {
        let existing = entries.compactMap { entry -> String? in
            if entry.useForPlanning == true, entry.planningKind == .routine, entry.planningEligible(at: now) {
                return entry.planningText
            }
            if UUID(uuidString: generation) != nil, entry.learnedKind == MemoryKind.routine.rawValue,
               entry.learned(at: now, generation: generation) { return entry.learnedQuote }
            return nil
        }
        return existing + StreamMemory.shared.scheduleRoutines(excluding: existing, includingSuspended: true)
    }
}

/// Lives above the tabs so Stream and Thoughts get the same foreground behavior.
/// No work continues while the app is suspended or a focus session is active.
struct ScheduleRefresh: View {
    let tasks: [FocusTask]
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @AppStorage(FlowSchedule.key) private var saved = Data()
    @AppStorage(ScheduleWindow.key) private var hours = Data()
    @State private var timer = FocusTimerService.shared

    var body: some View {
        Color.clear
            .task(id: phase == .active && !saved.isEmpty) {
                guard phase == .active, !saved.isEmpty else { return }
                while !Task.isCancelled {
                    refresh()
                    let delay = 60 - Date.now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                }
            }
            .onChange(of: timer.focusedTaskTitle) { previous, current in
                if current == nil { refresh(previousFocus: previous) }
            }
            .onChange(of: saved) { _, _ in refresh() }
    }

    private func refresh(previousFocus: String? = nil) {
        let focusEnded = previousFocus != nil
        let now = Date()
        guard phase == .active, !timer.isFocusing,
              let schedule = FlowSchedule.read(saved, hours: hours, now: now),
              schedule.needsRefresh(at: now, focusEnded: focusEnded, tasks: tasks) else { return }
        let request = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { $0.useForPlanning == true || $0.learnedGeneration != nil },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        guard let entries = try? context.fetch(request) else { return }
        let routines = ScheduleRoutines.read(entries, generation: LearningConsent.current ?? "", now: now)
        guard let updated = schedule.replanned(tasks: tasks, hours: hours, routines: routines,
                                               now: now, focusEnded: focusEnded, previousFocus: previousFocus,
                                               suspendedUntil: StreamMemory.shared.suspendedUntil(at: now)),
              let data = try? JSONEncoder().encode(updated) else { return }
        saved = data
    }
}

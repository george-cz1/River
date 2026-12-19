import SwiftUI
import UserNotifications

struct ExpandedReminder: PreferenceKey {
    static var defaultValue: UUID? { nil }
    static func reduce(value: inout UUID?, nextValue: () -> UUID?) {
        value = nextValue() ?? value
    }
}

/// Local to this device. Rotate consent so old queued thoughts cannot opt in.
struct SmartReminderControl: View {
    @AppStorage(SmartReminderPolicy.key) private var consent = ""
    @State private var requesting = false
    @Environment(\.openURL) private var openURL
    private var reminders: TaskReminders { .shared }
    private var active: Bool { UUID(uuidString: consent) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Smart reminders", isOn: Binding(get: { active }, set: { value in
                consent = value ? UUID().uuidString : SmartReminderPolicy.declined
            }))
            Text("For new thoughts in Stream, River can set a reminder when you give a clear time. For deadlines like “by Friday”, it can remind you at 9 am the day before.")
                .font(.footnote).foregroundStyle(.secondary)
            Text("Only from 8 am to 9 pm on this phone. If the time is unclear, you choose.")
                .font(.footnote).foregroundStyle(.secondary)
            if active {
                Text("Turning this off leaves reminders you already set in place.")
                    .font(.footnote).foregroundStyle(.secondary)
                if reminders.authorization == .notDetermined {
                    Button("Allow notifications") {
                        requesting = true
                        Task {
                            await reminders.askForNotificationsIfNeeded()
                            requesting = false
                        }
                    }.disabled(requesting).frame(minHeight: 44)
                } else if reminders.authorization != nil && !reminders.allowed {
                    Button("Allow notifications in Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }.frame(minHeight: 44)
                }
            }
        }
        .task { await reminders.refresh() }
        .multilineTextAlignment(.leading)
        .font(.subheadline)
        .buttonStyle(.borderless)
    }
}

/// Only the task being edited expands.
struct TaskReminderButton: View {
    let task: FocusTask
    @Binding var editingID: UUID?
    #if DEBUG
    @Environment(\.conversationTrace) private var trace
    #endif
    var fromStream = false
    var askWhen = false
    @State private var failure: String?
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var reminders: TaskReminders { .shared }

    private var timeQuestion: String {
        guard task.timingAnchor != nil, let day = task.timingDay,
              task.captureTimeZone == TimeZone.current.identifier,
              day >= Calendar.current.startOfDay(for: .now) else { return "When should I remind you?" }
        return "What time on " + day.formatted(.dateTime.weekday(.wide)) + "?"
    }

    private var scheduled: Date? {
        reminders.next(task.id)
    }

    var body: some View {
        Group {
            if editingID == task.id {
                TaskReminderEditor(task: task, scheduled: scheduled) {
                    if editingID == task.id { editingID = nil }
                }
                .transition(.opacity)
            } else {
                TimelineView(.periodic(from: .now, by: 30)) { tick in
                    let answered = reminders.hasAnswered(task.id)
                    if let date = scheduled, date > tick.date {
                        VStack(alignment: .leading, spacing: 6) {
                            if let check = reminders.checks[task.id], check >= date, reminders.allowed {
                                if date < check { Text("Start · " + label(date)) }
                                Text("Check in · " + label(check))
                                HStack(spacing: 20) {
                                    Button("Change") { editingID = task.id }.frame(minHeight: 44)
                                    Button("Stop reminders") { reminders.cancel(task.id) }.frame(minHeight: 44)
                                }.frame(minHeight: 44)
                            } else {
                                editButton(date: date)
                            }
                            if fromStream && reminders.automatic[task.id] != nil {
                                Button("Undo reminder") { reminders.cancel(task.id) }
                                    .frame(minHeight: 44).font(.subheadline)
                            }
                        }.font(.subheadline).buttonStyle(.plain)
                    } else if !answered, (!fromStream || askWhen), let time = task.suggestedReminder(at: tick.date) {
                        proposal(time)
                    } else {
                        editButton(question: askWhen && !answered)
                        reminderFailure
                    }
                }
                .disabled(reminders.busy.contains(task.id))
                #if DEBUG
                .onChange(of: reminders.pending[task.id], initial: true) { _, _ in
                    guard let trace else { return }
                    let now = Date()
                    var lines = [String]()
                    if let next = reminders.next(task.id) {
                        lines.append(reminders.allowed ? "Reminder · " + next.formatted() : "Alerts off")
                        if let check = reminders.checks[task.id], check > next { lines.append("Check in · " + check.formatted()) }
                    } else if !reminders.hasAnswered(task.id), askWhen {
                        if let pair = task.reminderTiming?.followUp(title: task.title, zone: task.captureTimeZone, now: now) {
                            lines = ["Want two reminders?", "Start on " + label(pair.start) + ".", "Check in on " + label(pair.check) + " if it’s still open."]
                        } else if let time = task.suggestedReminder(at: now) {
                            lines = ["Suggested reminder · " + time.formatted()]
                        } else { lines = [timeQuestion] }
                    } else { lines = ["Set a reminder"] }
                    ConversationHistory.shared.shown(trace, lines)
                }
                #endif
            }
        }
    }

    private func label(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide)) + " at " + date.formatted(date: .omitted, time: .shortened)
    }

    @ViewBuilder private func pairOffer(_ pair: ReminderSuggestion.FollowUp) -> some View {
        Text("Want two reminders?").fontWeight(.medium)
        Text("Start on " + label(pair.start) + ".")
        Text("Check in on " + label(pair.check) + " if it’s still open.")
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { pairButtons(pair) }
            VStack(spacing: 0) { pairButtons(pair) }
        }
    }

    @ViewBuilder private func pairButtons(_ pair: ReminderSuggestion.FollowUp) -> some View {
        Button {
            failure = nil
            Task {
                do { try await reminders.schedulePair(task, plan: pair) }
                catch {
                    await reminders.refresh()
                    failure = error.localizedDescription
                }
            }
        } label: {
            Text("Set both").fontWeight(.medium).padding(.horizontal, 16).frame(minHeight: 44)
                .foregroundStyle(AppColors.accentForeground).background(AppColors.accent, in: Capsule())
        }.accessibilityIdentifier("reminder.both")
        Button("Just one") { failure = nil; editingID = task.id }.frame(minHeight: 44)
        Button("No thanks") { reminders.dismissSuggestion(task.id) }.frame(minHeight: 44)
    }

    private func proposal(_ time: Date) -> some View {
        let day = time.formatted(.dateTime.day().month(.abbreviated))
        let when = day + ", " + time.formatted(date: .omitted, time: .shortened)
        return VStack(alignment: fromStream ? .leading : .center, spacing: 4) {
            if let pair = task.reminderTiming?.followUp(title: task.title, zone: task.captureTimeZone, now: .now) {
                pairOffer(pair)
            } else {
                if task.reminderTiming?.preparation == true {
                    Text("A day before it’s due").font(.footnote).foregroundStyle(.secondary)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { choices(time, when: when) }
                    VStack(spacing: 0) { choices(time, when: when) }
                }
            }
            reminderFailure
        }
        .buttonStyle(.plain)
        .font(.subheadline)
    }

    @ViewBuilder private var reminderFailure: some View {
        if let failure = failure ?? reminders.automaticErrors[task.id] {
            Text(failure).font(.footnote).foregroundStyle(.secondary)
            if !reminders.allowed, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                Button("Open Settings") { openURL(url) }.frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder private func choices(_ time: Date, when: String) -> some View {
        Button {
            failure = nil
            Task {
                do {
                    try await reminders.schedule(task, at: time)
                }
                catch {
                    await reminders.refresh()
                    failure = error.localizedDescription
                }
            }
        } label: {
            Label(reminders.busy.contains(task.id) ? "Setting reminder…" : "Remind me · " + when, systemImage: "bell")
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(AppColors.surface, in: Capsule())
        }
        .accessibilityLabel("Remind me to \(task.title) on \(when)")
        .accessibilityIdentifier("reminder.suggested")
        Button("Other") {
            failure = nil
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { editingID = task.id }
        }
        .frame(minWidth: 48, minHeight: 44)
        .accessibilityLabel("Choose another time for \(task.title)")
    }

    private func editButton(date: Date? = nil, question: Bool = false) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                editingID = task.id
            }
        } label: {
            if let date {
                let prefix = fromStream ? "Reminder set · " : "Reminder · "
                Label(reminders.allowed ? prefix + date.formatted(date: .abbreviated, time: .shortened) : "Alerts off",
                      systemImage: reminders.allowed ? "bell.fill" : "bell.slash")
            } else {
                Label(question ? timeQuestion : "Set a reminder", systemImage: "bell")
            }
        }
        .font(.subheadline)
        .padding(.horizontal, fromStream ? 14 : 0)
        .frame(minHeight: 44)
        .background(fromStream ? AppColors.surface : Color.clear, in: Capsule())
        .accessibilityLabel(date == nil ? "Set a reminder for \(task.title)" : (reminders.automatic[task.id] != nil ? "Change automatic reminder for " : "Change reminder for ") + task.title)
        .accessibilityHint(question ? timeQuestion : "")
        .accessibilityValue(date.map { reminders.allowed ? $0.formatted() : "Alerts off" } ?? "")
    }
}

private struct TaskReminderEditor: View {
    let task: FocusTask
    let close: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var day: Date
    @State private var time: Date
    @State private var panel: Panel?
    @State private var error: String?
    @State private var saving = false
    @State private var now = Date()
    private var reminders: TaskReminders { .shared }
    private var calendar: Calendar { .current }
    private enum Panel { case calendar, clock }

    init(task: FocusTask, scheduled: Date?, close: @escaping () -> Void) {
        self.task = task
        self.close = close
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let timing = task.reminderTiming
        let explicitDay = timing?.preparation == true ? nil : timing?.day
        let suggestion = TaskReminders.shared.hasAnswered(task.id) ? nil : task.suggestedReminder(at: now)
        let target = scheduled ?? suggestion ?? max(explicitDay ?? today, today)
        _day = State(initialValue: calendar.startOfDay(for: target))
        _time = State(initialValue: scheduled ?? suggestion ?? calendar.date(bySettingHour: 9, minute: 0, second: 0, of: today) ?? now)
    }

    private var today: Date { calendar.startOfDay(for: now) }
    private var page: Int {
        max(0, calendar.dateComponents([.day], from: today, to: day).day ?? 0) / 7
    }

    private var days: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: page * 7 + $0, to: today) }
    }

    private func dayTitle(_ date: Date) -> String {
        let label = date.formatted(.dateTime.month(.abbreviated).day())
        if calendar.isDateInToday(date) { return "Today, " + label }
        if calendar.isDateInTomorrow(date) { return "Tomorrow, " + label }
        if !calendar.isDate(date, equalTo: today, toGranularity: .year) {
            return date.formatted(date: .abbreviated, time: .omitted)
        }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func instant(hour: Int, minute: Int = 0) -> Date? {
        guard let date = calendar.date(bySettingHour: hour, minute: minute, second: 0,
                                       of: day, matchingPolicy: .strict),
              calendar.isDate(date, inSameDayAs: day) else { return nil }
        return date
    }

    private var suggestions: [Date] {
        if day == today {
            // Round up to a whole minute, and never push a suggestion past midnight.
            let base = now.timeIntervalSince1970
            let midnight = calendar.date(byAdding: .day, value: 1, to: today) ?? now
            let intervals = now.addingTimeInterval(16 * 60) >= midnight ? [2, 5, 10] : [15, 60, 180]
            return intervals.map {
                Date(timeIntervalSince1970: ceil(base / 60) * 60 + Double($0 * 60))
            }.filter { calendar.isDate($0, inSameDayAs: day) }
        }
        return [9, 13, 18].compactMap { instant(hour: $0) }
    }

    private var selectedTime: Date? {
        instant(hour: calendar.component(.hour, from: time), minute: calendar.component(.minute, from: time))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let check = reminders.checks[task.id], check > now {
                Text("Pick one time to replace the remaining reminders.").font(.footnote)
            }
            header
            if panel == .calendar {
                DatePicker("Reminder day", selection: Binding(get: { day }, set: { select($0); panel = nil }),
                           in: today..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
            } else {
                dayStrip
                if panel == .clock {
                    clock
                } else {
                    timeChoices
                }
            }
            if let error {
                Text(error).font(.footnote).foregroundStyle(.secondary)
                if !reminders.allowed, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Button("Open Settings") { openURL(url) }.frame(minHeight: 44)
                }
            }
            if reminders.pending[task.id] == nil, !reminders.hasAnswered(task.id), task.streamCaptureID != nil {
                Button("No reminder") {
                    reminders.dismissSuggestion(task.id)
                    collapse()
                }.font(.subheadline).foregroundStyle(.secondary).frame(minHeight: 44)
            }
            if let current = reminders.next(task.id, after: now) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(reminders.allowed ? "Currently set for \(current.formatted())" : "Notifications are off.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(reminders.checks[task.id] == nil ? "Turn off reminder" : "Stop reminders", role: .destructive) {
                        reminders.cancel(task.id)
                        collapse()
                    }.font(.subheadline).frame(minHeight: 44)
                }
            }
        }
        .frame(maxWidth: 440)
        .preference(key: ExpandedReminder.self, value: panel != nil || error != nil ? task.id : nil)
        .multilineTextAlignment(.leading)
        .buttonStyle(.plain)
        .tint(AppColors.accent)
        .disabled(saving || task.isCompleted)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: panel)
        .task {
            await reminders.refresh()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { break }
                now = Date()
                if day < today { select(today) }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button {
                panel = panel == .calendar ? nil : .calendar
            } label: {
                Label(dayTitle(day), systemImage: panel == .calendar ? "calendar.badge.minus" : "calendar")
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("reminder.calendar")
            .accessibilityHint("Show or hide the full calendar")
            Spacer(minLength: 4)
            if panel != .calendar {
                Button { shift(-7) } label: { icon("chevron.left") }
                    .disabled(page == 0).opacity(page == 0 ? 0.22 : 1)
                    .accessibilityLabel("Previous seven days")
                Button { shift(7) } label: { icon("chevron.right") }
                    .accessibilityLabel("Next seven days")
            }
            Button { collapse() } label: { icon("xmark") }
                .accessibilityLabel("Close reminder controls")
        }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.subheadline)
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }

    private var dayStrip: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { dayButtons }
            ScrollView(.horizontal) {
                HStack(spacing: 2) { dayButtons }
            }
        }
    }

    @ViewBuilder private var dayButtons: some View {
        ForEach(days, id: \.self) { date in
            let selected = calendar.isDate(date, inSameDayAs: day)
            Button { select(date) } label: {
                VStack(spacing: 4) {
                    Text(date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption).foregroundStyle(selected ? AppColors.accentForeground : AppColors.textSecondary)
                    Text(date.formatted(.dateTime.day()))
                        .font(.body.weight(.medium)).monospacedDigit()
                }
                .fixedSize()
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 62)
                .foregroundStyle(selected ? AppColors.accentForeground : AppColors.textPrimary)
                .background(selected ? AppColors.accent : Color.clear, in: RoundedRectangle(cornerRadius: 16))
                .contentShape(Rectangle())
            }
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private var timeChoices: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(saving ? "Setting reminder…" : "Remind me at")
                .font(.subheadline).foregroundStyle(.secondary).padding(.top, 6)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 135 : 74), spacing: 6)], spacing: 6) {
                ForEach(suggestions, id: \.self) { date in
                    Button { save(date) } label: {
                        choice(date.formatted(date: .omitted, time: .shortened))
                    }
                    .accessibilityHint("Sets the reminder for \(dayTitle(day))")
                }
                Button {
                    if reminders.pending[task.id] == nil, task.suggestedReminder(at: now) == nil, let first = suggestions.first { time = first }
                    panel = .clock
                } label: { choice("Other") }
                .accessibilityLabel("Choose exact time")
            }
        }
    }

    private func choice(_ label: String) -> some View {
        Text(label).font(.subheadline.weight(.medium))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(AppColors.surface, in: Capsule())
    }

    private var clock: some View {
        VStack(spacing: 4) {
            DatePicker("Exact time", selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel).labelsHidden()
            if let date = selectedTime, date > now {
                Button { save(date) } label: {
                    choice("Set for " + date.formatted(date: .omitted, time: .shortened))
                }
            } else {
                Text("Choose a future time.").font(.footnote).foregroundStyle(.secondary)
            }
            Button("Show suggested times") { panel = nil }
                .font(.subheadline).frame(minHeight: 44)
        }
    }

    private func select(_ date: Date) {
        error = nil
        day = calendar.startOfDay(for: date)
    }

    private func shift(_ amount: Int) {
        if let target = calendar.date(byAdding: .day, value: amount, to: day) { select(target) }
    }

    private func save(_ date: Date) {
        guard !saving else { return }
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await reminders.schedule(task, at: date)
                collapse()
            } catch {
                await reminders.refresh()
                self.error = error.localizedDescription
            }
        }
    }

    private func collapse() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { close() }
    }
}

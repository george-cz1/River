import SwiftUI

struct DayPlanTimes: View {
    let plan: PlanningSession
    @State private var minutes = 45
    @State private var custom = false

    var body: some View {
        VStack(spacing: 6) {
            Text("Count only free time. Leave out meetings and breaks.")
                .font(.footnote).foregroundStyle(.secondary)
            if custom {
                Stepper("\(minutes) min", value: $minutes, in: 5...1440, step: 5)
                Button("Show my plan") { plan.propose(minutes) }.frame(minHeight: 44)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack { times }
                    VStack { times }
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var times: some View {
        ForEach([15, 30, 60], id: \.self) { duration in
            Button("\(duration) min") { plan.propose(duration) }.frame(minWidth: 55, minHeight: 44)
        }
        Button("Other") { custom = true }.frame(minWidth: 48, minHeight: 44)
    }
}

struct DayPlanReview: View {
    let plan: PlanningSession
    @State private var expanded = false
    @State private var confirmed = false

    var body: some View {
        VStack(spacing: 14) {
            if let draft = plan.draft {
                let selected = draft.selected(in: plan.rows)
                let ids = Set(selected.map(\.id))
                let rest = plan.rows.filter { !ids.contains($0.id) }
                let used = draft.total(selected)
                let unknown = selected.contains { draft.workMinutes($0) == 0 }
                let due = rest.filter { ($0.day ?? .distantFuture) < (Calendar.current.dateInterval(of: .day, for: .now)?.end ?? .now) }
                Text("Today’s plan").font(AppFonts.prompt).accessibilityAddTraits(.isHeader)
                Text(unknown ? "Some tasks need a time estimate" : used <= draft.minutes ? "\(used) min planned · \(draft.minutes - used) min free" : "\(used) min planned")
                    .font(.subheadline).foregroundStyle(.secondary)
                if !selected.isEmpty {
                    ForEach(selected) { row in task(row, selected: true) }
                } else {
                    Text("Nothing picked for today yet. Check the list below or change your time.")
                }
                if let start = draft.startOnly, ids.contains(start) {
                    Text("This gives you time to start. The whole task stays open in Flow.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if !due.isEmpty {
                    Text("Left out · Dated today or earlier").font(.footnote)
                    ForEach(due) { row in task(row, selected: false) }
                }
                let dueIDs = Set(due.map(\.id))
                let later = rest.filter { !dueIDs.contains($0.id) }
                if !later.isEmpty {
                    DisclosureGroup("Left for later (\(later.count))", isExpanded: $expanded) {
                        LazyVStack { ForEach(later) { row in task(row, selected: false) } }
                    }
                }
                if unknown {
                    Toggle("I have time for the tasks without estimates", isOn: $confirmed)
                        .font(.subheadline).multilineTextAlignment(.leading)
                }
                if used > draft.minutes {
                    Text("That’s \(used - draft.minutes) minutes over. Move a task to later or change your time.")
                }
                Text("This sets your order in Flow for today. Dates and reminders stay the same.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Use this plan") { plan.accept(confirmedUnknown: confirmed) }
                    .padding(.horizontal, 24).frame(minHeight: 48)
                    .background(AppColors.accent, in: Capsule())
                    .foregroundStyle(AppColors.accentForeground)
                    .disabled(selected.isEmpty || used > draft.minutes || (unknown && !confirmed) || plan.expired)
                    .opacity(selected.isEmpty || used > draft.minutes || (unknown && !confirmed) || plan.expired ? 0.42 : 1)
                Button("Change time") { confirmed = false; plan.changeTime() }.frame(minHeight: 44)
            } else if plan.hasLocalWork {
                Text(PlanningSession.availability).font(AppFonts.prompt)
                DayPlanTimes(plan: plan)
            } else {
                Text("There are no open tasks to plan.")
            }
            Button("Back to conversation") { plan.resumeQuestions() }
                .font(.subheadline).frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private func task(_ row: DayPlan.Row, selected: Bool) -> some View {
        Button {
            confirmed = false
            plan.toggle(row)
        } label: {
            HStack {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.title)
                    if let timing = row.timing { Text(timing).font(.footnote).foregroundStyle(.secondary) }
                }
                Spacer()
                if let draft = plan.draft, draft.startOnly == row.id {
                    Text("Start · \(draft.workMinutes(row)) min").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text(row.estimate > 0 ? "\(row.estimate) min" : "No estimate")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityValue(selected ? "In today’s plan" : "Left for later")
    }
}

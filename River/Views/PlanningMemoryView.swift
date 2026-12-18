import SwiftUI
import SwiftData

struct PlanningMemoryView: View {
    // Rebuilding a navigation destination must not change its SwiftData predicates.
    @State private var openedAt = Date()

    var body: some View {
        PlanningMemoryList(openedAt: openedAt)
    }
}

private struct PlanningMemoryList: View {
    @Query private var entries: [JournalEntry]
    @Query(filter: #Predicate<JournalEntry> { $0.learnedGeneration != nil }, sort: \JournalEntry.createdAt, order: .reverse)
    private var statements: [JournalEntry]
    @Query private var tasks: [FocusTask]
    @Environment(\.modelContext) private var context
    @AppStorage(Introduction.offeredKey) private var introductionDismissed = false
    @State private var failed = false
    @AppStorage(LearningConsent.key) private var generation = ""
    @AppStorage(LearningConsent.nameKey) private var name = ""
    @AppStorage(LearningConsent.profileKey) private var profile = ""
    @State private var editingIntroduction = false
    @State private var showTasks = false
    @State private var showRecent = false
    @State private var now = Date()

    init(openedAt: Date) {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: openedAt) ?? openedAt
        let past = Date.distantPast
        _entries = Query(filter: #Predicate<JournalEntry> {
            $0.useForPlanning == true || ($0.useForPlanning == nil && $0.createdAt >= cutoff)
        }, sort: \JournalEntry.createdAt, order: .reverse)
        _tasks = Query(filter: #Predicate<FocusTask> {
            !$0.isCompleted || ($0.completedAt ?? past) >= cutoff
        }, sort: \FocusTask.createdAt, order: .reverse)
    }

    var body: some View {
        let learned = UUID(uuidString: generation) == nil ? [] : statements.filter { $0.learned(at: now, generation: generation) }
        let remembered = entries.filter { $0.useForPlanning == true && $0.planningEligible(at: now) }
            .sorted { ($0.memoryConfirmedAt ?? $0.createdAt) > ($1.memoryConfirmedAt ?? $1.createdAt) }
        let recent = entries.filter { $0.useForPlanning == nil && $0.planningEligible(at: now) }
        List {
            Section {
                Text("River shares these details with AI to help you plan. Reminders are separate.")
                    .foregroundStyle(.secondary).font(.subheadline).lineSpacing(3)
                    .listRowSeparator(.hidden)
                NavigationLink {
                    MemoryEditor(entry: nil)
                } label: {
                    Label("Remember something", systemImage: "plus")
                }
            }
            Section {
                PreferredNameField(name: $name)
                if PurchaseManager.shared.isPro {
                    Toggle("Show “Get to know me” in Stream", isOn: Binding(
                        get: { !introductionDismissed }, set: { introductionDismissed = !$0 }
                    ))
                }
                PersonalizationControl()
            } header: {
                Text("About you")
            } footer: {
                Text("Your name stays on this device. You can change or forget details below.")
            }
            StreamMemorySettings()
            if !profile.isEmpty {
                Section("Your introduction") {
                    Button { editingIntroduction = true } label: {
                        Text(profile).lineLimit(3)
                    }
                }
            }
            if !learned.isEmpty {
                Section("From conversations") {
                    ForEach(learned) { entry in
                        if let date = entry.learnedUntil {
                            link(entry, subtitle: (entry.learnedKind ?? "Context") + " · Until " + date.formatted(date: .abbreviated, time: .omitted))
                        }
                    }
                }
            }
            Section("You asked River to remember") {
                if remembered.isEmpty {
                    Text("Try a preference like “Keep mornings free for creative work.” You can also choose a thought in Thoughts.")
                        .font(.subheadline).foregroundStyle(.secondary).lineSpacing(3)
                }
                ForEach(remembered) { entry in
                    link(entry, subtitle: entry.planningKind.rawValue + (entry.memoryExpiresAt.map {
                        " · Until " + $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? " · Until you change it"))
                }
            }
            Section {
                DisclosureGroup("Recent thoughts (\(recent.count))", isExpanded: $showRecent) {
                    if recent.isEmpty { Text("No recent entries for planning.").foregroundStyle(.secondary) }
                    ForEach(recent) { entry in
                        link(entry, subtitle: entry.planningQuestion == nil ? entry.resolvedType.displayName : "Planning answer")
                    }
                }
                DisclosureGroup("Flow tasks (\(tasks.count))", isExpanded: $showTasks) {
                    if tasks.isEmpty { Text("No tasks for planning.").foregroundStyle(.secondary) }
                    ForEach(tasks) { task in
                        Toggle(isOn: Binding(get: { task.excludedFromPlanning != true }, set: { include in
                            let previous = task.excludedFromPlanning
                            task.excludedFromPlanning = !include
                            do { try context.save() }
                            catch { task.excludedFromPlanning = previous; failed = true }
                        })) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(task.title)
                                Text(task.isCompleted ? "Completed" : "Open").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityHint("Include in planning. Reminders stay unchanged.")
                    }
                }
            } header: {
                Text("Also available for planning")
            } footer: {
                Text("River can use open tasks and the last seven days of completions, decisions, reminders and planning answers. Turn off a task to leave it out of planning. Its reminder stays unchanged.")
                    .font(.footnote).lineSpacing(3)
            }
        }
        .riverSettingsList()
        .sheet(isPresented: $editingIntroduction) {
            NavigationStack {
                IntroductionReview(summary: profile, editing: true, facts: StreamMemory.shared.approvedFacts)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { editingIntroduction = false }
                        }
                    }
            }
        }
        .navigationTitle("What River remembers")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn’t save this change.", isPresented: $failed) {}
        .task {
            while !Task.isCancelled {
                now = Date()
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
            }
        }
    }

    private func link(_ entry: JournalEntry, subtitle: String) -> some View {
        NavigationLink {
            MemoryEditor(entry: entry)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(entry.learnedQuote ?? entry.planningText).lineLimit(3)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
        }
    }
}

struct MemoryEditor: View {
    let entry: JournalEntry?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var kind: MemoryKind
    @State private var wording: String
    @State private var lifetime: Lifetime
    @State private var failed = false
    @State private var confirmForget = false
    @State private var confirmReset = false

    private enum Lifetime: String {
        case keep = "Until I change it", today = "Today", week = "7 days", existing = "Keep current end"
    }

    init(entry: JournalEntry?) {
        self.entry = entry
        let learned = entry?.learned(at: Date(), generation: LearningConsent.current) == true
        _kind = State(initialValue: learned ? (entry?.learnedKind.flatMap(MemoryKind.init) ?? .context) : entry?.planningKind ?? .preference)
        _wording = State(initialValue: String(((learned ? entry?.learnedQuote : entry?.planningText) ?? "").prefix(400)))
        _lifetime = State(initialValue: (entry?.memoryExpiresAt ?? .distantPast) > Date() ? .existing : .keep)
    }

    private var clean: String { wording.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            Section {
                TextField("Keep mornings free for creative work", text: $wording, axis: .vertical)
                    .lineLimit(2...8)
                    .accessibilityLabel("Memory")
                Picker("Remember as", selection: $kind) {
                    ForEach(MemoryKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Use for", selection: $lifetime) {
                    Text("Today").tag(Lifetime.today)
                    Text("7 days").tag(Lifetime.week)
                    Text("Until I change it").tag(Lifetime.keep)
                    if let end = entry?.memoryExpiresAt, end > Date() {
                        Text("Until " + end.formatted(date: .abbreviated, time: .shortened)).tag(Lifetime.existing)
                    }
                }
            } header: {
                Text("What should River remember?")
            } footer: {
                Text(clean.count > 400 ? "Shorten this to 400 characters." :
                    entry == nil ? "This saves a thought. River can share the wording above with AI when you plan." :
                    "Only the planning wording changes. Your original thought stays intact.")
            }
            Section {
                Button(entry == nil ? "Save and remember" : "Save memory", action: save)
                    .disabled(clean.isEmpty || clean.count > 400)
            }
            if let entry {
                Section("Thoughts · " + entry.createdAt.formatted(date: .abbreviated, time: .omitted)) {
                    if let question = entry.planningQuestion { Text(question).foregroundStyle(.secondary) }
                    Text(entry.text).lineSpacing(3)
                }
                if entry.useForPlanning != false {
                    Button("Forget for planning", role: .destructive) { confirmForget = true }
                }
                if entry.useForPlanning != nil {
                    Button("Return to automatic") { confirmReset = true }
                }
            }
        }
        .riverSettingsList()
        .navigationTitle("Planning memory")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn’t save this change.", isPresented: $failed) {}
        .confirmationDialog("Return to automatic?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Return to automatic") { update(nil) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("River will remove any correction. If the original is a recent decision, reminder or planning answer, River may use it again for seven days from its creation.")
        }
        .confirmationDialog("Forget this for planning?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget for planning", role: .destructive) { update(false) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("River will remove any correction and leave this entry out of future planning. The original stays available to Ask River in Thoughts. Separate tasks and reminders stay unchanged.")
        }
    }

    private func update(_ enabled: Bool?) {
        guard let entry else { return }
        do {
            try entry.setMemory(enabled, in: context)
            dismiss()
        } catch { failed = true }
    }

    private func save() {
        let now = Date()
        let expiry: Date?
        switch lifetime {
        case .today: expiry = Calendar.current.dateInterval(of: .day, for: now)?.end
        case .week: expiry = Calendar.current.date(byAdding: .day, value: 7, to: now)
        case .keep: expiry = nil
        case .existing: expiry = entry?.memoryExpiresAt
        }
        guard lifetime == .keep || (expiry ?? .distantPast) > now else { failed = true; return }
        let note = entry ?? JournalEntry(text: clean, type: .reflection)
        if entry == nil { context.insert(note) }
        do {
            try note.setMemory(true, kind: kind, wording: clean, expires: expiry, now: now, in: context)
            dismiss()
        } catch {
            if entry == nil { context.delete(note) }
            failed = true
        }
    }
}

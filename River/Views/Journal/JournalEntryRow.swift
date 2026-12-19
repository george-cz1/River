import SwiftUI
import SwiftData

struct ThoughtDetail: View {
    let entry: JournalEntry
    let placement: ThoughtIndex.Placement
    let subjects: [String]
    let notes: [JournalEntry]
    let related: [JournalEntry]
    let tasks: [FocusTask]
    let jump: (ThoughtRoute) -> Void
    let resume: () -> Void
    let openTask: (UUID) -> Void
    @Environment(\.modelContext) private var context
    @State private var editing = false
    @State private var making = false
    @State private var failed = false
    @State private var previous: ThoughtEdit?
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(entry.createdAt.formatted(date: .long, time: .shortened))
                    .font(.footnote).foregroundStyle(.secondary)
                if let question = entry.planningQuestion {
                    Text(verbatim: question).foregroundStyle(.secondary)
                }
                Text(verbatim: entry.text).font(.title2).lineSpacing(7).textSelection(.enabled)
                Button { editing = true } label: {
                    HStack {
                        Text(verbatim: ((placement.subjects.isEmpty ? [ThoughtIndex.loose] : placement.subjects) +
                            [placement.kind.title]).joined(separator: " · "))
                        Image(systemName: "chevron.down").font(.caption)
                    }.font(.subheadline).foregroundStyle(.secondary).frame(minHeight: 44)
                }.accessibilityHint("Change subject or type")
                if let reason = placement.reason {
                    DisclosureGroup("Why here?") {
                        Text(verbatim: reason).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                    }.font(.subheadline).foregroundStyle(.secondary)
                }
                if let previous {
                    HStack {
                        Text("Changed for this thought.").font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Button("Undo") {
                            if previous.apply(to: entry, in: context) { self.previous = nil } else { failed = true }
                        }
                    }
                }
                Divider()
                action("Continue thinking", "waveform", resume)
                if let parent = entry.parentThoughtID, notes.contains(where: { $0.id == parent }) {
                    action("Original thought", "arrow.turn.up.left") { jump(.detail(parent)) }
                }
                ForEach(tasks) { task in
                    if task.isCompleted {
                        Label(task.title, systemImage: "checkmark.circle").foregroundStyle(.secondary)
                    } else {
                        action("View in Flow · " + task.title, "circle") { openTask(task.id) }
                    }
                }
                if tasks.isEmpty {
                    if making {
                        Text("What’s the first step?").font(.headline)
                        TextField("Task", text: $draft, axis: .vertical).focused($focused)
                            .lineLimit(1...6).padding(14).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                        HStack {
                            Button("Cancel") { making = false }
                            Spacer()
                            Button("Add to Flow", action: makeTask).fontWeight(.semibold)
                                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }.frame(minHeight: 44)
                    } else {
                        action("Make a task", "plus.circle") { draft = entry.text; making = true; focused = true }
                    }
                }
                if !related.isEmpty {
                    Text("Related thoughts").font(.headline).padding(.top, 14)
                    ForEach(related) { other in
                        Button { jump(.detail(other.id)) } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(verbatim: other.text).lineLimit(3).lineSpacing(3)
                                Text(other.createdAt, style: .date).font(.footnote).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Divider()
                    }
                }
                NavigationLink { MemoryEditor(entry: entry) } label: {
                    Label("Planning memory", systemImage: "bookmark").font(.subheadline).foregroundStyle(.secondary)
                        .frame(minHeight: 44)
                }
            }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(24)
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) {
            ThoughtEditor(entry: entry, current: placement, subjects: subjects) { previous = $0 }
        }
        .alert("Couldn’t save this change. Please try again.", isPresented: $failed) {}
    }

    private func action(_ text: String, _ icon: String, _ handler: @escaping () -> Void) -> some View {
        Button(action: handler) {
            HStack {
                Image(systemName: icon).frame(width: 22)
                Text(verbatim: text)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary).font(.caption)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func makeTask() {
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        do {
            let task = try entry.linkTask(title: title, in: context)
            making = false
            openTask(task.id)
        } catch { failed = true }
    }
}

struct ContinueThoughtView: View {
    @Query private var sources: [JournalEntry]
    init(id: UUID) {
        _sources = Query(filter: #Predicate<JournalEntry> { $0.id == id })
    }
    var body: some View {
        ScrollView {
            if let item = sources.first {
                VStack(alignment: .leading, spacing: 18) {
                    SubmittedWords(words: item.text)
                    Text("What would you like to add?").font(AppFonts.prompt)
                    if let subject = SharedSubjects.continuation(item) {
                        Text("Sending shares this thought and its subject (\(subject)) with River’s AI.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("Sending a reply shares this thought with River’s AI.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            } else { Text("This thought is no longer available.").foregroundStyle(.secondary) }
        }.scrollBounceBehavior(.basedOnSize)
    }
}

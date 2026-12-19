import SwiftUI

struct StreamMemorySettings: View {
    @AppStorage(StreamOpening.enabledKey) private var openings = true
    private let memory = StreamMemory.shared
    @State private var editing: StreamMemory.Entry?

    #if DEBUG
    @ViewBuilder private func subjectMatches(_ result: SubjectRecall.Result) -> some View {
        Text("Subject connections").bold()
        switch result {
        case .insufficient:
            Text("No clear subject in common.")
        case .ambiguous:
            Text("Several subjects could fit. Left unlinked.")
        case .linked(let links):
            ForEach(links) { link in
                if let entry = memory.entries.first(where: { $0.id == link.id && $0.expires > Date.now }),
                   let range = Range(link.subject, in: entry.words),
                   link.via == nil || memory.entries.contains(where: { $0.id == link.via && $0.expires > Date.now }) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: (link.via == nil ? "Mentions " : "Connected through ") + String(entry.words[range]))
                            .fontWeight(.medium)
                        Text(verbatim: entry.words)
                        if link.meaningAgrees { Text("Also among the closest by meaning").foregroundStyle(.secondary) }
                    }
                }
            }
        }
    }

    private func excerpt(_ id: UUID) -> Text {
        Text(verbatim: memory.entries.first { $0.id == id && $0.expires > Date.now }?.words ?? "No longer available")
    }
    #endif

    var body: some View {
        Section {
            Toggle("Start Stream with a question", isOn: $openings)
            if memory.storageError {
                Text("Couldn’t update conversation memory on this device.").foregroundStyle(.secondary)
            }
            #if DEBUG
            if let token = memory.generation, !memory.storageError {
                NavigationLink("Test memory recall · Debug") { RecallReviewView(token: token) }
                NavigationLink("Memory summary · Debug") { MemoryDigestView() }
            }
            if memory.generation != nil, !memory.storageError, let snapshot = memory.comparison.latest {
                DisclosureGroup("Compare recall · Debug") {
                    if let outcome = snapshot.outcome {
                        Text(outcome).bold()
                        Text("\(snapshot.shortlist.count) candidates · \(snapshot.selected.count) selected")
                        if snapshot.usedDialogue { Text("Searched using the conversation") }
                        if let ms = snapshot.selectorMilliseconds {
                            Text("Local search \(snapshot.milliseconds) ms · Selector \(ms) ms")
                        }
                        ForEach(snapshot.shortlist, id: \.self) { id in
                            VStack(alignment: .leading, spacing: 4) {
                                excerpt(id)
                                Text((snapshot.reasons[id] ?? []).joined(separator: " · "))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if !snapshot.selected.isEmpty { Text("Selected for the reply").bold() }
                        ForEach(snapshot.selected, id: \.self) { id in excerpt(id) }
                    } else {
                        Text("Latest eligible message. Only the original matches inform the reply.")
                    }
                    Text("Original matches").bold()
                    if snapshot.current.isEmpty { Text("No matches") }
                    ForEach(snapshot.current, id: \.self) { id in
                        excerpt(id)
                    }
                    subjectMatches(snapshot.subjects)
                    Text("Closest by meaning · On device").bold()
                    switch snapshot.semantic {
                    case .noCandidates:
                        Text("No older excerpts to compare.")
                    case .unavailable:
                        Text("No compatible language model or excerpts for this message.")
                    case let .ranked(matches, compared):
                        ForEach(matches) { match in
                            VStack(alignment: .leading) {
                                excerpt(match.id)
                                Text("Similarity \(match.score, specifier: "%.3f")").foregroundStyle(.secondary)
                            }
                        }
                        Text("Compared \(compared) of \(snapshot.eligible) excerpts. Local checks took \(snapshot.milliseconds) ms. Even weak matches appear here.")
                    }
                }
                .font(.footnote)
            }
            #endif
            ForEach(memory.entries.filter { $0.fromProfile != true }) { item in
                Button { editing = item } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.words).lineLimit(3)
                        Text(item.kind.rawValue.capitalized + " · Until " + item.expires.formatted(date: .abbreviated, time: .omitted))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Stream")
        } footer: {
            Text("Edit or forget an excerpt here. River keeps up to 60 for 30 days on this device.")
        }
        .onAppear { memory.prune() }
        .sheet(item: $editing) { MemoryDetail(item: $0) }
    }
}

struct MemoryPicker: View {
    let select: (UUID) -> Void
    private let memory = StreamMemory.shared
    var body: some View {
        Menu {
            ForEach(memory.entries) { item in
                Button(item.words) { select(item.id) }
            }
        } label: {
            Label("Pick up a conversation", systemImage: "bubble.left.and.bubble.right")
                .font(.subheadline).frame(minHeight: 44)
        }
        .onAppear { memory.prune() }
    }
}

struct MemoryFootnote: View {
    let id: UUID
    let recalled: [UUID]
    private let memory = StreamMemory.shared
    @State private var expanded = false
    @State private var editing: StreamMemory.Entry?

    var body: some View {
        let saved = memory.entries.first { $0.id == id }
        let shared = memory.entries.filter { recalled.contains($0.id) }
        VStack(alignment: .leading, spacing: 6) {
            if let saved, shared.isEmpty {
                Button { editing = saved } label: {
                    Label("Remembered for 30 days", systemImage: "bookmark").frame(minHeight: 44)
                }
            } else if !shared.isEmpty {
                DisclosureGroup("Conversation memory", isExpanded: $expanded) {
                    ForEach(shared) { item in
                        Button { editing = item } label: {
                            Text(item.words).multilineTextAlignment(.leading).frame(minHeight: 44)
                        }
                    }
                    if let saved {
                        Button("Review new memory") { editing = saved }.frame(minHeight: 44)
                    }
                }
            }
        }.font(.footnote).foregroundStyle(.secondary)
        .sheet(item: $editing) { MemoryDetail(item: $0) }
    }
}

private struct MemoryDetail: View {
    let item: StreamMemory.Entry
    @State private var words: String
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false
    private let memory = StreamMemory.shared

    init(item: StreamMemory.Entry) {
        self.item = item
        _words = State(initialValue: item.words)
    }

    var body: some View {
        NavigationStack {
            if item.fromProfile == true {
                IntroductionReview(summary: UserDefaults.standard.string(forKey: Introduction.profileKey) ?? "",
                                   editing: true, facts: memory.approvedFacts)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            } else {
                temporaryDetail
            }
        }
    }

    private var temporaryDetail: some View {
        Form {
            Section("Your words") {
                if item.overrides != nil { Text(verbatim: words) }
                else { TextField("Memory", text: $words, axis: .vertical).lineLimit(2...12) }
            }
            if let question = item.question, words == item.words {
                Section("River asked") { Text(question) }
            }
            Section {
                Button(item.overrides == nil ? "Forget this memory" : "End this exception", role: .destructive) {
                    if memory.forget(item.id) { dismiss() } else { failed = true }
                }
            } footer: {
                Text("Remembered until " + item.expires.formatted(date: .abbreviated, time: .omitted) +
                     ". Changes affect future conversations. The original thought stays as it was.")
            }
        }
        .navigationTitle("Conversation memory").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    if memory.edit(item.id, words: words) { dismiss() } else { failed = true }
                }.disabled(words == item.words || words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || words.count > 320)
            }
        }
        .alert("Couldn’t update this memory.", isPresented: $failed) {}
    }
}

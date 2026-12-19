import UserNotifications
import SwiftUI
import SwiftData

/// While the user is capturing something else, keep earlier results reachable without
/// interrupting the new capture. Each row points to one recording or text submission.
struct CaptureUpdates: View {
    let captures: StreamCaptures
    var expanded = false
    let open: (UUID) -> Void

    var body: some View {
        let ids = captures.updates.filter { expanded || !captures.closed.contains($0) }
        if !ids.isEmpty {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(ids, id: \.self) { id in
                        Button { open(id) } label: {
                            HStack {
                                let receipt = captures.receipts[id]
                                let preview = captures.previews[id]
                                let failed = captures.failed.contains(id)
                                if failed { Image(systemName: "exclamationmark.circle") }
                                VStack(alignment: .leading, spacing: 3) {
                                    let words = (expanded || failed) ? (receipt?.original ?? preview?.words) : nil
                                    Text(words ?? receipt?.summary ?? (preview?.words == nil ? preview?.recordingLabel : nil) ?? "Saved on this phone")
                                        .lineLimit(1)
                                    if failed {
                                        Text(captures.failureMessage(for: id)).foregroundStyle(.secondary)
                                    } else if let receipt, words != nil {
                                        Text(receipt.summary).font(.footnote).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if let time = receipt?.savedAt ?? preview?.time {
                                    Text(time, style: .time).font(.footnote).foregroundStyle(.secondary)
                                }
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .contextMenu {
                            if expanded, captures.receipts[id] != nil {
                                Button("Remove preview", systemImage: "xmark") { captures.dismiss(id) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 26)
            }
            .frame(height: expanded ? nil : (ids.count == 1 ? 58 : 108))
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

extension StreamCaptures.Receipt {
    var summary: String {
        if let filing { return filing.message }
        if let proposal { return proposal.button + "?" }
        if planningRequest { return "Plan my day" }
        if reply != nil && isEmpty { return isIntroduction ? "Get to know me" : "River replied" }
        var parts = [String]()
        if !tasks.isEmpty { parts.append("\(tasks.count) in Flow") }
        if !notes.isEmpty { parts.append("\(notes.count) in Thoughts") }
        return parts.joined(separator: " · ")
    }
}

struct ReleaseView: View {
    let id: UUID
    @State private var showSettings = false
    #if DEBUG
    @State private var reviewMemory = false
    #endif
    let captures: StreamCaptures
    let question: String?
    let onDiscard: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let earlier = captures.exchanges(before: captures.parents[id])
                    if !earlier.isEmpty {
                        ForEach(earlier.indices, id: \.self) { index in
                            SubmittedWords(words: earlier[index].person)
                            Text(verbatim: earlier[index].river).font(.body).lineSpacing(3)
                        }
                        Divider()
                    }
                    let preview = captures.previews[id]
                    if captures.reviews.contains(id) {
                        TranscriptReview(id: id, captures: captures, onDiscard: onDiscard, original: preview?.words ?? "")
                    } else if let words = captures.receipts[id]?.original ?? preview?.words {
                        SubmittedWords(words: words)
                            #if DEBUG
                            .contextMenu {
                                if let receipt = captures.receipts[id], !receipt.isIntroduction,
                                   let token = receipt.retrievalToken, token == StreamMemory.shared.generation,
                                   StreamMemory.permitsMemory(words) {
                                    Button("Test memory recall · Debug", systemImage: "magnifyingglass") {
                                        reviewMemory = true
                                    }
                                }
                            }
                            #endif
                    }
                    if let result = captures.receipts[id] {
                        ConfirmationView(saved: result, inline: true, scroll: proxy) {}
                        if let change = result.memoryChange, StreamMemory.shared.canApply(change) {
                            MemoryChangeReview(change: change) { accept in
                                captures.decideMemory(result.id, accept: accept, in: context.container)
                            }
                        }
                        if let outcome = result.memoryOutcome {
                            Text(outcome).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if result.memoryChange == nil && !result.isIntroduction && result.reply != nil && result.proposal == nil && result.editedTask == nil && result.hoursZone == nil {
                            MemoryFootnote(id: result.id, recalled: result.recalled)
                        }
                        if let question, result.reply != question {
                            Text(question).font(.title3).lineSpacing(4).accessibilityAddTraits(.isHeader)
                        }
                    } else if captures.failed.contains(id) && !captures.reviews.contains(id) {
                        VStack(alignment: .leading, spacing: 10) {
                            let reason = captures.failureReasons[id]
                            let audio = captures.recoveryFile(for: id)?.pathExtension == "m4a"
                            Text(captures.failureMessage(for: id)).font(AppFonts.prompt)
                            Text(audio ? "Your recording is saved on this phone." : "Your words are saved on this phone.")
                                .font(.subheadline)
                            if let reason {
                                Text(reason.rawValue).font(.subheadline).foregroundStyle(.secondary)
                            }
                            if reason == .access {
                                Button("Open Settings") { showSettings = true }
                                    .buttonStyle(ReceiptAction())
                            }
                            if reason != .tooLong {
                                Button("Try again") { captures.retry(id, in: context.container) }
                                    .frame(minHeight: 44)
                            }
                            if let file = captures.recoveryFile(for: id) {
                                ShareLink(item: file) {
                                    Label(file.pathExtension == "txt" ? "Export text" : "Export audio",
                                          systemImage: "square.and.arrow.up")
                                }
                                .frame(minHeight: 44)
                            }
                        }
                    }
                }
                .frame(maxWidth: 550, alignment: .leading)
                .padding(.horizontal, 28).padding(.vertical, 18)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(captures.parents[id] == nil ? .top : .bottom)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        #if DEBUG
        .sheet(isPresented: $reviewMemory) {
            NavigationStack {
                if let receipt = captures.receipts[id], let words = receipt.original,
                   let token = receipt.retrievalToken, token == StreamMemory.shared.generation {
                    RecallReviewView(token: token, words: words, before: receipt.savedAt, excluding: id)
                        .toolbar { Button("Done") { reviewMemory = false } }
                }
            }
        }
        #endif
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: captures.receipts[id] != nil)
    }
}

private struct TranscriptReview: View {
    let id: UUID
    let captures: StreamCaptures
    let onDiscard: () -> Void
    let original: String
    @State private var correction: String?
    @State private var confirmDiscard = false
    @State private var saveFailed = false
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Did I hear that right?").font(.title2)
            Text("Check the words before I save anything in Flow or Thoughts.")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 4) {
                TextField("Your words", text: Binding(get: { correction ?? original }, set: { correction = $0 }), axis: .vertical)
                    .lineLimit(2...7).padding(.vertical, 14)
                    .accessibilityLabel("Edit transcript")
                let empty = (correction ?? original).isEmpty
                Button {
                    correction = empty ? nil : ""
                } label: {
                    Image(systemName: empty ? "arrow.uturn.backward" : "xmark.circle.fill")
                        .foregroundStyle(.secondary).frame(width: 44, height: 44)
                }.accessibilityLabel(empty ? "Restore transcript" : "Clear transcript")
            }.padding(.leading, 14).background(AppColors.surface, in: RoundedRectangle(cornerRadius: 16))
            Button("Use these words") {
                do { try captures.approve(id, words: correction ?? original, in: context.container) }
                catch { saveFailed = true }
            }.buttonStyle(ReceiptAction())
                .disabled((correction ?? original).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if let audio = captures.recording(id) {
                Button("Transcribe again") {
                    do { try captures.retryAudio(id, in: context.container) }
                    catch { saveFailed = true }
                }.frame(minHeight: 44)
                ShareLink("Export recording", item: audio).frame(minHeight: 44)
            }
            Button("Discard", role: .destructive) { confirmDiscard = true }.frame(minHeight: 44)
        }
        .confirmationDialog("Discard these words and the recording?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard recording", role: .destructive) {
                do { try captures.discardReview(id); onDiscard() }
                catch { saveFailed = true }
            }
        }
        .alert("Couldn’t update this thought. Please try again.", isPresented: $saveFailed) {}
    }
}

struct SubmittedWords: View {
    let words: String
    @State private var expanded = false

    @State private var fullHeight: CGFloat = 0
    @State private var previewHeight: CGFloat = 0

    var body: some View {
        let text = Text(verbatim: words).font(.body).lineSpacing(3).foregroundStyle(.secondary)
        VStack(alignment: .leading, spacing: 0) {
            text.lineLimit(expanded ? nil : 4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    text.fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                        .hidden()
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { previewHeight = $0 }
            if expanded || (previewHeight > 0 && fullHeight > previewHeight + 1) {
                Button(expanded ? "Show less" : "Show all") { expanded.toggle() }
                    .font(.subheadline).frame(minHeight: 44)
            }
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) {
            Capsule().fill(Color.secondary.opacity(0.32)).frame(width: 2)
        }
        .accessibilityElement(children: .contain)
    }
}

struct ReceiptAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, 32)
            .frame(minWidth: 148, minHeight: 50)
            .foregroundStyle(AppColors.accentForeground)
            .background(AppColors.accent, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The receipt is a view of saved records. A change to one reminder updates only its task.
struct ConfirmationView: View {
    let saved: StreamCaptures.Receipt
    let inline: Bool
    let scroll: ScrollViewProxy?
    let onDismiss: () -> Void
    @Query private var tasks: [FocusTask]
    @Query private var notes: [JournalEntry]
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editingReminder: UUID?
    @State private var undoFailed = false
    @State private var confirmUndo = false
    @AccessibilityFocusState private var focusTitle: Bool

    init(saved: StreamCaptures.Receipt, inline: Bool = false, scroll: ScrollViewProxy? = nil, onDismiss: @escaping () -> Void) {
        self.scroll = scroll
        self.inline = inline
        self.saved = saved
        self.onDismiss = onDismiss
        let taskIDs = saved.tasks
        let noteIDs = saved.notes
        _tasks = Query(filter: #Predicate<FocusTask> { taskIDs.contains($0.id) })
        _notes = Query(filter: #Predicate<JournalEntry> { noteIDs.contains($0.id) })
    }

    private var canUndo: Bool {
        guard saved.filing == nil, !saved.isEmpty, saved.original != nil, tasks.count == saved.tasks.count, notes.count == saved.notes.count else { return false }
        return !tasks.contains { $0.streamCaptureID != saved.id || $0.isCompleted || TaskReminders.shared.pending[$0.id] != nil || TaskReminders.shared.busy.contains($0.id) }
            && !notes.contains { $0.userOverriddenType != nil || $0.useForPlanning != nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let scroll {
                trackedContent(scroll)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        trackedContent(proxy)
                            .padding(.horizontal, 28).padding(.vertical, 22)
                    }.scrollBounceBehavior(.basedOnSize)
                }
                receiptFooter
            }
        }
        .onAppear { if !inline { focusTitle = true } }
        #if DEBUG
        .onAppear {
            guard let id = saved.traceID else { return }
            var lines = [String]()
            if let original = saved.original { lines.append(original) }
            if let response { lines.append(response) }
            if let question = saved.nextIntroduction?.prompt, question != response { lines.append(question) }
            if !notes.isEmpty { lines.append("Saved in Thoughts") }
            if !tasks.isEmpty { lines.append("Saved in Flow") }
            for taskID in saved.tasks {
                guard let task = tasks.first(where: { $0.id == taskID }), !repeatsInput(task) else { continue }
                lines.append(task.title)
                if let detail = task.timingContext { lines.append(detail) }
            }
            ConversationHistory.shared.shown(id, lines)
        }
        #endif
        .confirmationDialog("Keep only the original thought in Thoughts?", isPresented: $confirmUndo, titleVisibility: .visible) {
            Button("Keep original only", role: .destructive) {
                do { try StreamCaptures.shared.undo(saved, in: context.container) }
                catch { undoFailed = true }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your original words will replace these tasks and notes.")
        }
        .alert("Couldn’t undo this change. Your items are still saved.", isPresented: $undoFailed) {}
    }

    private func trackedContent(_ proxy: ScrollViewProxy) -> some View {
        receiptContent
            .onChange(of: editingReminder) { _, id in
                if let id { proxy.scrollTo(id, anchor: .top) }
            }
            .onPreferenceChange(ExpandedReminder.self) { id in
                if let id {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                        proxy.scrollTo(id, anchor: .top)
                    }
                }
            }
    }

    private var venting: Bool { notes.contains { $0.resolvedType == .venting } }

    private var response: String? {
        if let reply = saved.reply { return reply }
        guard inline, venting, let line = saved.acknowledgement?.trimmingCharacters(in: .whitespacesAndNewlines),
              line.count <= 160, !line.contains(where: \.isNewline),
              ["that sounds ", "it sounds ", "i hear ", "that must ", "that’s ", "that's ", "it makes sense "].contains(where: line.lowercased().hasPrefix),
              !["?", "http", "you should", "you could", "try ", "i’ll", "i'll", "i have", "i’ve", "i've", "remind", "saved", "scheduled"].contains(where: line.localizedCaseInsensitiveContains),
              !matchesOriginal(line) else { return nil }
        return line
    }

    private func matchesOriginal(_ text: String) -> Bool {
        guard inline, let original = saved.original else { return false }
        return SmartReminderPolicy.normalized(original) == SmartReminderPolicy.normalized(text)
    }

    private var receiptContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !inline {
                Text("Here’s what I saved").font(AppFonts.prompt)
                    .accessibilityAddTraits(.isHeader).accessibilityFocused($focusTitle)
                if let original = saved.original { SubmittedWords(words: original) }
            }
            if let response {
                Text(verbatim: response).font(.title3).lineSpacing(4)
                    .accessibilityLabel("River. " + response).textSelection(.enabled)
            }
            if let notice = saved.filingNotice { Text(notice).foregroundStyle(.secondary) }
            if let filing = saved.filing {
                VStack(alignment: .leading, spacing: 4) {
                    Label(filing.message, systemImage: "folder")
                    Button("Undo filing") {
                        do { try StreamCaptures.shared.undoFiling(saved.id, in: context.container) }
                        catch { undoFailed = true }
                    }.frame(minHeight: 44)
                }.font(.subheadline)
            }
            if let hours = saved.proposedHours {
                HStack(spacing: 22) {
                    Button(hours.busy ? "Keep clear" : "Use these hours") {
                        StreamCaptures.shared.decideHours(saved.id, accept: true)
                    }
                    Button("Leave it") { StreamCaptures.shared.decideHours(saved.id, accept: false) }
                        .foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
            }
            if let proposal = saved.proposal {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 20) { decisions(proposal) }
                    VStack(alignment: .leading) { decisions(proposal) }
                }
                .disabled(StreamCaptures.shared.applying.contains(saved.id))
            }
            if inline && (!notes.isEmpty || !tasks.isEmpty) { Divider() }
            if !notes.isEmpty {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionTitle("Thoughts", symbol: "book", options: true)
                        ForEach(saved.notes, id: \.self) { id in
                            if let note = notes.first(where: { $0.id == id }) {
                                VStack(alignment: .leading, spacing: 4) {
                                    if let question = note.planningQuestion {
                                        Text(question).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    if !note.text.isEmpty {
                                        Text(note.text).lineSpacing(4).textSelection(.enabled)
                                    }
                                    if let id = note.projectRecordID, let name = saved.filing?.names[id] {
                                        Label(name, systemImage: "folder").font(.caption).foregroundStyle(.secondary)
                                    }
                                    ReceiptMemory(note: note, suggestion: tasks.isEmpty && !venting ? saved.suggestions[note.id] : nil)
                                }
                            }
                        }
                    }
                } label: {
                    Label(notes.count == 1 ? "Saved in Thoughts" : "\(notes.count) notes in Thoughts", systemImage: "book")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if !tasks.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(inline ? "Saved in Flow" : "Flow", symbol: "list.bullet", options: notes.isEmpty)
                    if let effort = FocusTask.totalEffort(tasks) {
                        Text(effort).font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(saved.tasks, id: \.self) { id in
                        if let task = tasks.first(where: { $0.id == id }) {
                            taskRow(task).id(task.id)
                            if let id = task.projectRecordID, let name = saved.filing?.names[id] {
                                Label(name, systemImage: "folder").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if tasks.count < saved.tasks.count || notes.count < saved.notes.count {
                Text("Some items are no longer available.").font(.footnote).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func decisions(_ proposal: StreamCaptures.Proposal) -> some View {
        Button(proposal.button, role: proposal.action == .delete ? .destructive : nil) {
            Task { await StreamCaptures.shared.decide(saved.id, accept: true, in: context.container) }
        }
        .fontWeight(.medium)
        .padding(.horizontal, 18).frame(minHeight: 44)
        .background(AppColors.surface, in: Capsule())
        .accessibilityIdentifier("stream.edit.confirm")
        Button("Leave it") {
            Task { await StreamCaptures.shared.decide(saved.id, accept: false, in: context.container) }
        }.frame(minHeight: 44)
    }

    private var receiptFooter: some View {
        VStack(spacing: 2) {
            Button("Done", action: onDismiss).buttonStyle(ReceiptAction())
            if canUndo {
                Button("Undo sorting") { confirmUndo = true }
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(minHeight: 44)
            }
        }
        .padding(.vertical, 10)
    }

    private func sectionTitle(_ title: String, symbol: String, options: Bool) -> some View {
        HStack {
            Label(title, systemImage: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            if inline && options && canUndo && !(tasks.isEmpty && notes.count == 1 && matchesOriginal(notes[0].text)) {
                Spacer()
                Menu {
                    Button("Keep only my original words in Thoughts", systemImage: "arrow.uturn.backward") {
                        confirmUndo = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Thought options")
                .padding(.vertical, -10)
            }
        }
    }

    private var questionID: UUID? {
        saved.tasks.first { id in
            tasks.contains { $0.id == id && !$0.isCompleted && $0.timingPhrase != nil }
        }
    }

    private func repeatsInput(_ task: FocusTask) -> Bool {
        task.timingAnchor == nil && saved.reply != nil && tasks.count == 1 && notes.isEmpty && !task.isCompleted &&
            (matchesOriginal(task.title) || matchesOriginal(task.title + " " + (task.timingPhrase ?? "")))
    }

    private func taskRow(_ task: FocusTask) -> some View {
        let same = repeatsInput(task)
        return VStack(alignment: .leading, spacing: 4) {
            if !same {
                Text(task.title).font(.body.weight(.medium)).strikethrough(task.isCompleted)
                if let timing = task.timingContext {
                    Text(timing).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if !task.isCompleted {
                if let effort = task.effortSummary {
                    Text(effort).font(.subheadline).foregroundStyle(.secondary)
                }
                if let reason = task.blockedReason(in: tasks) {
                    Text(reason).font(.subheadline).foregroundStyle(.secondary)
                }
                TaskReminderButton(task: task, editingID: $editingReminder, fromStream: true,
                                   askWhen: task.id == questionID)
                    #if DEBUG
                    .environment(\.conversationTrace, saved.traceID)
                    #endif
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

private struct MemoryChangeReview: View {
    let change: StreamMemory.Change
    let decide: (Bool) -> Void

    private var title: String {
        switch change.action {
        case .forget: "Forget this memory?"
        case .retire: "Stop treating this as current?"
        case .today: "Change this for today?"
        case .thisWeek: "Change this for this week?"
        case .replace, .merge: "Update what I remember?"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(verbatim: change.target.words).foregroundStyle(.secondary)
            if let next = change.replacement { Text(verbatim: next) }
            if let end = change.until {
                Text("Your usual routine returns " + end.formatted(date: .abbreviated, time: .shortened) + ".")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if change.replacement == nil {
                Text("Your tasks and original thoughts will stay.").font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 24) {
                Button(change.action == .forget ? "Forget" : change.action == .retire ? "Stop using" : "Update memory") { decide(true) }
                    .fontWeight(.medium).frame(minHeight: 44)
                Button("Keep as is") { decide(false) }.foregroundStyle(.secondary).frame(minHeight: 44)
            }.buttonStyle(.plain)
        }.padding(.vertical, 6)
    }
}

/// A live view of committed records. Never reconstruct counts or alerts from model text.
struct GuidedDumpView: View {
    let dump: GuidedDump
    let name: String
    let captures: StreamCaptures
    let speaking: Bool
    let frozenQuestion: String?
    let continueDump: () -> Void
    let plan: () -> Void
    let showWeek: () -> Void
    @AppStorage(FlowSchedule.key) private var savedSchedule = Data()
    @AppStorage(ScheduleWindow.key) private var hours = Data()
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]
    @State private var expanded = false
    @State private var detail: UUID?
    @State private var editingReminder: UUID?
    @Query private var tasks: [FocusTask]
    @Query private var notes: [JournalEntry]

    init(dump: GuidedDump, name: String, captures: StreamCaptures, speaking: Bool,
         frozenQuestion: String?, continueDump: @escaping () -> Void, plan: @escaping () -> Void,
         showWeek: @escaping () -> Void) {
        self.dump = dump
        self.name = name
        self.captures = captures
        self.speaking = speaking
        self.frozenQuestion = frozenQuestion
        self.continueDump = continueDump
        self.plan = plan
        self.showWeek = showWeek
        let ids: [UUID?] = dump.ids.map { $0 }
        _tasks = Query(filter: #Predicate<FocusTask> { ids.contains($0.streamCaptureID) },
                       sort: \FocusTask.sortOrder)
        _notes = Query(filter: #Predicate<JournalEntry> { ids.contains($0.streamCaptureID) },
                       sort: \JournalEntry.createdAt)
    }

    private var latest: StreamCaptures.Receipt? { dump.ids.last.flatMap { captures.receipts[$0] } }
    private var totalCaptured: Int { tasks.count + notes.count }
    private var countLabel: String {
        var parts = [String]()
        if !tasks.isEmpty { parts.append(tasks.count == 1 ? "1 task" : "\(tasks.count) tasks") }
        if !notes.isEmpty { parts.append(notes.count == 1 ? "1 thought" : "\(notes.count) thoughts") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var invitation: some View {
        if dump.requestID != nil {
            ProgressView().accessibilityLabel("Preparing a prompt")
        } else if dump.failed == true {
            Text("Couldn’t get a prompt. You can still speak or type.").foregroundStyle(.secondary)
            Button("Try again", action: continueDump).frame(minHeight: 44)
        } else if let line = dump.line, !line.isEmpty {
            Text(verbatim: GuidedDump.display(line, name: name)).font(AppFonts.prompt).accessibilityAddTraits(.isHeader)
                .onAppear {
                    #if DEBUG
                    ConversationHistory.shared.shown(dump.trace, [line])
                    #endif
                }.id(dump.trace ?? dump.ids.last)
        }
    }

    var body: some View {
        Group {
            if let detail, !speaking, captures.updates.contains(detail) {
                VStack {
                    Button("Back to your thoughts") { self.detail = nil }.frame(minHeight: 44)
                    ReleaseView(id: detail, captures: captures, question: nil) { self.detail = nil }.id(detail)
                }
            } else if dump.ids.isEmpty || speaking {
                ScrollView {
                    VStack(spacing: 18) {
                        if speaking {
                            if let frozenQuestion { Text(verbatim: GuidedDump.display(frozenQuestion, name: name)).font(AppFonts.prompt) }
                        } else {
                            invitation
                        }
                    }.multilineTextAlignment(.center).padding(26).frame(maxWidth: 520)
                }.defaultScrollAnchor(.center).scrollBounceBehavior(.basedOnSize)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if dump.reviewing {
                            Text(totalCaptured == 0 ? "Review" : "What River kept").font(AppFonts.prompt).accessibilityAddTraits(.isHeader)
                            if !countLabel.isEmpty {
                                Text(countLabel).font(.subheadline).foregroundStyle(.secondary)
                            }
                        } else if let id = dump.ids.last, let words = latest?.original ?? captures.previews[id]?.words {
                            SubmittedWords(words: words)
                        }
                        outstanding
                        invitation
                        if dump.reviewing && !tasks.isEmpty {
                            Button(action: showWeek) {
                                Label("See my week", systemImage: "calendar")
                                    .font(.body.weight(.medium))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .foregroundStyle(AppColors.accentForeground)
                                    .background(AppColors.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("guided-see-week")
                        }
                        TimelineView(.everyMinute) { tick in
                            VStack(alignment: .leading, spacing: 16) {
                                savedItems(at: tick.date)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if dump.reviewing {
                            Button("Keep talking", action: continueDump).frame(minHeight: 44)
                            if !tasks.isEmpty {
                                Button("Plan my day", action: plan)
                                    .frame(minHeight: 44)
                                    .foregroundStyle(AppColors.accent)
                            }
                        }
                    }
                    .frame(maxWidth: 550, alignment: .leading)
                    .padding(.horizontal, 26).padding(.vertical, 18)
                    .frame(maxWidth: .infinity)
                }.scrollBounceBehavior(.basedOnSize)
                .id(dump.reviewing ? nil : dump.ids.last)
            }
        }
        .onChange(of: dump.ids.last) { _, _ in detail = nil; expanded = false; editingReminder = nil }
        .onChange(of: dump.reviewing) { _, _ in detail = nil; expanded = false }
    }

    @ViewBuilder private var outstanding: some View {
        ForEach(dump.ids, id: \.self) { id in
            let result = captures.receipts[id]
            if captures.failed.contains(id) {
                Button(captures.reviews.contains(id) ? "Check your words" : "Needs attention · Review") {
                    detail = id
                }.frame(minHeight: 44)
            } else if captures.stages[id] != nil && dump.reviewing {
                Text("Saved on this phone · Still being sorted").font(.subheadline)
            } else if result?.planningRequest == true {
                Button("Continue to planning", action: plan).frame(minHeight: 44)
            } else if result?.proposal != nil || result?.proposedHours != nil || result?.memoryChange != nil {
                Button(result?.reply ?? "Review a change") { detail = id }.frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder private func savedItems(at now: Date) -> some View {
        let schedule = FlowSchedule.read(savedSchedule, hours: hours, now: now)
        let plan = schedule?.remaining(tasks: openTasks, now: now)
        let blocks = Dictionary((plan?.blocks ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        if dump.reviewing || expanded {
            records(blocks)
        } else if !countLabel.isEmpty {
            Button { expanded = true } label: {
                Label(countLabel, systemImage: "chevron.down").frame(minHeight: 44)
            }.font(.subheadline)
            if let id = dump.ids.last {
                ForEach(tasks.filter { $0.streamCaptureID == id }) { task in
                    taskRow(task, block: blocks[task.id])
                }
                ForEach(notes.filter { $0.streamCaptureID == id }) { note in
                    Text("Thoughts · " + note.resolvedType.displayName).font(.subheadline).foregroundStyle(.secondary)
                    Text(verbatim: note.text)
                }
            }
        }
    }

    @ViewBuilder private func records(_ blocks: [UUID: WeekSchedule.Block]) -> some View {
        if !dump.reviewing {
            Button("Hide saved items") { expanded = false }.frame(minHeight: 44)
        }
        if !tasks.isEmpty {
            Text("Flow · \(tasks.count)").font(.headline)
            ForEach(tasks) { task in taskRow(task, block: blocks[task.id]) }
        }
        if !notes.isEmpty {
            Text("Thoughts · \(notes.count)").font(.headline)
            ForEach(notes) { note in
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.resolvedType.displayName).font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: note.text).textSelection(.enabled)
                }
            }
        }
        let turns = dump.ids.filter { captures.receipts[$0]?.original != nil && captures.updates.contains($0) }
        if !turns.isEmpty {
            DisclosureGroup("Review your words") {
                ForEach(turns, id: \.self) { id in
                    Button { detail = id } label: {
                        Text(verbatim: captures.receipts[id]?.original ?? "").lineLimit(2)
                            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                }
            }.font(.subheadline)
        }
    }

    private func taskRow(_ task: FocusTask, block: WeekSchedule.Block?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: task.title).strikethrough(task.isCompleted)
            if let timing = task.timingContext { Text(timing).font(.caption).foregroundStyle(.secondary) }
            if !task.isCompleted {
                let reminders = TaskReminders.shared
                Group {
                    if let wait = task.waitingFor {
                        Text("Waiting for " + wait)
                    } else if task.excludedFromPlanning == true {
                        Text("Outside planning")
                    } else if let block {
                        Text("Work time · " + block.start.formatted(date: .abbreviated, time: .shortened)
                             + (block.conditional ? " · After earlier steps" : ""))
                    } else if task.isProjectGoal && openTasks.contains(where: { $0.projectID == task.id && $0.isProjectStep }) {
                        Text("See individual steps for times")
                    } else {
                        Text("Needs a time")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                if task.timingPhrase != nil, let authorization = reminders.authorization,
                   reminders.next(task.id) == nil, !reminders.busy.contains(task.id) {
                    Text(reminders.allowed || authorization == .notDetermined
                         ? "No reminder set" : "Notifications are off. No reminder set.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                TaskReminderButton(task: task, editingID: $editingReminder, fromStream: true,
                                   askWhen: task.timingPhrase != nil)
            }
        }
    }
}

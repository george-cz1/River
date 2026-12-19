import SwiftUI
import SwiftData

/// A single decision for automatic personalization. Existing permission tokens
/// still bind queued recordings and focus sessions to the time of acceptance.
@MainActor enum Personalization {
    static let key = "river.personalization.v1"
    static var enabled: Bool { UserDefaults.standard.string(forKey: key) == "on" }

    static func accept() {
        let defaults = UserDefaults.standard
        if LearningConsent.current == nil {
            defaults.set(UUID().uuidString, forKey: LearningConsent.key)
        }
        StreamMemory.shared.enable()
        ScheduleLearning.setEnabled(true)
        defaults.set("on", forKey: key)
    }

    static func decline() {
        let defaults = UserDefaults.standard
        defaults.set("off", forKey: key)
        defaults.set(LearningConsent.declined, forKey: LearningConsent.key)
        StreamMemory.shared.disable()
        ScheduleLearning.setEnabled(false)
    }

    static func reset() {
        decline()
        UserDefaults.standard.removeObject(forKey: key)
    }
}

struct PersonalizationIntro: View {
    @Environment(\.dismiss) private var dismiss
    var fromSettings = false
    @State private var explain = false

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { area in
                ScrollView {
                    VStack(spacing: 22) {
                        Text("River gets to know you")
                            .tourStyle(.title)
                            .accessibilityAddTraits(.isHeader)
                        Text(fromSettings ? "Tell River about your day, your routines and what matters to you." : "Say things as they come. River can save tasks in Flow and ideas in Thoughts.")
                            .tourStyle(.body)
                        WaveformView(state: .idle)
                            .frame(height: 96).accessibilityHidden(true)
                        Text("River remembers details so you don’t have to explain them again.")
                            .tourStyle(.emphasis)
                        Text(fromSettings ? "River shares relevant memories and tasks with AI to help you plan." : "River shares what you send and relevant memories with AI. You can review and change what River remembers.")
                            .tourStyle(.body)
                        Button {
                            withAnimation { explain.toggle() }
                        } label: {
                            HStack(spacing: 6) {
                                Text("What River remembers")
                                Image(systemName: explain ? "chevron.up" : "chevron.down").font(.caption)
                            }.font(.subheadline).frame(minHeight: 44)
                        }
                        .accessibilityValue(explain ? "Expanded" : "Collapsed")
                        if explain {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("Your introduction stays until you edit or forget it. River can use the details you approve to connect related thoughts and plan around your routines.")
                                Text("River keeps up to 60 short excerpts on this device for 30 days. It can send up to six to AI with your message and last exchange to find what matters.")
                                Text("River can save your routine in Thoughts and use it in plans for 30 days. For your role, it’s 90 days. Completed focus times stay on this device for up to 60 days.")
                                Text("You can edit or forget memories in Settings. Even without memory, AI features use what you send. Plans can still use your tasks, introduction and eligible notes.")
                            }.font(.subheadline).lineSpacing(3).multilineTextAlignment(.leading)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32).padding(.vertical, 20)
                    .frame(maxWidth: .infinity, minHeight: area.size.height)
                }.scrollBounceBehavior(.basedOnSize)
            }
            Button {
                Personalization.accept()
                if fromSettings { dismiss() }
            } label: {
                Text(fromSettings ? "Turn on memory" : "Continue").font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(AppColors.accentForeground)
                    .background(AppColors.accent, in: Capsule())
            }
            if fromSettings {
                Button("Cancel") { dismiss() }
                    .font(.subheadline).foregroundStyle(.secondary).frame(minHeight: 48)
            } else {
                Text("Memory is on by default. You can turn it off anytime in Settings.")
                    .tourStyle(.caption)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 10)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 24).padding(.bottom, 8)
        .background(AppColors.background.ignoresSafeArea())
    }
}

private extension View {
    func memoryConfirmation(_ confirm: Binding<Bool>) -> some View {
        confirmationDialog("Turn off memory?", isPresented: confirm, titleVisibility: .visible) {
            Button("Turn off and forget", role: .destructive) { Personalization.decline() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears conversation excerpts and focus-time estimates and stops automatic learning. Your Thoughts, tasks, introduction and saved planning memories stay.")
        }
    }
}

struct PersonalizationControl: View {
    @AppStorage(Personalization.key) private var choice = ""
    @State private var confirm = false
    @State private var showIntro = false

    var body: some View {
        Toggle("Memory", isOn: Binding(
            get: { choice == "on" },
            set: { if $0 { showIntro = true } else { confirm = true } }
        ))
        .memoryConfirmation($confirm)
        .sheet(isPresented: $showIntro) { PersonalizationIntro(fromSettings: true) }
    }
}

struct PreferredNameField: View {
    @Binding var name: String
    var placeholder = "What should I call you? (optional)"
    var body: some View {
        TextField(placeholder, text: Binding(
            get: { name },
            set: { name = String($0.prefix(40)) }
        ))
        .accessibilityLabel("Preferred name")
        .textContentType(.nickname)
        .autocorrectionDisabled()
        .submitLabel(.done)
        .frame(minHeight: 44)
    }
}

struct ReceiptMemory: View {
    let note: JournalEntry
    let suggestion: ConversationMemory.Suggestion?
    @Environment(\.modelContext) private var context
    @AppStorage(LearningConsent.key) private var generation = ""
    @State private var failed = false
    @State private var expanded = false

    var body: some View {
        if let current = LearningConsent.current, generation == current,
           note.useForPlanning == nil, note.userOverriddenType == nil {
            VStack(alignment: .leading, spacing: 0) {
                if note.learned(at: Date(), generation: current), let end = note.learnedUntil,
                   let kind = note.learnedKind.flatMap(MemoryKind.init) {
                    Button {
                        expanded.toggle()
                    } label: {
                        Label("\(kind.rawValue) · Until \(end.formatted(date: .abbreviated, time: .omitted))",
                              systemImage: expanded ? "chevron.up" : "chevron.down")
                            .font(.footnote).foregroundStyle(.secondary).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("memory.details")
                    .accessibilityHint("Show or hide planning memory controls")
                    if expanded {
                        if note.planningQuestion != nil, let quote = note.learnedQuote {
                            Text(quote).font(.subheadline)
                        }
                        HStack(spacing: 20) {
                            Button("Keep until I change it") { save(true, kind, note.learnedQuote) }
                            Button("Forget") { save(false, kind, nil) }.foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 44)
                    }
                } else if let suggestion {
                    Button("Remember as \(suggestion.kind == .intention ? "an" : "a") \(suggestion.kind.rawValue.lowercased())") {
                        save(true, suggestion.kind, suggestion.quote)
                    }
                    .frame(minHeight: 44)
                }
                if failed { Text("Couldn’t save. Try again.").foregroundStyle(.secondary) }
            }
            .font(.subheadline)
            .buttonStyle(.plain)
        } else if note.useForPlanning == true {
            Label("Saved for planning", systemImage: "checkmark").font(.footnote).foregroundStyle(.secondary)
        } else if note.useForPlanning == false {
            Text("Excluded from planning").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func save(_ enabled: Bool, _ kind: MemoryKind, _ wording: String?) {
        do {
            try note.setMemory(enabled, kind: kind, wording: wording, in: context)
            failed = false
        } catch { failed = true }
    }
}

/// One review for the conversation, independent of the ongoing learning switch.
struct IntroductionReview: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(LearningConsent.profileKey) private var profile = ""
    @State private var text: String
    let facts: [Introduction.Fact]
    let closingReply: String?
    let addMore: ((String) -> Void)?
    let editing: Bool
    let onEdit: ((String) -> Void)?
    let done: (() -> Void)?

    init(summary: String, editing: Bool = false, facts: [Introduction.Fact] = [], closingReply: String? = nil,
         onEdit: ((String) -> Void)? = nil,
         addMore: ((String) -> Void)? = nil, done: (() -> Void)? = nil) {
        self.facts = facts
        self.closingReply = closingReply
        self.addMore = addMore
        _text = State(initialValue: summary)
        self.onEdit = onEdit
        self.editing = editing
        self.done = done
    }

    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var excess: Int { clean.count - Introduction.profileLimit }
    private func close() {
        if let done { done() } else { dismiss() }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let closingReply { Text(verbatim: closingReply).font(.body).lineSpacing(4) }
                Text(editing ? "Your introduction" : "What I can remember").font(AppFonts.prompt)
                if !editing && !profile.isEmpty {
                    DisclosureGroup("Your current introduction") {
                        Text(profile).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                    }.font(.subheadline)
                }
                TextField("What would you like me to know?", text: $text, axis: .vertical)
                    .lineLimit(2...14).font(.body).lineSpacing(4)
                    .accessibilityLabel("Your introduction")
                if excess > 0 {
                    Text("Keep your introduction within \(Introduction.profileLimit) characters. You’re at \(clean.count).")
                        .font(.subheadline).foregroundStyle(.red)
                }
                Text("Edit anything here. I’ll share this with AI in Stream and planning until you change or remove it, even if automatic memory is off.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button(editing ? "Save changes" : profile.isEmpty ? "Remember this" : "Replace my introduction") {
                    StreamMemory.shared.saveProfile(clean, facts: facts)
                    close()
                }.buttonStyle(ReceiptAction()).disabled(clean.isEmpty || excess > 0)
                    .frame(maxWidth: .infinity, alignment: .center)
                if let addMore {
                    Button("Add more about me") { addMore(clean) }
                        .disabled(excess > 0)
                        .font(.body).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                if editing {
                    Button("Forget this introduction", role: .destructive) {
                        StreamMemory.shared.saveProfile("", facts: [])
                        close()
                    }.frame(minHeight: 44)
                }
            }.padding(24).frame(maxWidth: 550, alignment: .leading)
        }.scrollDismissesKeyboard(.interactively)
        .onChange(of: clean) { _, value in onEdit?(value) }
    }
}

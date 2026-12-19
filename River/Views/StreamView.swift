import SwiftUI
import AVFAudio
import SwiftData
import CryptoKit

/// Scene-owned state survives a visit to Flow or Thoughts without keeping the
/// microphone or the waveform running behind another tab.
@MainActor @Observable
final class StreamConversation {
    enum Surface: Equatable {
        case idle, introduction, planning, updates, continuing(UUID), remembered(UUID), receipt(UUID), focus, unblocking
    }
    var surface: Surface = .idle
    var initialQuestion: Introduction?
    var introRequest: UUID?
    var introPrevious: UUID?
    var introAngle = 0
    var welcome = false
    var reviewingProfile = false
    var editedIntroduction: String?
    var plan: PlanningSession?
    var showFirstCue = false
    var opening: StreamOpening?
    var acceptedPlan = false
    var thought = ""
    var heldAudio: URL?
    var audioIsAnswer = false
    var restored = false
    var dialogueVersion = ""
    var recordedOpening: StreamOpening?
    var recordedQuestion: String?
    var recordedVersion: String?
    var resumedQuestion: String?
    var resumed = false
}

struct StreamView: View {
    let conversation: StreamConversation
    let showWeek: () -> Void
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @SceneStorage("flow.current") private var selection = ""
    @AppStorage(LearningConsent.nameKey) private var preferredName = ""
    @AppStorage(Introduction.offeredKey) private var introductionDismissed = false
    @AppStorage(StreamOpening.enabledKey) private var openingsEnabled = true
    @State private var revealedTask: UUID?
    private var opening: StreamOpening? {
        guard captures.guidedDump == nil, surface == .idle, conversation.plan == nil, !conversation.showFirstCue,
              openingsEnabled, PurchaseManager.shared.isPro, let value = conversation.opening,
              value.valid(in: memory) else { return nil }
        return value
    }

    private var reminderIsClose: Bool {
        let now = Date()
        return openTasks.contains { task in
            guard task.excludedFromPlanning != true,
                  let next = TaskReminders.shared.next(task.id, after: now) else { return false }
            return next.timeIntervalSince(now) <= 15 * 60
        }
    }

    private func startWelcomeIfNeeded() {
        guard handoff == Introduction.Handoff.pending.rawValue, captures.guidedDump == nil else { return }
        let purchase = PurchaseManager.shared
        let profile = UserDefaults.standard.string(forKey: LearningConsent.profileKey) ?? ""
        let state = Introduction.Handoff.pending.resolved(
            checked: purchase.hasCheckedEntitlements, paid: purchase.isPro,
            memory: memoryChoice, hasProfile: !profile.isEmpty, hidden: introductionDismissed)
        guard state == .started else {
            if state != .pending { handoff = state.rawValue }
            return
        }
        guard scenePhase == .active, surface == .idle, !showSettings, !showProUpgrade,
              !focused, !voiceLocked, !processing, conversation.thought.isEmpty,
              conversation.plan == nil, !timerService.isFocusing, dayStore.state.checkpoint == nil,
              TaskReminders.shared.opened == nil, !reminderIsClose else { return }
        guard conversation.restored, memory.generation != nil, !memory.storageError else { return }
        conversation.showFirstCue = false
        conversation.opening = nil
        captures.guidedDump = GuidedDump()
        saveConversation()
        handoff = state.rawValue
    }

    private func offerOpening() {
        startWelcomeIfNeeded()
        guard captures.guidedDump == nil, conversation.resumedQuestion == nil, !conversation.resumed else { return }
        guard scenePhase == .active, PurchaseManager.shared.hasCheckedEntitlements,
              PurchaseManager.shared.isPro, openingsEnabled, surface == .idle,
              !conversation.showFirstCue, conversation.plan == nil, !voiceLocked,
              !focused, conversation.thought.isEmpty, !processing, !showSettings, !showProUpgrade,
              dayStore.state.checkpoint == nil, !timerService.isFocusing else { return }
        guard TaskReminders.shared.opened == nil, TaskReminders.shared.authorization != nil else { return }
        let close = reminderIsClose
        conversation.opening = StreamOpening.visit(memory: memory, imminentReminder: close,
                                                   task: close ? nil : StreamOpening.taskSource(openTasks))
    }

    private func finishOpening() {
        conversation.opening = nil
        conversation.resumed = false
        StreamOpening.leave(consumed: true)
    }

    private var memory: StreamMemory { .shared }
    private var selectedThoughtID: UUID? {
        if case .continuing(let id) = surface { return id }
        return nil
    }
    private var selectedMemory: StreamMemory.Entry? {
        guard case .remembered(let id) = surface else { return nil }
        return memory.entries.first { $0.id == id && $0.expires > Date() }
    }
    @AppStorage(Introduction.handoffKey) private var handoff = ""
    @AppStorage(Personalization.key) private var memoryChoice = ""
    private var reviewingProfile: Bool {
        get { conversation.reviewingProfile }
        nonmutating set { conversation.reviewingProfile = newValue }
    }
    private var introduction: Introduction? {
        guard PurchaseManager.shared.isPro else { return nil }
        if surface == .introduction { return conversation.initialQuestion }
        guard case .receipt(let id) = surface else { return nil }
        return captures.receipts[id]?.nextIntroduction
    }
    private var waitingForIntro: Bool {
        guard case .receipt(let id) = surface else { return false }
        return captures.introducing.contains(id) && captures.receipts[id] == nil
    }
    private var profileReview: Bool {
        guard let introduction else { return false }
        return reviewingProfile || introduction.readyForReview == true || introduction.prompt == nil
    }
    @State private var showSettings = false
    @State private var showProUpgrade = false
    @Query(filter: #Predicate<FocusTask> { !$0.isCompleted }) private var openTasks: [FocusTask]
    @State private var errorMessage: String?
    @State private var captures = StreamCaptures.shared
    @State private var dayStore = DayPlanStore.shared
    @State private var recorder = AudioRecordingService()
    @State private var permissionRequest: UUID?
    @State private var focused = false
    @State private var liveVoice: UUID?
    private var timerService: FocusTimerService { .shared }
    private var surface: StreamConversation.Surface {
        get { conversation.surface }
        nonmutating set {
            focused = false
            reviewingProfile = false
            conversation.editedIntroduction = nil
            if newValue != .idle && conversation.opening != nil { finishOpening() }
            if newValue != .introduction {
                conversation.welcome = false
                conversation.introRequest = nil
                conversation.initialQuestion = nil
                conversation.introPrevious = nil
            }
            conversation.resumedQuestion = nil
            conversation.resumed = false
            conversation.dialogueVersion = memory.dialogueVersion
            conversation.surface = newValue
        }
    }
    private var activePlan: PlanningSession? {
        surface == .planning ? conversation.plan : nil
    }
    private var recording: Bool {
        if case .recording = recorder.state { return true }
        return false
    }
    private var finished: URL? {
        if case .finished(let url) = recorder.state { return url }
        return nil
    }
    private var voiceLocked: Bool {
        recording || permissionRequest != nil || conversation.heldAudio != nil
    }
    private var waveHeight: CGFloat {
        if focused { return 44 }
        if case .receipt = surface, !recording { return 62 }
        return 100
    }
    private var processing: Bool {
        conversation.introRequest != nil || !captures.stages.isEmpty || conversation.plan?.isWorking == true || conversation.plan?.isTranscribing == true
    }

    private var conversationSurface: some View {
        Group {
            switch surface {
            case .focus: FocusView(onClose: { surface = .idle })
            case .unblocking: UnblockView(onClose: { surface = .idle }, onFinished: present)
            default: stream
            }
        }
        .task(id: invitationID) {
            if let id = invitationID { await invite(id) }
        }
        .task(id: conversation.introRequest) {
            if let id = conversation.introRequest { await prepareQuestion(id) }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showProUpgrade) { ProUpgradeView() }
        .tint(AppColors.accent)
        .onChange(of: PurchaseManager.shared.isPro) { _, _ in startWelcomeIfNeeded() }
        .onChange(of: showProUpgrade) { _, visible in if !visible { startWelcomeIfNeeded() } }
        .onChange(of: timerService.isFocusing) { _, focusing in
            if focusing && !voiceLocked { surface = .focus }
            else if !focusing && surface == .focus { surface = .idle }
        }
        .onChange(of: PurchaseManager.shared.hasCheckedEntitlements, initial: true) { _, checked in
            if checked {
                dayStore.expire()
                restoreConversation()
                resumeCaptures()
                conversation.plan?.revalidate()
                offerOpening()
            }
        }
        .onChange(of: memory.revision) { _, _ in
            guard conversation.restored, conversation.dialogueVersion != memory.dialogueVersion else { return }
            conversation.dialogueVersion = memory.dialogueVersion
            if captures.guidedDump != nil { endDump() }
            conversation.resumedQuestion = nil
            conversation.resumed = false
            conversation.opening = nil
            if introduction != nil { surface = .idle }
        }
        .onChange(of: checkpoint) { _, _ in saveConversation() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            guard let value = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  value == AVAudioSession.InterruptionType.began.rawValue else { return }
            holdRecording()
            saveConversation()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && PurchaseManager.shared.hasCheckedEntitlements { resumeCaptures() }
            if phase == .active {
                memory.prune()
                dayStore.expire()
                conversation.plan?.revalidate()
                offerOpening()
            }
            if phase == .background {
                revealedTask = nil
                StreamOpening.leave(consumed: conversation.opening == nil)
                holdRecording()
                saveConversation()
                conversation.plan?.checkpoint()
            }
        }
    }

    private var invitationIsCurrent: Bool {
        guard let source = conversation.opening?.task else { return true }
        return StreamOpening.taskSource(openTasks) == source
    }

    var body: some View {
        conversationSurface
        .onChange(of: TaskReminders.shared.authorization != nil) { _, ready in
            if ready { offerOpening() }
        }
        .onChange(of: invitationIsCurrent) { _, valid in
            if !valid { conversation.opening = nil }
        }
        .task(id: conversation.opening?.task) {
            guard let task = conversation.opening?.task else { return }
            do { try await Task.sleep(for: .seconds(max(0, task.expires.timeIntervalSinceNow))) }
            catch { return }
            if conversation.opening?.task == task { conversation.opening = nil }
        }
        .onChange(of: conversation.opening) { _, _ in revealedTask = nil }
        .onChange(of: reminderIsClose) { _, close in
            // Notification reconciliation can finish after the scene appears.
            if conversation.opening != nil && !voiceLocked && !focused && conversation.thought.isEmpty && close {
                conversation.opening = nil
            }
        }
        .onChange(of: openingsEnabled) { _, enabled in
            if !enabled {
                conversation.opening = nil
                StreamOpening.reset()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            dayStore.expire()
            conversation.plan?.revalidate()
            conversation.acceptedPlan = false
        }
        .onChange(of: showSettings) { _, showing in
            if !showing {
                conversation.plan?.revalidate()
                startWelcomeIfNeeded()
            }
        }
        .onDisappear {
            conversation.introRequest = nil
            holdRecording()
            saveConversation()
            conversation.plan?.checkpoint()
        }
        .task(id: conversation.plan?.answer) {
            guard let plan = conversation.plan else { return }
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled { plan.checkpoint() }
        }
        .onChange(of: finished) { _, url in
            guard let url, conversation.heldAudio == nil else { return }
            conversation.heldAudio = url
            sendAudio()
        }
        .onChange(of: conversation.plan?.closed, initial: true) { _, closed in
            guard closed == true, let plan = conversation.plan else { return }
            conversation.plan = nil
            if let first = plan.acceptedFirst {
                selection = first.uuidString
                conversation.acceptedPlan = true
            }
            if !plan.saved.isEmpty { captures.publish(plan.saved); captures.trimHistory() }
            if surface == .planning { surface = plan.saved.isEmpty ? .idle : .receipt(plan.saved.id) }
        }
        .onOpenURL { handleDeepLink($0) }
        .alert("Something went wrong", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) { Button("OK") { errorMessage = nil } } message: { Text(errorMessage ?? "") }
    }

    private var dump: GuidedDump? {
        surface == .idle ? captures.guidedDump : nil
    }

    private var invitationID: UUID? {
        guard scenePhase == .active, !showSettings, !voiceLocked,
              PurchaseManager.shared.isPro, Personalization.enabled,
              memory.generation != nil, conversation.thought.isEmpty else { return nil }
        return dump?.requestID
    }

    private func invite(_ id: UUID) async {
        guard let active = dump, invitationID == id else { return }
        let generation = memory.generation
        let version = memory.dialogueVersion
        var trace: UUID?
        var text: String?
        var area: GuidedDump.Area?
        do {
            let input = try active.invitation(name: preferredName, recent:
                captures.exchanges(before: active.ids.last, requiring: version, guided: true))
            #if DEBUG
            trace = ConversationHistory.shared.begin("Stream · Guided invitation")
            #endif
            let send = {
                try await AIPlanningService.shared.callClaudeRaw(brainDump: input,
                    context: .current(openTaskCount: 0), systemPrompt: GuidedDump.invitationInstructions)
            }
            #if DEBUG
            let raw = try await ConversationHistory.$current.withValue(trace) { try await send() }
            #else
            let raw = try await send()
            #endif
            let data = ThoughtClassificationService.stripCodeFences(raw)
            text = GuidedDump.invitationReply(data)
            area = GuidedDump.invitationArea(data)
        } catch { /* Retry is explicit. Never lock the mic behind a network request. */ }
        let current = !Task.isCancelled && invitationID == id && generation == memory.generation
            && version == memory.dialogueVersion
        #if DEBUG
        ConversationHistory.shared.finish(trace, !current ? "Superseded" : (text == nil ? "Unavailable" : "Ready"))
        #endif
        guard current else { return }
        captures.guidedDump?.invited(id, text: text, traceID: trace, area: area)
        saveConversation()
    }

    private func endDump() {
        captures.guidedDump = nil
        handoff = Introduction.Handoff.finished.rawValue
        introductionDismissed = true
        focused = false
        saveConversation()
    }

    private var requestedPlan: UUID? {
        guard case .receipt(let id) = surface, captures.receipts[id]?.planningRequest == true else { return nil }
        return id
    }

    private var stream: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 20)
                .disabled(voiceLocked)
            turn
                .onChange(of: requestedPlan) { _, id in
                    guard let id, id == liveVoice, !voiceLocked, !focused, conversation.thought.isEmpty,
                          scenePhase == .active, !showSettings, PurchaseManager.shared.isPro else { return }
                    captures.dismiss(id)
                    startPlanning()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: surface)
            if conversation.acceptedPlan && surface != .planning {
                Button("Plan saved in Flow · Dismiss") { conversation.acceptedPlan = false }
                    .font(.subheadline).frame(minHeight: 44)
            }
            if dump?.reviewing != true || voiceLocked || !conversation.thought.isEmpty {
                WaveformView(state: recording ? .listening : (processing || invitationID != nil) ? .processing : .idle,
                             audioLevel: recording ? recorder.normalizedLevel : 0)
                    .frame(height: waveHeight)
                if activePlan?.reviewing != true && !profileReview && !waitingForIntro && conversation.introRequest == nil {
                    StreamComposer(
                        text: input, focused: $focused, answering: activePlan != nil || introduction != nil || dump != nil,
                        canSend: activePlan?.canAnswer ?? true,
                        busy: permissionRequest != nil || conversation.heldAudio != nil
                            || activePlan?.retryAudio != nil || activePlan?.isTranscribing == true,
                        recording: recording, elapsed: recorder.elapsedSeconds,
                        onSend: sendText, onRecord: toggleRecording, onCancel: { recorder.cancel() },
                        unblock: {
                            if PurchaseManager.shared.isPro { surface = .unblocking }
                            else { showProUpgrade = true }
                        })
                }
            }
        }
        .background(AppColors.background.ignoresSafeArea())
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            if let dump {
                if dump.reviewing {
                    Spacer()
                    Button("Done", action: endDump).frame(minHeight: 44)
                } else {
                    Button("Finish") {
                        if dump.ids.isEmpty { endDump() }
                        else { captures.guidedDump?.finish() }
                    }.frame(minHeight: 44)
                    .disabled(!conversation.thought.isEmpty)
                    Spacer()
                    if conversation.thought.isEmpty && !focused && dump.requestID == nil && dump.awaiting == nil && dump.failed != true {
                        Button("Try another prompt") { captures.guidedDump?.another() }
                            .foregroundStyle(.secondary).frame(minHeight: 44)
                    }
                }
            } else if introduction != nil {
                Button(profileReview ? "Close" : introduction?.addingToDraft == true ? "Back" : conversation.welcome ? "Skip" : "Finish") {
                    if !profileReview && introduction?.addingToDraft == true {
                        conversation.thought = ""
                        focused = false
                        reviewingProfile = true
                        return
                    }
                    if !profileReview && introduction?.summary?.isEmpty == false {
                        reviewingProfile = true
                    } else { finishIntroduction() }
                }.frame(minHeight: 44)
                Spacer()
                if !profileReview && introduction?.addingToDraft != true && conversation.introRequest == nil && conversation.thought.isEmpty && !focused {
                    Button("Ask something else") { beginIntroduction(replacing: introduction) }
                        .frame(minHeight: 44).foregroundStyle(.secondary)
                }
            } else if let plan = activePlan {
                Button("New thought") { surface = .idle }.frame(minHeight: 44)
                Spacer()
                Button(plan.reviewing ? "Discard draft" : "Finish planning") { plan.finish() }
                .frame(minHeight: 44)
                .disabled(plan.isWorking || plan.isTranscribing || plan.retryAudio != nil || !plan.answer.isEmpty)
            } else {
                if timerService.isFocusing {
                    Button("Return to focus") { surface = .focus }
                } else if PurchaseManager.shared.isPro {
                    Button(conversation.plan == nil && dayStore.state.checkpoint == nil ? "Plan my day" : "Resume planning", action: startPlanning).frame(minHeight: 44)
                }
                Spacer()
                if opening != nil || conversation.resumedQuestion != nil {
                    Button {
                        conversation.resumedQuestion = nil
                        conversation.resumed = false
                        StreamOpening.dismiss()
                        conversation.opening = nil
                    } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel("Dismiss question")
                } else if surface != .idle {
                    Button {
                        if case .receipt(let id) = surface { captures.closePreview(id) }
                        surface = .idle
                    } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("Clear current view")
                }
                if (!captures.updates.isEmpty || !memory.entries.isEmpty) && surface != .updates {
                    Button { surface = .updates } label: {
                        Image(systemName: "clock.arrow.circlepath").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Recent thoughts")
                }
            }
            Button { focused = false; showSettings = true } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
        }
        .font(.subheadline)
        .buttonStyle(.plain)
        .frame(minHeight: 48)
    }

    private func digest(_ question: String) -> Data {
        Data(SHA256.hash(data: Data(Introduction.normalized(question).utf8)))
    }

    private func beginIntroduction(replacing prior: Introduction? = nil) {
        guard PurchaseManager.shared.isPro, !voiceLocked, conversation.introRequest == nil else { return }
        let defaults = UserDefaults.standard
        let count = Introduction.directions.count
        let previous = defaults.object(forKey: Introduction.angleKey) as? Int
        let angle = conversation.welcome && prior == nil ? 0 : previous.map { ($0 % count + 1 + count) % count } ?? Int.random(in: 0..<count)
        defaults.set(angle, forKey: Introduction.angleKey)
        let avoided = prior?.history ?? []
        let fallback = Introduction.alternative(angle, avoiding: avoided)
        if case .receipt(let id) = surface { conversation.introPrevious = id }
        if prior == nil && handoff == Introduction.Handoff.pending.rawValue {
            handoff = Introduction.Handoff.started.rawValue
        }
        let existing = defaults.string(forKey: Introduction.profileKey)
        conversation.initialQuestion = prior?.skipping(to: fallback) ??
            Introduction(prompt: fallback, summary: existing, asked: avoided, facts: memory.approvedFacts)
        if prior != nil { conversation.welcome = false }
        conversation.introAngle = angle
        // An immediate, local first hello. Only explicit new angles need a generated opener.
        if conversation.welcome {
            defaults.set(digest(fallback), forKey: Introduction.previousKey)
        } else {
            conversation.introRequest = UUID()
        }
        conversation.showFirstCue = false
        surface = .introduction
    }

    private func prepareQuestion(_ id: UUID) async {
        guard let pending = conversation.initialQuestion, surface == .introduction else { return }
        let defaults = UserDefaults.standard
        let profile = defaults.string(forKey: LearningConsent.profileKey) ?? ""
        let generation = memory.generation
        let revision = memory.revision
        let topic = Personalization.enabled && generation != nil && !memory.storageError ?
            memory.entries.first { [.project, .goal, .routine, .role].contains($0.kind) &&
                $0.expires > Date() && StreamMemory.permitsMemory($0.words) }?.kind.rawValue : nil
        // Send an approved introduction or the working draft, never a raw memory archive.
        var fields = ["angle": Introduction.directions[conversation.introAngle].0,
                      "language": Locale.preferredLanguages.first ?? "en",
                      "earlierQuestions": (pending.asked ?? []).joined(separator: " ")]
        fields["understanding"] = String((pending.summary ?? profile).prefix(Introduction.profileLimit))
        fields["topicHint"] = topic
        var question = pending.question
        if let data = try? JSONEncoder().encode(fields),
           let raw = try? await AIPlanningService.shared.requestContextJSON(
                prompt: Introduction.invitation, input: String(decoding: data, as: UTF8.self), timeout: 4),
           let generated = Introduction.generated(ThoughtClassificationService.stripCodeFences(raw),
                                                  avoiding: pending.asked ?? []),
           digest(generated) != defaults.data(forKey: Introduction.previousKey),
           profile == (defaults.string(forKey: LearningConsent.profileKey) ?? ""),
           generation == memory.generation, revision == memory.revision {
            question = generated
        }
        guard !Task.isCancelled, conversation.introRequest == id, surface == .introduction else { return }
        conversation.initialQuestion?.prompt = question
        defaults.set(digest(question), forKey: Introduction.previousKey)
        conversation.introRequest = nil
    }

    private func finishIntroduction(saved: Bool = false) {
        let key = introduction?.summary == UserDefaults.standard.string(forKey: Introduction.profileKey)
            ? introduction?.firstUseKey : nil
        if saved {
            handoff = Introduction.Handoff.finished.rawValue
            introductionDismissed = true
        } else if handoff == Introduction.Handoff.started.rawValue {
            handoff = Introduction.Handoff.skipped.rawValue
        }
        if case .receipt(let id) = surface { captures.dismissIntroduction(endingAt: id) }
        if let id = conversation.introPrevious { captures.dismissIntroduction(endingAt: id) }
        surface = .idle
        if saved {
            conversation.showFirstCue = false
            conversation.resumedQuestion = Introduction.firstUse(memory.approvedFacts, key: key)
        }
    }

    // A direct question on the final turn still deserves a visible answer.
    private var closingReply: String? {
        if let takeaway = introduction?.takeaway { return takeaway }
        guard case .receipt(let id) = surface, let receipt = captures.receipts[id],
              receipt.isIntroduction, receipt.original?.contains(where: { "?？؟".contains($0) }) == true
        else { return nil }
        return receipt.reply
    }

    private var recordingQuestion: String? {
        if surface == .idle, let question = conversation.resumedQuestion { return question }
        if recording, let opening { return opening.question }
        if surface == .introduction || recording, let introduction { return introduction.question }
        if recording, case .receipt(let id) = surface, let reply = captures.receipts[id]?.reply,
           reply.last.map({ "?？؟".contains($0) }) == true { return reply }
        return nil
    }

    @ViewBuilder private var turn: some View {
        if conversation.heldAudio != nil {
            VStack(spacing: 12) {
                Text("Recording stopped").font(AppFonts.prompt)
                Text("Send it now or discard it.").foregroundStyle(.secondary)
                HStack(spacing: 24) {
                    Button("Send recording", action: sendAudio)
                    Button("Discard", role: .destructive) {
                        if let url = conversation.heldAudio { try? FileManager.default.removeItem(at: url) }
                        conversation.heldAudio = nil
                    }
                }.frame(minHeight: 44)
            }.padding()
        } else if let dump {
            GuidedDumpView(dump: dump, name: preferredName, captures: captures,
                speaking: voiceLocked || focused || !conversation.thought.isEmpty,
                frozenQuestion: voiceLocked ? conversation.recordedQuestion : dump.line,
                continueDump: { captures.guidedDump?.another() },
                plan: { endDump(); startPlanning() }, showWeek: showWeek)
        } else if profileReview, let introduction {
            IntroductionReview(summary: conversation.editedIntroduction ?? introduction.summary ?? "",
                               facts: introduction.facts ?? [], closingReply: closingReply,
                               onEdit: { conversation.editedIntroduction = $0 },
                               addMore: { draft in
                                   if case .receipt(let id) = surface { conversation.introPrevious = id }
                                   conversation.initialQuestion = introduction.addingMore(to: draft)
                                   conversation.welcome = false
                                   surface = .introduction
                               },
                               done: { finishIntroduction(saved: true) })
                .id(introduction.summary)
        } else if let id = selectedThoughtID {
            ContinueThoughtView(id: id)
        } else if let item = selectedMemory {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SubmittedWords(words: item.words)
                    Text(item.question ?? "Where would you like to pick up?").font(AppFonts.prompt)
                }.padding(24)
            }.scrollBounceBehavior(.basedOnSize)
        } else if conversation.introRequest != nil {
            Color.clear.accessibilityLabel("Getting a question ready")
        } else if let question = recordingQuestion {
            let prompt = VStack(spacing: 16) {
                if conversation.welcome {
                    Text(preferredName.isEmpty ? "Let’s find one thing I can make easier." : "Hi " + preferredName + ". Let’s find one thing I can make easier.")
                        .font(.body).foregroundStyle(.secondary)
                }
                Text(question).font(AppFonts.prompt)
                if conversation.welcome && !recording {
                    Text("A project, a decision, or something you keep putting off.")
                        .font(.body).foregroundStyle(.secondary)
                }
            }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(24)
            ViewThatFits(in: .vertical) {
                prompt
                ScrollView { prompt }
            }
        } else if recording && activePlan == nil {
            Text("I’m listening").font(AppFonts.prompt)
        } else if let plan = activePlan {
            PlanningTurn(plan: plan)
        } else if case .receipt(let id) = surface {
            if requestedPlan == id {
                Button("Continue to planning") {
                    guard PurchaseManager.shared.isPro else { showProUpgrade = true; return }
                    captures.dismiss(id)
                    startPlanning()
                }
            } else {
                ReleaseView(id: id, captures: captures, question: introduction?.prompt) { surface = .idle }.id(id)
                if let result = captures.receipts[id], result.offerCapture, let words = result.original {
                    Button("Use these words in Stream") {
                        finishIntroduction()
                        conversation.thought = words
                        focused = true
                    }.frame(minHeight: 44)
                }
            }
        } else if surface == .updates {
            VStack {
                Text("Recent thoughts").font(AppFonts.prompt).padding(.vertical, 12)
                if !memory.entries.isEmpty {
                    MemoryPicker { surface = .remembered($0) }
                }
                CaptureUpdates(captures: captures, expanded: true) { surface = .receipt($0) }
            }
        } else {
            VStack(spacing: 12) {
                Spacer(minLength: 0)
                if conversation.showFirstCue && conversation.plan == nil && !preferredName.isEmpty {
                    Text("Hi, " + preferredName).font(AppFonts.caption).foregroundStyle(.secondary)
                }
                Text(conversation.plan != nil ? "What else came to mind?" :
                     conversation.showFirstCue ? "Think of your last chat. Did you promise anyone something?" : (opening?.question ?? "Free your mind."))
                    .font(AppFonts.prompt).padding(.horizontal, 20)
                if let source = opening?.task, let item = openTasks.first(where: { $0.id == source.id }) {
                    Button(revealedTask == source.id ? item.title : "Show task") {
                        revealedTask = revealedTask == source.id ? nil : source.id
                    }.font(.subheadline).frame(minHeight: 44)
                } else {
                    Text(conversation.plan != nil ? "Your plan can wait." :
                         PurchaseManager.shared.isPro ? (opening == nil ? "Say it or type it." : "Or tell me something else.") : "Type a task to add it to Flow.")
                        .font(AppFonts.caption).foregroundStyle(.secondary)
                }
                if PurchaseManager.shared.isPro && conversation.plan == nil && opening?.task == nil && opening?.memoryID == nil && !introductionDismissed &&
                    !focused && conversation.thought.isEmpty {
                    HStack(spacing: 16) {
                        Button("Get to know me") {
                            beginIntroduction()
                        }.frame(minHeight: 44)
                        Button { introductionDismissed = true } label: {
                            Image(systemName: "xmark").foregroundStyle(.secondary).frame(width: 44, height: 44)
                        }.accessibilityLabel("Hide introduction")
                    }.font(.subheadline).buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                CaptureUpdates(captures: captures) { surface = .receipt($0) }
            }.multilineTextAlignment(.center)
        }
    }

    private var input: Binding<String> {
        if let plan = activePlan {
            return Binding(get: { plan.answer }, set: { plan.answer = $0 })
        }
        return Binding(get: { conversation.thought }, set: {
            if !$0.isEmpty && dump != nil { captures.guidedDump?.beginAnswer() }
            conversation.thought = $0
        })
    }

    private func sendText() {
        let text = input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        focused = false
        if let plan = activePlan { plan.submit(); return }
        if capture(.text(text)) {
            conversation.thought = ""
        }
    }

    private func startPlanning() {
        guard !voiceLocked else { return }
        conversation.showFirstCue = false
        if conversation.plan == nil {
            let plan = PlanningSession(context: modelContext, selection: selection)
            conversation.plan = plan
            plan.start()
        } else { conversation.plan?.revalidate() }
        conversation.acceptedPlan = false
        surface = .planning
    }

    private func toggleRecording() {
        if recording { recorder.stopRecording(); return }
        guard PurchaseManager.shared.isPro else { showProUpgrade = true; return }
        guard !voiceLocked else { return }
        focused = false
        conversation.audioIsAnswer = activePlan != nil
        conversation.recordedOpening = opening
        conversation.recordedOpening?.wording = opening?.question
        conversation.recordedQuestion = pendingQuestion
        if dump != nil { captures.guidedDump?.beginAnswer() }
        conversation.recordedVersion = memory.dialogueVersion
        let token = UUID()
        permissionRequest = token
        Task {
            let granted = await recorder.requestPermission()
            guard token == permissionRequest else { return }
            permissionRequest = nil
            guard granted else {
                errorMessage = "Allow microphone access in Settings to record a thought."
                return
            }
            do { try recorder.startRecording() }
            catch { errorMessage = error.localizedDescription }
        }
    }

    private var isReceipt: Bool {
        if case .receipt = surface { return true }
        return false
    }

    private func holdRecording() {
        liveVoice = nil
        permissionRequest = nil
        guard recording else { return }
        recorder.stopRecording()
        conversation.heldAudio = finished
        guard surface == .idle || surface == .introduction || isReceipt,
              let url = finished, !conversation.audioIsAnswer, Personalization.enabled,
              let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else { return }
        do {
            try StreamCheckpoint.prepare()
            let saved = StreamCheckpoint.recording(id)
            try FileManager.default.moveItem(at: url, to: saved)
            conversation.heldAudio = saved
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: saved.path)
        } catch { errorMessage = "Keep River open to send this recording." }
    }

    private func sendAudio() {
        guard let url = conversation.heldAudio else { return }
        if conversation.audioIsAnswer {
            guard let plan = conversation.plan, plan.canAnswer else { return }
            plan.transcribe(url, duration: recorder.elapsedSeconds)
        } else if !capture(.audio(url)) { return }
        conversation.heldAudio = nil
    }

    private func present(_ receipt: StreamCaptures.Receipt) {
        captures.publish(receipt)
        captures.trimHistory()
        surface = .receipt(receipt.id)
    }

    private func capture(_ input: StreamCaptures.Input) -> Bool {
        do {
            if case .text(let title) = input, !PurchaseManager.shared.isPro {
                let task = FocusTask(title: title, sortOrder: (openTasks.map(\.sortOrder).max() ?? 0) + 1)
                modelContext.insert(task)
                do { try modelContext.save() }
                catch { modelContext.delete(task); throw error }
                conversation.showFirstCue = false
                present(.init(tasks: [task.id]))
                return true
            }
            let currentIntroduction = introduction
            var previous: UUID? = dump?.ids.last ?? conversation.introPrevious
            if case .receipt(let id) = surface {
                // Never pass an ended interview to an ordinary Stream request.
                previous = captures.receipts[id]?.isIntroduction == true && currentIntroduction == nil ? nil : id
            }
            var prompt = opening
            var question = pendingQuestion
            if case .audio = input, conversation.recordedVersion != nil {
                let valid = conversation.recordedVersion == memory.dialogueVersion
                prompt = valid && openingsEnabled ? conversation.recordedOpening : nil
                question = valid ? conversation.recordedQuestion : nil
            }
            let wording = prompt?.question
            prompt?.wording = wording
            let id = try captures.save(input, in: modelContext.container, duration: recorder.elapsedSeconds, previous: previous, introduction: currentIntroduction, selectedMemory: selectedMemory?.id, opening: prompt, answerTo: question, parentThoughtID: selectedThoughtID, guided: dump?.queuedContext)
            conversation.showFirstCue = false
            captures.trimHistory()
            liveVoice = id
            if dump != nil {
                captures.guidedDump?.submit(id)
            } else {
                surface = .receipt(id)
            }
            conversation.thought = ""
            conversation.heldAudio = nil
            saveConversation()
            return true
        } catch {
            errorMessage = "Couldn’t save on this device. Check available storage and retry."
            return false
        }
    }

    private var pendingQuestion: String? {
        if let dump { return dump.line }
        if surface == .idle, let question = conversation.resumedQuestion { return question }
        guard case .receipt(let id) = surface, let turn = captures.receipts[id], !turn.isIntroduction,
              turn.dialogueVersion == memory.dialogueVersion,
              turn.proposal == nil, turn.proposedHours == nil, !turn.planningRequest,
              let reply = turn.reply, let end = reply.last, "?？؟".contains(end),
              turn.retrievalToken == memory.generation else { return nil }
        return reply
    }

    private var checkpoint: StreamCheckpoint? {
        guard conversation.restored, PurchaseManager.shared.isPro, Personalization.enabled,
              let generation = memory.generation, conversation.dialogueVersion == memory.dialogueVersion else { return nil }
        var value = StreamCheckpoint(generation: generation, version: memory.dialogueVersion, updated: .distantPast)
        switch surface {
        case .idle:
            value.opening = opening
            value.opening?.wording = opening?.question
        case .receipt(let id):
            if captures.receipts[id] == nil, captures.updates.contains(id) { value.pending = id }
        case .introduction: break
        default: return nil // Planning has its own checkpoint.
        }
        value.guidedDump = dump
        value.answerTo = dump == nil ? pendingQuestion : nil
        value.introduction = introduction
        value.welcome = conversation.welcome
        value.reviewing = profileReview
        value.edit = conversation.editedIntroduction
        value.draft = conversation.thought
        if let url = conversation.heldAudio, !conversation.audioIsAnswer {
            value.audio = UUID(uuidString: url.deletingPathExtension().lastPathComponent)
        }
        guard value.guidedDump != nil || value.pending != nil || value.introduction != nil || value.opening != nil ||
                value.answerTo != nil || !value.draft.isEmpty || value.audio != nil else { return nil }
        return value
    }

    private func saveConversation() {
        guard conversation.restored else { return }
        guard var value = checkpoint else { StreamCheckpoint.clear(); return }
        value.updated = .now
        do { try value.save() }
        catch { errorMessage = "River couldn’t save your place. Keep the app open to continue." }
    }

    private func restoreConversation() {
        guard !conversation.restored else { return }
        conversation.restored = true
        conversation.dialogueVersion = memory.dialogueVersion
        guard surface == .idle, PurchaseManager.shared.isPro, Personalization.enabled,
              let saved = StreamCheckpoint.load(memory) else { return }
        if let guide = saved.guidedDump {
            guard handoff == Introduction.Handoff.started.rawValue || handoff == Introduction.Handoff.pending.rawValue else {
                StreamCheckpoint.clear()
                return
            }
            handoff = Introduction.Handoff.started.rawValue
            captures.guidedDump = guide
            conversation.showFirstCue = false
            if let awaiting = guide.awaiting, captures.recoveryFile(for: awaiting) == nil {
                captures.guidedDump?.awaiting = nil
            }
        } else if let id = saved.pending, captures.recoveryFile(for: id) != nil {
            surface = .receipt(id)
        } else if let intro = saved.introduction {
            conversation.initialQuestion = intro
            surface = .introduction
            conversation.welcome = saved.welcome
            reviewingProfile = saved.reviewing
            conversation.editedIntroduction = saved.edit
        } else {
            conversation.resumedQuestion = saved.answerTo
            // Idle questions go through visit again. Preserve a question mid-answer.
            if openingsEnabled && (!saved.draft.isEmpty || saved.audio != nil) {
                conversation.opening = saved.opening
            }
            conversation.resumed = conversation.opening != nil
        }
        conversation.thought = saved.draft
        if let id = saved.audio {
            let file = StreamCheckpoint.recording(id)
            if FileManager.default.fileExists(atPath: file.path) { conversation.heldAudio = file }
        }
    }

    // MARK: - Pending Thoughts (Siri / Shortcuts / Action Button)

    private func resumeCaptures() {
        let container = modelContext.container
        let isPro = PurchaseManager.shared.isPro
        captures.resume(in: container)
        let pending = PendingThoughtStore.drain()
        guard !pending.isEmpty else { return }
        let context = ModelContext(container)
        context.autosaveEnabled = false
        var nextOrder = (openTasks.map(\.sortOrder).max() ?? 0) + 1
        for thought in pending {
            do {
                if isPro {
                    _ = try captures.save(.text(thought.text), in: container, showReceipt: false)
                } else {
                    context.insert(FocusTask(title: thought.text, sortOrder: nextOrder))
                    try context.save()
                    nextOrder += 1
                }
            } catch {
                context.rollback()
                PendingThoughtStore.enqueue(thought)
            }
        }
    }

    // MARK: - Deep Links

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "river" else { return }

        switch url.host {
        case "pomodoro":
            switch url.pathComponents.dropFirst().first {
            case "start":
                timerService.startTimer()
            case "pause":
                timerService.pauseTimer()
            case "skip":
                timerService.skipPhase()
            default:
                break
            }
        case "dump":
            if PurchaseManager.shared.isPro {
                guard !voiceLocked else { return }
                surface = .idle
                toggleRecording()
            } else {
                showProUpgrade = true
            }
        case "plan":
            if PurchaseManager.shared.isPro {
                if dump != nil && !voiceLocked { endDump() }
                startPlanning()
            } else {
                showProUpgrade = true
            }
        default:
            break
        }
    }
}

@Observable @MainActor
final class StreamCaptures {
    static let shared = StreamCaptures()
    var guidedDump: GuidedDump?

    enum Input {
        case text(String)
        case audio(URL)
    }

    struct Receipt {
        var id = UUID()
        var original: String?
        var savedAt = Date()
        var tasks: [UUID] = []
        var notes: [UUID] = []
        var suggestions: [UUID: ConversationMemory.Suggestion] = [:]
        #if DEBUG
        var traceID: UUID?
        #endif
        var askedForRecall = false
        var reply: String?
        var previous: UUID?
        var acknowledgement: String?
        var recalled: [UUID] = []
        var relatedTasks: [UUID] = []
        var retrievalToken: UUID?
        var isIntroduction = false
        var nextIntroduction: Introduction?
        var offerCapture = false
        var objective: UUID?
        var projectToken: UUID?
        var planningRequest = false
        var proposal: Proposal?
        var editedTask: UUID?
        var proposedHours: ScheduleWindow?
        var hoursZone: String?
        var memoryChange: StreamMemory.Change?
        var memoryOutcome: String?
        var guidedReview = false
        var sweepUpdate: GuidedDump.Update?
        var supersededReply = false
        var dialogueVersion: String?
        var filing: StreamFiling.Result?
        var filingNotice: String?
        var clarifyFiling: UUID?
        var isEmpty: Bool { tasks.isEmpty && notes.isEmpty }
    }

    // Stable IDs stay on the phone. Luna only sees turn-local references.
    struct EditTarget: Equatable {
        let id: UUID
        let title: String
        let phrase: String?
        let anchor: String?
        let captured: Date?
        let zone: String?
        let alert: Date?
        let check: Date?
        let created: Date

        @MainActor init(_ task: FocusTask) {
            id = task.id
            title = task.title
            phrase = task.timingPhrase
            anchor = task.timingAnchor
            captured = task.capturedAt
            zone = task.captureTimeZone
            alert = TaskReminders.shared.next(task.id)
            check = TaskReminders.shared.checks[task.id]
            created = task.createdAt
        }
    }

    struct Proposal {
        let target: EditTarget
        let action: StreamDialogue.Edit.Action
        let title: String?
        let move: ReminderSuggestion.Move?
        let reminder: Date?
        let zone: String
        let generation: UUID?
        let question: String
        let button: String

        init?(_ edit: StreamDialogue.Edit, target: EditTarget, date: Date, zone: String, generation: UUID?) {
            guard zone == TimeZone.current.identifier else { return nil }
            self.target = target
            self.zone = zone
            self.generation = generation
            action = edit.action
            let name = "“" + target.title + "”"
            var prompt: String
            var moved: ReminderSuggestion.Move?
            var alert: Date?
            var renamed: String?
            switch action {
            case .moveEvent, .move:
                guard let value = edit.value,
                      let result = ReminderSuggestion.move(to: value, event: action == .moveEvent,
                        phrase: target.phrase, anchor: target.anchor, captured: date, zone: zone,
                        previous: target.alert, paired: target.check != nil) else { return nil }
                moved = result
                alert = result.reminder
                let day = result.label
                prompt = "Move " + name + " to " + day + "?"
                if let anchor = result.anchor {
                    let when = ["today", "tomorrow"].contains(anchor) ? anchor : "on " + anchor.capitalized
                    prompt = "With the event " + when + ", move " + name + " to " + day + "?"
                }
                button = "Move task"
            case .rename:
                guard let value = edit.value, value != target.title else { return nil }
                renamed = value
                prompt = "Rename " + name + " to “" + value + "”?"
                alert = target.check == nil ? target.alert : nil
                button = "Rename task"
            case .complete:
                prompt = "Mark " + name + " as done?"
                button = "Mark done"
            case .delete:
                prompt = "Remove " + name + " from Flow? Only the title can be restored."
                button = "Delete task"
            case .stopReminder:
                guard target.alert != nil else { return nil }
                prompt = "Stop reminders for " + name + " and keep the task?"
                button = "Stop reminders"
            case .remind:
                guard let value = edit.value,
                      let timing = ReminderSuggestion.resolve(value, captured: date, zone: zone),
                      !timing.preparation, let time = timing.time, time > Date() else { return nil }
                alert = time
                prompt = "Remind you about " + name + " on " + time.formatted() + "?"
                button = "Set reminder"
            }
            if let alert, action != .remind {
                prompt += " Your reminder will be set for " + alert.formatted() + "."
            } else if action == .remind && target.check != nil {
                prompt += " This replaces both reminders."
            } else if target.alert != nil && action != .stopReminder && action != .remind {
                prompt += " This will stop the existing reminders."
            }
            move = moved
            reminder = alert
            title = renamed
            question = prompt
        }
    }

    private(set) var applying = Set<UUID>()

    func decide(_ id: UUID, accept: Bool, in container: ModelContainer) async {
        guard let receipt = receipts[id], let change = receipt.proposal,
              applying.insert(id).inserted else { return }
        defer { applying.remove(id) }
        let target = change.target
        let taskID = target.id
        func finish(_ line: String, updated: Bool = false) {
            guard receipts[id] != nil else { return }
            receipts[id]?.proposal = nil
            receipts[id]?.reply = line
            if updated { receipts[id]?.editedTask = taskID }
            #if DEBUG
            ConversationHistory.shared.shown(receipt.traceID, [line])
            #endif
        }
        guard accept else { finish("I left it as it was."); return }
        let alerts = TaskReminders.shared
        await alerts.refresh()
        let db = ModelContext(container)
        db.autosaveEnabled = false
        do {
            let query = FetchDescriptor<FocusTask>(predicate: #Predicate { $0.id == taskID })
            let matches = try db.fetch(query)
            guard matches.count == 1, let task = matches.first,
                  !task.isCompleted, task.excludedFromPlanning != true,
                  receipts[id]?.proposal != nil, change.zone == TimeZone.current.identifier,
                  change.generation == nil || change.generation == StreamMemory.shared.generation,
                  (0..<900).contains(Date().timeIntervalSince(receipt.savedAt)),
                  !alerts.busy.contains(taskID), EditTarget(task) == target,
                  change.move?.time.map({ $0 > Date() }) ?? true,
                  change.reminder.map({ $0 > Date() }) ?? true else {
                finish("This may have changed. Check it in Flow before trying again.")
                return
            }
            let timer = FocusTimerService.shared
            if timer.isFocusing && (timer.focusedTaskTitle == nil || timer.focusedTaskTitle == task.title),
               change.action != .remind && change.action != .stopReminder {
                finish("Finish the focus session before changing this task.")
                return
            }
            let name = "“" + task.title + "”"
            var result: String
            switch change.action {
            case .complete:
                task.setCompleted(true)
                result = name + " is done."
            case .delete:
                db.insert(DeletedTask(from: task))
                db.delete(task)
                result = "I removed " + name + " from Flow."
            case .rename:
                guard let title = change.title else { return }
                task.streamCaptureID = id
                task.title = title
                result = "Renamed to “" + title + "”."
            case .moveEvent, .move:
                guard let move = change.move else { return }
                task.streamCaptureID = id
                task.timingAnchor = move.anchor
                task.timingPhrase = move.phrase
                task.captureTimeZone = change.zone
                task.capturedAt = receipt.savedAt
                result = name + " is now on " + move.label + "."
            case .stopReminder, .remind:
                result = ""
            }
            if db.hasChanges { try db.save() }
            if let date = change.reminder {
                do {
                    try await alerts.schedule(task, at: date)
                    result += (result.isEmpty ? "Reminder for " + name + " set for " : " Reminder set for ") + date.formatted() + "."
                } catch {
                    await alerts.refresh()
                    if change.action != .remind && alerts.next(taskID) == target.alert { alerts.cancel(taskID) }
                    result += " I couldn’t confirm the reminder. Check it in Flow."
                }
            } else if target.alert != nil || change.action == .delete || change.action == .complete {
                alerts.cancel(taskID)
                alerts.dismissSuggestion(taskID)
                await alerts.refresh()
                if alerts.next(taskID) != nil {
                    result += " I couldn’t confirm the reminders stopped. Check Flow."
                } else if change.action == .stopReminder {
                    result = "Reminders for " + name + " are off."
                }
            }
            finish(result.trimmingCharacters(in: .whitespaces), updated: change.action != .delete && change.action != .complete)
        } catch {
            finish("I couldn’t save that change. Check the task in Flow.")
        }
    }

    enum Stage { case queued, transcribing, sorting }

    struct Preview {
        let time: Date
        var words: String?
        var duration: TimeInterval?
        var recordingLabel: String {
            guard let duration, duration > 0 else { return "Voice note" }
            let seconds = Int(duration.rounded(.up))
            return String(format: "Voice note · %d:%02d", seconds / 60, seconds % 60)
        }
    }
    private(set) var previews: [UUID: Preview] = [:]
    private(set) var closed = Set<UUID>()

    func closePreview(_ id: UUID) {
        guard updates.contains(id) else { return }
        closed.insert(id)
    }

    private struct Stamp: Codable {
        let date: Date
        let zone: String
        let learning: String?
        let allowPlanning: Bool?
        let reminderConsent: String?
        var seconds: Double?
        var previous: UUID?
        var previousDate: Date?
        var priorStreamDate: Date?
        var interactive: Bool?
        var introduction: Introduction?
        var streamGeneration: UUID?
        var selectedMemory: UUID?
        var parentThoughtID: UUID?
        var subjectFingerprint: Data?
        var opening: StreamOpening?
        var guidedCapture: GuidedDump.Context?
        var answerTo: String?
        var dialogueVersion: String?
    }

    private let directory = URL.applicationSupportDirectory.appending(path: "PendingStream", directoryHint: .isDirectory)
    #if DEBUG
    private var debugAttempts: [UUID: UUID] = [:]
    private func beginAttempt(_ id: UUID, retry: Bool = false) {
        guard let preview = previews[id] else { return }
        debugAttempts[id] = ConversationHistory.shared.begin(preview.words == nil ? "Stream · Voice" : "Stream · Text",
                                                            input: preview.words ?? "", duration: preview.duration)
        let history = ConversationHistory.shared
        history.update(debugAttempts[id]) { $0.capture = id }
        if retry { history.event(id, "Retried") }
    }
    #endif
    private var scheduled = Set<UUID>()
    private var activeCount = 0
    private var waiting: ArraySlice<UUID> = []
    private let concurrencyLimit = 2
    enum Pause: String {
        case access = "Check your AI access in Settings, then try again."
        case limit = "You’ve reached the AI limit. Try again later."
        case tooLong = "This is too long to sort. Export it to keep a copy."
        case network = "Check your connection, then try again."
    }
    private(set) var failureReasons: [UUID: Pause] = [:]
    private(set) var failed = Set<UUID>()
    private(set) var introducing = Set<UUID>()
    private(set) var parents: [UUID: UUID] = [:]
    private var answering = Set<UUID>()
    private(set) var reviews = Set<UUID>()
    private enum CaptureIssue: Error { case checkWords }

    func recording(_ id: UUID) -> URL? {
        let url = path(id, "m4a")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // An approved edit supersedes the model text, even if the app is interrupted.
    func approve(_ id: UUID, words: String, in container: ModelContainer) throws {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard reviews.contains(id), !text.isEmpty, !scheduled.contains(id) else { return }
        try text.write(to: path(id, "approved"), atomically: true, encoding: .utf8)
        #if DEBUG
        ConversationHistory.shared.event(id, previews[id]?.words == text ? "Transcript accepted" : "Transcript corrected")
        #endif
        previews[id]?.words = text
        reviews.remove(id)
        retry(id, in: container)
    }

    func retryAudio(_ id: UUID, in container: ModelContainer) throws {
        guard reviews.contains(id), recording(id) != nil, !scheduled.contains(id) else { return }
        for ext in ["txt", "review"] {
            let url = path(id, ext)
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        }
        #if DEBUG
        ConversationHistory.shared.event(id, "Requested another transcription")
        #endif
        previews[id]?.words = nil
        reviews.remove(id)
        retry(id, in: container)
    }

    func discardReview(_ id: UUID) throws {
        guard reviews.contains(id), !scheduled.contains(id) else { return }
        for ext in ["m4a", "txt", "json", "review"] {
            let url = path(id, ext)
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        }
        #if DEBUG
        ConversationHistory.shared.event(id, "Discarded during transcript review")
        #endif
        previews[id] = nil
        introducing.remove(id)
        parents[id] = nil
        failed.remove(id)
        reviews.remove(id)
        closed.remove(id)
        updates.removeAll { $0 == id }
    }
    func decideMemory(_ id: UUID, accept: Bool, in container: ModelContainer) {
        guard let change = receipts[id]?.memoryChange else { return }
        guard accept else { receipts[id]?.memoryChange = nil; return }
        let memory = StreamMemory.shared
        guard memory.canApply(change) else {
            receipts[id]?.memoryChange = nil
            receipts[id]?.memoryOutcome = "This memory has changed. I left it alone."
            return
        }
        do {
            // Stop automatic learning from reintroducing the old quote. Explicitly
            // pinned journal items and the underlying notes remain the person's own.
            let context = ModelContext(container)
            context.autosaveEnabled = false
            var previousExpiry: [(JournalEntry, Date?)] = []
            if change.until == nil, let token = LearningConsent.current {
                let now = Date()
                let past = Date.distantPast
                let request = FetchDescriptor<JournalEntry>(predicate: #Predicate {
                    $0.learnedGeneration == token && $0.useForPlanning == nil && ($0.learnedUntil ?? past) > now
                })
                let prior = DailyRhythm.normalized(change.target.words)
                let rhythm = DailyRhythm.read(prior)
                for note in try context.fetch(request) {
                    let quote = DailyRhythm.normalized(note.learnedQuote ?? "")
                    if quote == prior || (rhythm != nil && DailyRhythm.read(quote) == rhythm) {
                        previousExpiry.append((note, note.learnedUntil))
                        note.learnedUntil = Date.distantPast
                    }
                }
                if context.hasChanges { try context.save() }
            }
            guard memory.apply(change) else {
                // A full profile or a failed archive write must not silently retire planning evidence.
                for (note, expiry) in previousExpiry { note.learnedUntil = expiry }
                if context.hasChanges {
                    do { try context.save() }
                    catch {
                        receipts[id]?.memoryOutcome = "This memory is unchanged, but I couldn’t restore its planning details."
                        return
                    }
                }
                receipts[id]?.memoryOutcome = "I couldn’t update this memory."
                return
            }
            receipts[id]?.memoryChange = nil
            receipts[id]?.memoryOutcome = change.action == .forget ? "Removed from memory." :
                change.action == .retire ? "I’ll stop treating this as current." : "Memory updated."
        } catch { receipts[id]?.memoryOutcome = "I couldn’t update this memory." }
    }

    func decideHours(_ id: UUID, accept: Bool) {
        guard let receipt = receipts[id], let window = receipt.proposedHours else { return }
        receipts[id]?.proposedHours = nil
        guard accept else {
            receipts[id]?.reply = "I’ve left your hours as they were."
            return
        }
        guard receipt.hoursZone == TimeZone.current.identifier,
              window.date == nil || Calendar.current.isDateInToday(receipt.savedAt) else {
            receipts[id]?.reply = "The day or time zone changed. Check your hours in Flow → Plan ahead."
            return
        }
        ScheduleWindow.add(window)
        receipts[id]?.reply = window.busy ? "I’ll keep that time clear in your draft." : "I’ll use those hours. See your draft in Flow → Plan ahead."
    }

    private(set) var receipts: [UUID: Receipt] = [:]
    private(set) var stages: [UUID: Stage] = [:]
    private(set) var updates: [UUID] = []

    func recoveryFile(for id: UUID) -> URL? {
        [path(id, "approved"), path(id, "txt"), path(id, "m4a")].first { FileManager.default.fileExists(atPath: $0.path) }
    }

    func failureMessage(for id: UUID) -> String {
        if reviews.contains(id) { return "Check the transcript" }
        if answering.contains(id) { return "I couldn’t reply." }
        return recoveryFile(for: id)?.pathExtension == "m4a" ? "I couldn’t turn this into text." : "I couldn’t sort this."
    }

    func publish(_ result: Receipt) {
        if !updates.contains(result.id) { updates.insert(result.id, at: 0) }
        receipts[result.id] = result
        // Only the current session owns annotations. Keep a late answer in the
        // receipt for review, but never attribute it to the visible dialogue.
        receipts[result.id]?.sweepUpdate = nil
        if let guide = guidedDump, guide.ids.contains(result.id), guide.awaiting != result.id {
            receipts[result.id]?.supersededReply = true
        }
        receipts[result.id]?.dialogueVersion = result.dialogueVersion ?? StreamMemory.shared.dialogueVersion
        if guidedDump?.awaiting == result.id {
            var trace: UUID?
            #if DEBUG
            trace = result.traceID
            ConversationHistory.shared.event(result.id, result.guidedReview ? "Guided review" : "Guided response")
            #endif
            let confirmation = result.proposal != nil || result.proposedHours != nil || result.memoryChange != nil
            guidedDump?.receive(result.id, reply: confirmation ? nil : result.reply,
                                wrapUp: result.guidedReview, traceID: trace, update: result.sweepUpdate)
            // The user might be in Flow when processing completes.
            if var saved = StreamCheckpoint.load(.shared), saved.guidedDump?.awaiting == result.id {
                saved.guidedDump = guidedDump
                saved.updated = .now
                try? saved.save()
            }
        }
        // The response may arrive after Stream disappears. Only advance the waiting turn.
        if var saved = StreamCheckpoint.load(.shared), saved.pending == result.id {
            saved.pending = nil
            saved.introduction = result.nextIntroduction
            if !result.isIntroduction, result.proposal == nil, result.proposedHours == nil,
               result.dialogueVersion == saved.version, result.retrievalToken == saved.generation,
               !result.planningRequest, let reply = result.reply, let end = reply.last, "?？؟".contains(end) {
                saved.answerTo = reply
            }
            saved.updated = .now
            if saved.introduction != nil || saved.answerTo != nil || !saved.draft.isEmpty || saved.audio != nil {
                try? saved.save()
            } else { StreamCheckpoint.clear() }
        }
        previews[result.id] = nil
        stages[result.id] = nil
    }

    /// Bound in-memory previews only. Pending and failed captures stay recoverable.
    func trimHistory() {
        for id in updates.filter({ receipts[$0] != nil }).dropFirst(20) { dismiss(id) }
    }

    // Don't let an earlier draft reappear in Recent thoughts after saving or discarding.
    func dismissIntroduction(endingAt id: UUID) {
        var cursor: UUID? = id
        while let key = cursor, let turn = receipts[key], turn.isIntroduction {
            cursor = turn.previous
            dismiss(key)
        }
    }

    func dismiss(_ id: UUID) {
        guard receipts.removeValue(forKey: id) != nil else { return }
        parents[id] = nil
        closed.remove(id)
        updates.removeAll { $0 == id }
    }

    func retry(_ id: UUID, in container: ModelContainer) {
        guard failed.contains(id) else { return }
        #if DEBUG
        beginAttempt(id, retry: true)
        #endif
        start(id, in: container)
    }

    func save(_ input: Input, in container: ModelContainer, showReceipt: Bool = true, duration: TimeInterval? = nil, previous: UUID? = nil, introduction: Introduction? = nil, selectedMemory: UUID? = nil, opening: StreamOpening? = nil, answerTo: String? = nil, parentThoughtID: UUID? = nil, guided: GuidedDump.Context? = nil) throws -> UUID {
        let id = UUID()
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        let stamp = path(id, "json")
        let audio: Bool
        if case .audio = input { audio = true } else { audio = false }
        let captured = Date()
        let rememberTurn = showReceipt && introduction == nil && StreamMemory.shared.generation != nil
        var subjectFingerprint: Data?
        if let parent = parentThoughtID {
            let request = FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.id == parent })
            let sources = try container.mainContext.fetch(request)
            if sources.count == 1, let source = sources.first {
                subjectFingerprint = SharedSubjects.fingerprint(source)
            }
        }
        let metadata = try JSONEncoder().encode(Stamp(date: captured, zone: TimeZone.current.identifier,
            learning: showReceipt ? LearningConsent.current : nil, allowPlanning: showReceipt && audio,
            reminderConsent: showReceipt && introduction == nil && TaskReminders.shared.allowed ? SmartReminderPolicy.consent : nil,
            seconds: audio ? duration : nil, previous: previous,
            previousDate: previous.flatMap { receipts[$0]?.savedAt },
            priorStreamDate: rememberTurn ? StreamMemory.shared.lastMessage(before: captured) : nil,
            interactive: showReceipt, introduction: introduction,
            streamGeneration: showReceipt && introduction == nil ? StreamMemory.shared.generation : nil,
            selectedMemory: selectedMemory, parentThoughtID: parentThoughtID, subjectFingerprint: subjectFingerprint, opening: opening,
            guidedCapture: guided, answerTo: answerTo, dialogueVersion: StreamMemory.shared.dialogueVersion))
        try metadata.write(to: stamp, options: .atomic)
        do {
            switch input {
            case .text(let text):
                try text.write(to: path(id, "txt"), atomically: true, encoding: .utf8)
            case .audio(let url):
                try files.moveItem(at: url, to: path(id, "m4a"))
            }
        } catch {
            try? files.removeItem(at: stamp)
            throw error
        }
        if rememberTurn { StreamMemory.shared.recordMessage(at: captured) }
        parents[id] = previous
        if introduction != nil { introducing.insert(id) }
        if showReceipt {
            switch input {
            case .text(let text): previews[id] = Preview(time: .now, words: text)
            case .audio: previews[id] = Preview(time: .now, duration: duration)
            }
            updates.insert(id, at: 0)
            #if DEBUG
            if guided == nil || !GuidedDump.privateTurn(previews[id]?.words ?? "") {
                beginAttempt(id)
            }
            #endif
        }
        start(id, in: container)
        return id
    }

    private func path(_ id: UUID, _ ext: String) -> URL {
        directory.appending(path: id.uuidString).appendingPathExtension(ext)
    }

    func resume(in container: ModelContainer) {
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for file in files {
            if ["txt", "m4a", "approved"].contains(file.pathExtension), let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) {
                guard !failed.contains(id), !scheduled.contains(id) else { continue }
                if !updates.contains(id) { updates.append(id) }
                if let url = recoveryFile(for: id) {
                    let date = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
                    previews[id] = Preview(time: date ?? .now, words: url.pathExtension != "m4a" ? try? String(contentsOf: url, encoding: .utf8) : nil)
                }
                start(id, in: container)
            }
        }
    }

    private func start(_ id: UUID, in container: ModelContainer) {
        guard scheduled.insert(id).inserted else { return }
        answering.remove(id)
        stages[id] = .queued
        failureReasons[id] = nil
        failed.remove(id)
        waiting.append(id)
        processNext(in: container)
    }

    private func processNext(in container: ModelContainer) {
        guard activeCount < concurrencyLimit, let id = waiting.popFirst() else { return }
        if waiting.isEmpty { waiting = [] }
        activeCount += 1
        Task {
            #if DEBUG
            let history = ConversationHistory.shared
            let trace = debugAttempts.removeValue(forKey: id)
            #endif
            defer {
                stages[id] = nil
                scheduled.remove(id)
                activeCount -= 1
                processNext(in: container)
            }
            do {
                let context = ModelContext(container)
                context.autosaveEnabled = false
                // Also recognize imports written by the earlier first-item marker scheme.
                let imports = FetchDescriptor<CaptureImport>(predicate: #Predicate { $0.id == id })
                let tasks = FetchDescriptor<FocusTask>(predicate: #Predicate { $0.id == id })
                let notes = FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.id == id })
                if try context.fetchCount(imports) == 0 && context.fetchCount(tasks) == 0 && context.fetchCount(notes) == 0 {
                    let stamp = try? JSONDecoder().decode(Stamp.self, from: Data(contentsOf: path(id, "json")))
                    #if DEBUG
                    var saved = try await ConversationHistory.$current.withValue(trace) {
                        try await sort(id, in: context, stamp: stamp)
                    }
                    saved.traceID = trace
                    history.finish(trace, saved.reply != nil && saved.isEmpty ? "Replied" : saved.planningRequest ? "Opened planning" : "Saved")
                    #else
                    let saved = try await sort(id, in: context, stamp: stamp)
                    #endif
                    if updates.contains(id) {
                        // Never give a stale response a fresh memory version at publication.
                        var receipt = saved
                        receipt.dialogueVersion = stamp?.dialogueVersion ?? ""
                        publish(receipt)
                    }
                } else if receipts[id] == nil {
                    // A previous save succeeded but cleanup was interrupted.
                    previews[id] = nil
                    closed.remove(id)
                    updates.removeAll { $0 == id }
                }
                answering.remove(id)
                introducing.remove(id)
                for ext in ["m4a", "txt", "approved", "review", "json"] {
                    let file = path(id, ext)
                    if FileManager.default.fileExists(atPath: file.path) {
                        try? FileManager.default.removeItem(at: file)
                    }
                }
            } catch {
                #if DEBUG
                history.finish(trace, error is CaptureIssue ? "Needs review" : (error as? AIPlanningService.PlanningError)?.errorDescription ?? "Could not process this thought")
                #endif
                if error is CaptureIssue { reviews.insert(id) }
                if let issue = error as? AIPlanningService.PlanningError {
                    switch issue {
                    case .notAuthorized: failureReasons[id] = .access
                    case .rateLimited: failureReasons[id] = .limit
                    case .tooLarge: failureReasons[id] = .tooLong
                    case .networkError: failureReasons[id] = .network
                    default: break
                    }
                }
                if !updates.contains(id) { updates.append(id) }
                closed.remove(id)
                failed.insert(id)
            }
        }
    }

    func exchanges(before id: UUID?, at reference: Date = .now, requiring version: String? = nil, guided: Bool = false) -> [StreamDialogue.Exchange] {
        var cursor = id
        var turns: [StreamDialogue.Exchange] = []
        while let key = cursor, let turn = receipts[key], turns.count < (guided ? GuidedDump.recentLimit : 4),
              version == nil || version == turn.dialogueVersion,
              (0..<900).contains(reference.timeIntervalSince(turn.savedAt)), let words = turn.original {
            if guided && (!StreamMemory.permitsMemory(words) || GuidedDump.privateTurn(words)) { break }
            var reply = turn.supersededReply ? "" : (turn.reply ?? "")
            if reply.isEmpty && !turn.isEmpty {
                var facts = [String]()
                if !turn.tasks.isEmpty { facts.append("Saved in Flow.") }
                if !turn.notes.isEmpty { facts.append("Saved in Thoughts.") }
                let reminders = TaskReminders.shared
                if turn.tasks.count == 1, let task = turn.tasks.first,
                   let next = reminders.next(task) {
                    facts.append(reminders.allowed ? "Reminder set for " + next.formatted() + "." : "Alerts are off.")
                }
                reply = facts.joined(separator: " ")
            }
            if let question = turn.nextIntroduction?.prompt, question != reply { reply += " " + question }
            turns.append(.init(person: words, river: reply))
            cursor = turn.previous
        }
        return turns.reversed()
    }

    func undoFiling(_ id: UUID, in container: ModelContainer) throws {
        guard let change = receipts[id]?.filing else { throw StreamFiling.Invalid.changed }
        let db = ModelContext(container)
        db.autosaveEnabled = false
        _ = try StreamFiling.revise(change, in: db)
        try db.save()
        receipts[id]?.filing = nil
        receipts[id]?.filingNotice = "Project links undone."
    }

    // Resolve only the immediately preceding filing. Do not turn an ambiguous
    // correction into a new task or guess among unrelated projects.
    private func reviseFiling(_ original: String, stamp: Stamp, id: UUID, in db: ModelContext) throws -> Receipt? {
        guard let previous = stamp.previous, let last = receipts[previous],
              last.dialogueVersion == stamp.dialogueVersion else { return nil }
        let origin = last.clarifyFiling ?? previous
        guard let receipt = receipts[origin], let change = receipt.filing,
              receipt.dialogueVersion == stamp.dialogueVersion,
              (0..<900).contains(stamp.date.timeIntervalSince(receipt.savedAt)) else { return nil }
        let words = StreamFiling.key(original).trimmingCharacters(in: .punctuationCharacters)
        let undo = ["undo that", "undo filing", "undo that filing"].contains(words)
        let prefix = ["actually, i meant ", "i meant ", "that belongs in "].first { words.hasPrefix($0) }
        guard undo || prefix != nil || last.clarifyFiling != nil else { return nil }
        var result = Receipt(id: id, original: original, savedAt: stamp.date, previous: previous)
        var destination: Project?
        if !undo {
            let name = String(words.dropFirst(prefix?.count ?? 0))
            let other = name == "the other one" || name == "the other project"
            let projects = try db.fetch(FetchDescriptor<Project>()).filter { $0.resolvedStatus != .done }
            let matches = projects.filter { project in
                if other { return projects.count == 2 && change.names[project.id] == nil }
                return StreamFiling.key(project.name) == name
            }
            // A correction like “I meant Saturday” belongs to the regular task editor.
            if matches.isEmpty && !other && prefix != "that belongs in " { return nil }
            if change.names.count != 1 {
                result.reply = "That message included several projects. I’ve left those links unchanged."
            } else if matches.count == 1 {
                destination = matches[0]
            } else {
                result.reply = "Which project did you mean? I’ve left the links unchanged."
                result.clarifyFiling = origin
            }
        }
        var applied = false
        if undo || destination != nil {
            do {
                result.filing = try StreamFiling.revise(change, to: destination, in: db)
                applied = true
                if undo { result.reply = "Project links undone." }
            } catch StreamFiling.Invalid.changed {
                result.reply = "Those items have changed. I left them as they are."
            }
        }
        db.insert(CaptureImport(id: id))
        try db.save()
        if applied { receipts[origin]?.filing = nil }
        return result
    }

    private func sort(_ id: UUID, in context: ModelContext, stamp: Stamp?) async throws -> Receipt {
        // An abandoned interview must not feed a replacement profile or account.
        func obsoleteInterview() -> Bool {
            guard let stamp, stamp.introduction != nil else { return false }
            return stamp.learning != LearningConsent.current ||
                (stamp.dialogueVersion ?? "") != StreamMemory.shared.dialogueVersion
        }
        func endInterview() throws -> Receipt {
            context.insert(CaptureImport(id: id))
            try context.save()
            return Receipt(id: id, reply: "Your memory settings changed. I closed the old introduction.", isIntroduction: true)
        }
        if obsoleteInterview() { return try endInterview() }
        if stamp?.introduction != nil { introducing.insert(id) }
        let approved = FileManager.default.fileExists(atPath: path(id, "approved").path)
        let textFile = path(id, approved ? "approved" : "txt")
        let audioFile = path(id, "m4a")
        let service = AIPlanningService.shared
        if !FileManager.default.fileExists(atPath: textFile.path) {
            stages[id] = .transcribing
            #if DEBUG
            let began = Date()
            defer {
                ConversationHistory.shared.update(ConversationHistory.current) { $0.transcriptionSeconds = Date().timeIntervalSince(began) }
            }
            #endif
            let transcript = try await service.transcribe(audioFileURL: audioFile)
            #if DEBUG
            if stamp?.guidedCapture != nil && GuidedDump.privateTurn(transcript) {
                ConversationHistory.shared.forgetCapture(id)
            } else {
                ConversationHistory.shared.update(ConversationHistory.current) { $0.input = transcript }
            }
            #endif
            guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AIPlanningService.PlanningError.invalidResponse
            }
            try transcript.write(to: textFile, atomically: true, encoding: .utf8)

        }
        if obsoleteInterview() { return try endInterview() }
        stages[id] = .sorting
        let original = try String(contentsOf: textFile, encoding: .utf8)
        if updates.contains(id) { previews[id]?.words = original }
        if stamp?.guidedCapture != nil {
            let omit = GuidedDump.privateTurn(original)
            if omit || GuidedDump.explicitStop(original) {
                #if DEBUG
                if omit { ConversationHistory.shared.forgetCapture(id) }
                #endif
                context.insert(CaptureImport(id: id))
                try context.save()
                return Receipt(id: id, original: omit ? nil : original, savedAt: stamp?.date ?? .now,
                    reply: omit ? "I’ll leave that out." : nil, previous: stamp?.previous, guidedReview: !omit)
            }
        }
        let voice = stamp?.allowPlanning == true || recording(id) != nil
        let flag = path(id, "review")
        if voice && !approved && (FileManager.default.fileExists(atPath: flag.path)
            || StreamPolicy.needsReview(original, seconds: stamp?.seconds)) {
            try Data().write(to: flag, options: .atomic)
            throw CaptureIssue.checkWords
        }
        var open = FetchDescriptor<FocusTask>(predicate: #Predicate { !$0.isCompleted })
        let generation = LearningConsent.current
        let learning = generation != nil && generation == stamp?.learning
        let result: ClassificationResult
        var reply: String?
        var filingRefs = StreamFiling()
        var filingEnvelope: StreamFiling.Envelope?
        var projectLink: ProjectLink?
        var projectRoots = [String: UUID]()
        var existingSteps = [String: UUID]()
        var projectToken: UUID?
        var excerpts: [StreamMemory.Entry] = []
        var memoryChange: StreamMemory.Change?
        var recalled: [UUID] = []
        var projectEvidence = Set<UUID>()
        var paraphrase: (id: UUID, clue: StreamMemory.ProjectClue)?
        var guidedReview = false
        var sweepUpdate: GuidedDump.Update?
        var singleProject: UUID?
        var relatedTasks: [UUID] = []
        let memory = StreamMemory.shared
        let revision = memory.revision
        func commitExcerpts() {
            guard let stamp, memory.acceptsCapture(token: stamp.streamGeneration, version: stamp.dialogueVersion) else { return }
            memory.remember(excerpts, token: stamp.streamGeneration)
            #if DEBUG
            if stamp.guidedCapture != nil {
                let kinds = memory.entries.filter { $0.id == id || $0.captureID == id }.map { $0.kind.rawValue }
                let outcome = memory.storageError ? "storage failed" : kinds.isEmpty ? "no new excerpt" : kinds.joined(separator: ", ")
                ConversationHistory.shared.event(id, "Stream memory · " + outcome)
            }
            #endif
        }
        if let stamp, stamp.interactive == true {
            answering.insert(id)
            let meeting = stamp.introduction != nil
            if !meeting, stamp.parentThoughtID == nil, stamp.zone == TimeZone.current.identifier,
               let hours = ScheduleWindow.parse(original, at: stamp.date, zone: stamp.zone) {
                context.insert(CaptureImport(id: id))
                try context.save()
                return Receipt(id: id, original: original, savedAt: stamp.date,
                               reply: hours.busy ? "Keep that time clear?" : "Use those hours to plan your tasks?",
                               previous: stamp.previous, proposedHours: hours, hoursZone: stamp.zone)
            }
            var enabled = Personalization.enabled && !meeting && stamp.streamGeneration != nil && stamp.streamGeneration == memory.generation
            let switched = !meeting && stamp.guidedCapture == nil && StreamOpening.changesSubject(original)
            let sameVersion = (stamp.dialogueVersion ?? "") == memory.dialogueVersion
            if enabled, sameVersion, stamp.parentThoughtID == nil, stamp.guidedCapture == nil,
               let correction = try reviseFiling(original, stamp: stamp, id: id, in: context) {
                return correction
            }
            let opening: StreamOpening? = switched || !sameVersion ? nil : stamp.opening.flatMap { value in
                guard value.task == nil else { return nil }
                return value.memoryID == nil || (enabled && value.valid(in: memory)) ? value : nil
            }
            let requestContext = PlanningContext.current(openTaskCount: 0)
            let clock = requestContext.clock
            // A direct answer opens a read-only conversation. Never route "yes"
            // through the importer, even if the model returns a proposed action.
            if !meeting, stamp.parentThoughtID == nil, let prompt = stamp.opening,
               let source = prompt.task, StreamOpening.acceptsHelp(original) {
                func subject() throws -> String? {
                    guard enabled, stamp.streamGeneration == memory.generation,
                          stamp.dialogueVersion == memory.dialogueVersion,
                          UserDefaults.standard.object(forKey: StreamOpening.enabledKey) as? Bool != false else { return nil }
                    let tasks = try context.fetch(open)
                    guard StreamOpening.taskSource(tasks) == source else { return nil }
                    return tasks.first(where: { $0.id == source.id })?.title
                }
                var line = "That suggestion has expired. Which task did you mean?"
                if let title = try subject() {
                    let input = StreamDialogue.assemble(original, recent: [], introduction: nil,
                        memories: [["kind": "followUpTask", "title": title]], opening: prompt.question, clock: clock)
                    let request = try StreamDialogue.request(input)
                    let raw = try await service.callClaudeRaw(brainDump: request.brainDump, context: requestContext,
                                                             systemPrompt: request.systemPrompt)
                    let data = ThoughtClassificationService.stripCodeFences(raw)
                    if try subject() == title {
                        if let answer = StreamDialogue.read(data, message: original, meeting: false, revising: false),
                           answer.mode == .talk, !answer.reply.isEmpty {
                            line = answer.reply
                            relatedTasks = [source.id]
                        } else { line = "The task is “" + title + "”. Where are you stuck?" }
                    }
                }
                context.insert(CaptureImport(id: id))
                try context.save()
                return Receipt(id: id, original: original, savedAt: stamp.date, reply: line,
                               previous: stamp.previous, relatedTasks: relatedTasks, retrievalToken: stamp.streamGeneration)
            }
            let sent = TimeZone(identifier: stamp.zone).map { RiverTime(stamp.date, zone: $0) }
            let guided = enabled && sameVersion && stamp.guidedCapture != nil
            let conversation = switched || !sameVersion ? [] : exchanges(before: stamp.previous, at: stamp.date,
                requiring: memory.dialogueVersion, guided: guided)
            // A longer dialogue window must not widen the scope of editable task targets.
            let recent = Array(conversation.suffix(4))
            var hints: [[String: String]] = []
            var targets = [String: EditTarget]()
            var currentIDs = [UUID]()
            var cursor = stamp.previous
            var recentIDs = Set<UUID>()
            for _ in recent {
                guard let key = cursor, let turn = receipts[key] else { break }
                recentIDs.insert(key)
                if let edited = turn.editedTask { currentIDs.append(edited) }
                currentIDs += turn.tasks
                cursor = turn.previous
            }
            var subjectMatches = [UUID: String]()
            var candidates = [FocusTask]()
            if !meeting && !currentIDs.isEmpty {
                let ids = currentIDs
                let descriptor = FetchDescriptor<FocusTask>(predicate: #Predicate { ids.contains($0.id) })
                let active = try context.fetch(descriptor)
                candidates = ids.compactMap { id in active.first { $0.id == id } }
            }
            if let parent = stamp.parentThoughtID {
                let request = FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.id == parent })
                let sources = try context.fetch(request)
                if sources.count == 1, let source = sources.first {
                    var hint = ["kind": "selectedThought", "person": String(source.text.prefix(2000)),
                                "saved": source.createdAt.formatted(date: .abbreviated, time: .omitted)]
                    hint["subject"] = SharedSubjects.approvedSubject(source, fingerprint: stamp.subjectFingerprint)
                    hints.append(hint)
                }
            } else if enabled {
                let recentWords = Set(recent.map(\.person))
                let excluded = Set(memory.entries.filter { recentWords.contains($0.words) }.map(\.id))
                let prior = recent.isEmpty ? nil : stamp.previous.flatMap { receipts[$0] }.flatMap {
                    $0.retrievalToken == stamp.streamGeneration ? $0 : nil
                }
                var matches = memory.relevant(to: original, token: stamp.streamGeneration,
                    selected: stamp.selectedMemory, opening: opening?.memoryID,
                    previous: prior?.recalled ?? [], excluding: excluded, now: clock.instant)
                let liveRecall = { Personalization.enabled && memory.generation == stamp.streamGeneration }
                let pinned = stamp.selectedMemory ?? opening?.memoryID.flatMap { id in
                    matches.contains(where: { $0.id == id }) ? id : nil
                }
                let searchQuestion = sameVersion && !switched ? (opening?.question ?? stamp.answerTo) : nil
                let selection = try await RecallReview.select(original, memory: memory,
                    token: stamp.streamGeneration, captured: stamp.date, excluding: excluded,
                    baseline: matches, pinned: pinned, recent: recent.last,
                    answering: prior?.askedForRecall == true || searchQuestion != nil,
                    question: searchQuestion, offered: opening?.memoryID, isEnabled: liveRecall,
                    send: { prompt, input in try await service.requestContextJSON(prompt: prompt, input: input) })
                try Task.checkCancellation()
                enabled = enabled && memory.generation == stamp.streamGeneration && !memory.storageError
                    && (stamp.dialogueVersion ?? "") == memory.dialogueVersion
                switch selection {
                case .context(let entries):
                    matches = enabled && memory.revision == revision && liveRecall() ? entries : []
                case .clarify(let question):
                    // A clarification is one complete conversational turn. No classification,
                    // task write, thread proposal or reminder may be inferred from it.
                    guard enabled && memory.revision == revision && liveRecall() else {
                        matches = []
                        break
                    }
                    context.insert(CaptureImport(id: id))
                    try context.save()
                    var receipt = Receipt(id: id, original: original, savedAt: stamp.date, reply: question,
                                          previous: stamp.previous, retrievalToken: stamp.streamGeneration)
                    receipt.askedForRecall = true
                    return receipt
                }
                recalled = matches.map(\.id)
                if enabled && StreamMemory.permitsMemory(original) {
                    // The selector excludes excerpts already present in recent turns.
                    // Only count those actual turns, never an identical unrelated quote.
                    let projects = matches.filter { $0.kind == .project }
                    if projects.count == 1 { singleProject = projects.first?.id }
                    projectEvidence = Set(recalled)
                    projectEvidence.formUnion(recentIDs)
                }
                hints = StreamMemory.hints(matches, now: .now, zone: clock.calendar.timeZone)
                let continuing = StreamMemory.followsThread(original)
                if enabled && !memory.storageError && StreamMemory.permitsMemory(original) &&
                    (!StreamMemory.terms(original).isEmpty || continuing) {
                    var eligible = FetchDescriptor<FocusTask>(
                        predicate: #Predicate { !$0.isCompleted && ($0.excludedFromPlanning ?? false) == false },
                        sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
                    eligible.fetchLimit = 80
                    let open = ((try? context.fetch(eligible)) ?? []).filter { !currentIDs.contains($0.id) }
                    var ids = StreamMemory.rankedIDs(open.map { ($0.id, String($0.title.prefix(160))) }, for: original)
                    if let subjects = try? SharedSubjects.load(open, in: context) {
                        for task in open {
                            subjectMatches[task.id] = subjects.match(task, message: original, purpose: .stream, at: stamp.date)
                        }
                        let named = open.filter { subjectMatches[$0.id] != nil }.map(\.id)
                        // Preserve precise title matches within the named subject.
                        if !named.isEmpty {
                            let specific = ids.filter { subjectMatches[$0] != nil }
                            ids = Array((specific + named.filter { !specific.contains($0) }).prefix(2))
                        }
                    }
                    if ids.isEmpty && continuing && matches.isEmpty {
                        ids = prior?.relatedTasks ?? []
                    }
                    let related = ids.compactMap { id in open.first { $0.id == id } }
                    relatedTasks = related.map(\.id)
                    candidates = related + candidates
                }
            }
            // Keep a single objective available beyond the four raw exchanges.
            // Across sessions only an opt-in matching task can reopen a project.
            let previous = recent.isEmpty || meeting ? nil : stamp.previous.flatMap { receipts[$0] }
            let carried = previous.flatMap { turn -> UUID? in
                guard turn.projectToken == nil || (enabled && turn.projectToken == memory.generation) else { return nil }
                return turn.objective
            }
            let rootIDs = Set(candidates.compactMap(\.projectID) + [carried].compactMap { $0 })
            if !rootIDs.isEmpty {
                let ids = Array(rootIDs)
                let descriptor = FetchDescriptor<FocusTask>(predicate: #Predicate { ids.contains($0.id) })
                let roots = try context.fetch(descriptor).filter { $0.isProjectGoal && !$0.isCompleted && $0.excludedFromPlanning != true }
                let root = roots.first { $0.id == carried } ?? (roots.count == 1 ? roots.first : nil)
                if let root {
                    let rootID = root.id
                    let fromThread = currentIDs.contains(rootID) || (rootID == carried && previous?.projectToken == nil)
                    if fromThread || enabled {
                        projectRoots["P1"] = rootID
                        projectToken = fromThread ? nil : stamp.streamGeneration
                        var hint = ["kind": "project", "goal": "P1",
                                    "objective": PlanningRitualService.taskContext(root, alert: nil)]
                        let steps = try FocusTask.projectSteps(rootID, in: context)
                        let constraints = steps.filter { ReminderSuggestion.minimumDays($0.timingPhrase) != nil }
                        let other = steps.filter { ReminderSuggestion.minimumDays($0.timingPhrase) == nil }
                        hint["existingSteps"] = (constraints + other).prefix(10).enumerated().map { index, step in
                            let key = "S" + String(index + 1)
                            existingSteps[key] = step.id
                            return key + " " + String(step.projectSummary.prefix(180))
                        }.joined(separator: " • ")
                        hints.append(hint)
                        candidates.append(root)
                    }
                }
            }
            var seen = Set<UUID>()
            for task in candidates where !task.isCompleted && task.excludedFromPlanning != true && seen.insert(task.id).inserted {
                let key = "T" + String(targets.count + 1)
                let target = EditTarget(task)
                targets[key] = target
                var hint = ["kind": "openTask", "target": key,
                            "title": PlanningRitualService.taskContext(task, alert: target.alert)]
                hint["subject"] = subjectMatches[task.id]
                hint["eventDay"] = target.anchor
                hints.append(hint)
                if targets.count == 6 { break }
            }
            let stillCurrent = (stamp.dialogueVersion ?? "") == memory.dialogueVersion
            let cue = stillCurrent && !switched && opening?.valid(in: memory) != false ?
                (opening?.questionForReply(original) ?? (enabled ? stamp.answerTo : nil)) : nil
            // State may have changed while the optional selector was running. Do not
            // carry earlier targets or project references across a memory reset.
            if !stillCurrent {
                hints.removeAll()
                targets.removeAll()
                projectRoots.removeAll()
                existingSteps.removeAll()
                projectEvidence.removeAll()
                recalled.removeAll()
                relatedTasks.removeAll()
                singleProject = nil
                enabled = false
            }
            let guide = enabled && stillCurrent && !meeting ? stamp.guidedCapture.map {
                guidedDump?.context(for: id, queued: $0) ?? $0
            } : nil
            let allowFiling = enabled && stillCurrent && !meeting && stamp.parentThoughtID == nil &&
                guide == nil && StreamMemory.permitsMemory(original) && !GuidedDump.privateTurn(original) &&
                memory.acceptsCapture(token: stamp.streamGeneration, version: stamp.dialogueVersion)
            if allowFiling {
                let terms = StreamMemory.terms(original)
                let recentNames = recent.suffix(1).map(\.person).joined(separator: " ")
                let search = StreamFiling.key(original + (StreamMemory.followsThread(original) ? " " + recentNames : ""))
                filingRefs = try StreamFiling.references(in: context, safe: StreamMemory.permitsMemory) { title in
                    guard StreamMemory.permitsMemory(title), !title.isEmpty else { return false }
                    return search.contains(StreamFiling.key(title)) || !StreamMemory.terms(title).isDisjoint(with: terms)
                }
                hints += filingRefs.hints
            }
            let input = StreamDialogue.assemble(original, recent: stillCurrent ? conversation : [],
                introduction: stamp.introduction,
                profile: meeting ? (memory.profile(at: .now) ?? "") :
                    (enabled ? memory.streamProfile(selected: Set(recalled), at: .now) : ""),
                memories: hints, opening: cue, clock: clock, captured: sent,
                previousMessage: stillCurrent ? stamp.previousDate ?? (enabled ? stamp.priorStreamDate : nil) : nil,
                guided: guide)
            let revising = stamp.introduction?.addingToDraft == true
            let request = try StreamDialogue.request(input, revising: revising,
                learningRules: learning && generation == LearningConsent.current && stillCurrent ? ConversationMemory.capturePrompt : "",
                memoryRules: enabled ? StreamMemory.threadRules : "", changeRules: StreamMemory.changeRules,
                projectRules: singleProject == nil ? "" : StreamMemory.projectInstructions)
            let raw = try await service.callClaudeRaw(brainDump: request.brainDump, context: requestContext,
                                                     systemPrompt: request.systemPrompt)
            if obsoleteInterview() { return try endInterview() }
            let data = ThoughtClassificationService.stripCodeFences(raw)
            let projectAnswer = try? JSONDecoder().decode(StreamFiling.Envelope.self, from: data)
            let canFile = allowFiling && Personalization.enabled && revision == memory.revision &&
                memory.acceptsCapture(token: stamp.streamGeneration, version: stamp.dialogueVersion)
            if !meeting, let projectAnswer, projectAnswer.mode == "project" {
                var receipt = Receipt(id: id, original: original, savedAt: stamp.date, previous: stamp.previous)
                if canFile {
                    receipt.filing = try filingRefs.apply(projectAnswer, source: original, tasks: [], notes: [], in: context)
                }
                if receipt.filing == nil { receipt.reply = "I didn’t change any project links." }
                context.insert(CaptureImport(id: id))
                try context.save()
                return receipt
            }
            guard let answer = StreamDialogue.read(data, message: original, meeting: meeting, revising: revising, guided: input.guidedCapture != nil) else {
                throw AIPlanningService.PlanningError.invalidResponse
            }
            guidedReview = guide != nil && GuidedDump.wrapUp(data)
            if let guide, memory.acceptsCapture(token: stamp.streamGeneration, version: stamp.dialogueVersion),
               !StreamMemory.requestsChange(data, message: original) {
                sweepUpdate = GuidedDump.Update.read(data, source: original, context: guide)
            }
            if !meeting { projectLink = ProjectLink.read(data) }
            if let singleProject, let clue = StreamMemory.ProjectClue.read(data), original.contains(clue.phrase) {
                paraphrase = (singleProject, clue)
            }
            if answer.mode == .edit {
                var proposal: Proposal?
                if let edit = answer.edit, let target = targets[edit.target] {
                    let token = currentIDs.contains(target.id) ? nil : stamp.streamGeneration
                    if token == nil || token == memory.generation {
                        proposal = Proposal(edit, target: target, date: stamp.date, zone: stamp.zone, generation: token)
                    }
                }
                context.insert(CaptureImport(id: id))
                try context.save()
                let fallback = targets.isEmpty ? "Which open task do you want to change?" :
                    "I’m not sure which change to make. Can you give me the task name and the change?"
                return Receipt(id: id, original: original, savedAt: stamp.date, reply: proposal?.question ?? fallback,
                               previous: stamp.previous, recalled: recalled, relatedTasks: relatedTasks, retrievalToken: stamp.streamGeneration, proposal: proposal)
            }
            if enabled && stillCurrent && memory.acceptsCapture(token: stamp.streamGeneration, version: stamp.dialogueVersion) {
                // Proposals that modify an existing fact still require the exact revision.
                if revision == memory.revision {
                    var calendar = Calendar.current
                    calendar.timeZone = TimeZone(identifier: stamp.zone) ?? .current
                    memoryChange = memory.proposal(data, message: original, shown: Set(recalled), captured: stamp.date, calendar: calendar)
                }
                if memoryChange == nil, input.guidedCapture != nil {
                    let statements = learning && generation == LearningConsent.current
                        ? ConversationMemory.excerpts(data, source: original) : []
                    excerpts = StreamMemory.guidedEntries(data, source: original, reply: answer.reply,
                        id: id, date: stamp.date, statements: statements)
                } else if memoryChange == nil, revision == memory.revision,
                          !StreamMemory.requestsChange(data, message: original),
                          let candidate = StreamMemory.candidate(data, source: original,
                              reply: answer.reply, id: id, date: stamp.date) {
                    excerpts = [candidate]
                }
            }
            // A complete statement of an existing pattern is never a new task.
            // Planning learning uses its usual editable Journal source.
            let isRhythm = !meeting && memoryChange == nil && answer.mode != .review && DailyRhythm.read(original) != nil
            let learnRhythm = learning && generation == LearningConsent.current
            switch isRhythm ? (learnRhythm ? StreamDialogue.Mode.save : .talk) : answer.mode {
            case .review, .edit:
                if voice && !approved {
                    try Data().write(to: flag, options: .atomic)
                    throw CaptureIssue.checkWords
                }
                throw AIPlanningService.PlanningError.invalidResponse
            case .talk, .plan:
                let ended = answer.introductionStep == .stop || answer.introductionStep == .capture
                let follow = stamp.introduction?.following(answer, message: original)
                let next = follow?.prompt == nil && follow?.summary?.isEmpty != false ? nil : follow
                let replacedQuestion = meeting && !ended && answer.reply.contains(where: { "?？؟".contains($0) })
                var additions = [UUID]()
                if answer.mode == .talk, let parent = stamp.parentThoughtID {
                    let item = JournalEntry(text: original, type: .reflection)
                    item.parentThoughtID = parent
                    item.streamCaptureID = id
                    context.insert(item)
                    additions.append(item.id)
                }
                context.insert(CaptureImport(id: id))
                try context.save()
                if answer.mode == .talk { commitExcerpts() }
                return Receipt(id: id, original: original, savedAt: stamp.date, notes: additions, reply: (answer.mode == .plan && input.guidedCapture == nil) || replacedQuestion ? nil : answer.reply,
                    previous: stamp.previous, recalled: recalled, relatedTasks: relatedTasks, retrievalToken: stamp.streamGeneration, isIntroduction: meeting, nextIntroduction: next, offerCapture: answer.introductionStep == .capture,
                    objective: projectLink.flatMap { projectRoots[$0.goal] }, projectToken: projectToken,
                    planningRequest: answer.mode == .plan, memoryChange: memoryChange, guidedReview: guidedReview, sweepUpdate: sweepUpdate)
            case .save:
                if isRhythm {
                    let reflection = ClassifiedThought(id: UUID(), text: original, type: .reflection, metadata: nil)
                    result = ClassificationResult(tasks: [], journalEntries: [reflection], acknowledged: nil)
                    reply = answer.reply.isEmpty ? nil : answer.reply
                    break
                }
                var items = try ThoughtClassificationService.parse(data: data, source: original)
                // Stream accepts only tasks and thoughts with evidence validated above.
                items.deferred = []
                guard !items.tasks.isEmpty || !items.journalEntries.isEmpty else {
                    throw AIPlanningService.PlanningError.invalidResponse
                }
                result = items
                if canFile && memoryChange == nil { filingEnvelope = projectAnswer }
                reply = answer.reply.isEmpty ? nil : answer.reply
            }
        } else {
            result = try await service.classifyDump(brainDump: original,
                context: .current(openTaskCount: try context.fetchCount(open)), learning: learning)
        }
        open.sortBy = [SortDescriptor(\.sortOrder, order: .reverse)]
        open.fetchLimit = 1
        var order = (try context.fetch(open).first?.sortOrder ?? 0) + 1
        var tasks: [FocusTask] = []
        var notes: [JournalEntry] = []
        for task in result.tasks where !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            tasks.append(FocusTask(from: task, sortOrder: order))
            order += 1
        }
        for title in result.deferred where !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            tasks.append(FocusTask(title: title, sortOrder: order))
            order += 1
        }
        for thought in result.journalEntries where !thought.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let entry = JournalEntry(text: thought.text, type: thought.type)
            entry.metadata = thought.metadata
            notes.append(entry)
        }
        if voice && !approved && (result.needsReview || (tasks.isEmpty && notes.isEmpty)) {
            try Data().write(to: flag, options: .atomic)
            throw CaptureIssue.checkWords
        }
        if reply != nil && tasks.isEmpty && notes.isEmpty { throw AIPlanningService.PlanningError.invalidResponse }
        if tasks.isEmpty && notes.isEmpty {
            notes.append(JournalEntry(text: original, type: .reflection))
        }
        if notes.contains(where: { [.worry, .venting].contains($0.resolvedType) }) { sweepUpdate = nil }
        var objective: UUID?
        if let projectLink, result.tasks.count == tasks.count {
            if projectLink.goal.hasPrefix("N") { projectToken = nil }
            if projectToken == nil || memory.generation == projectToken {
                objective = projectLink.attach(to: tasks, existing: projectRoots)
            }
        }
        if result.tasks.count == tasks.count {
            let references = objective == projectRoots["P1"] && objective != nil ? existingSteps : [:]
            TaskWork.apply(result.work, to: tasks, existing: references)
        }
        context.insert(CaptureImport(id: id))
        for task in tasks {
            task.streamCaptureID = id
            task.sourceThoughtID = stamp?.parentThoughtID
            if task.isProjectGoal || ReminderSuggestion.minimumDays(task.timingPhrase) != nil {
                task.estimatedMinutes = 0
            }
            task.timingAnchor = ReminderSuggestion.eventAnchor(for: task.timingPhrase, in: original)
            task.capturedAt = stamp?.date
            task.captureTimeZone = stamp?.zone
            context.insert(task)
        }
        var filing: StreamFiling.Result?
        if let filingEnvelope, filingEnvelope.filing != nil,
           result.tasks.count == tasks.count, result.journalEntries.count == notes.count {
            filing = try filingRefs.apply(filingEnvelope, source: original, tasks: tasks, notes: notes, in: context)
        }
        var suggestions: [UUID: ConversationMemory.Suggestion] = [:]
        for note in notes {
            if memoryChange == nil, learning, let generation, generation == LearningConsent.current, let stamp,
               (stamp.dialogueVersion ?? "") == memory.dialogueVersion,
               let match = ConversationMemory.suggestion(result.candidates, source: original, note: note) {
                if match.automatic {
                    note.learn(match, generation: generation, captured: stamp.date)
                } else {
                    suggestions[note.id] = match
                }
            }
            note.streamCaptureID = id
            note.parentThoughtID = stamp?.parentThoughtID
            context.insert(note)
        }
        try context.save()
        if let stamp, !projectEvidence.isEmpty {
            let eligible = notes.filter { ![.worry, .venting].contains($0.resolvedType) }
            memory.connectThoughts(eligible.map { ($0.id, $0.text) }, to: projectEvidence,
                                   token: stamp.streamGeneration, revision: revision, captured: stamp.date,
                                   paraphrase: notes.count == 1 ? paraphrase : nil)
        }
        if (stamp?.guidedCapture != nil || tasks.isEmpty),
           !notes.contains(where: { [.worry, .venting].contains($0.resolvedType) }) {
            commitExcerpts()
        }
        // Never roll back or retry an imported thought because an alert failed.
        if tasks.count == 1, let task = tasks.first, task.waitingFor == nil, task.prerequisiteIDs.isEmpty, let consent = stamp?.reminderConsent {
            let idea = notes.count == 1 && notes.first?.resolvedType == .idea ? notes.first?.text : nil
            await TaskReminders.shared.consider(task, source: original, consent: consent, trailingIdea: idea)
        }
        #if DEBUG
        ConversationHistory.shared.update(ConversationHistory.current) { turn in
            turn.saved = tasks.map { task in
                var item = "Flow · " + task.title
                if let timing = task.timingContext { item += " · " + timing }
                if let time = TaskReminders.shared.pending[task.id] { item += " · Reminder " + time.formatted() }
                return item
            } + notes.map { "Thoughts · " + $0.resolvedType.displayName + " · " + $0.text }
        }
        #endif
        return Receipt(id: id, original: original, savedAt: stamp?.date ?? Date(), tasks: tasks.map(\.id), notes: notes.map(\.id), suggestions: suggestions, reply: reply, previous: stamp?.previous, acknowledgement: result.acknowledged, recalled: recalled, relatedTasks: relatedTasks, retrievalToken: stamp?.streamGeneration, objective: objective, projectToken: projectToken, memoryChange: memoryChange, guidedReview: guidedReview, sweepUpdate: sweepUpdate, filing: filing)
    }

    private enum UndoFailure: Error { case changed }

    func undo(_ saved: Receipt, in container: ModelContainer) throws {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        guard saved.filing == nil, let original = saved.original else { throw UndoFailure.changed }
        let tasks = saved.tasks
        let notes = saved.notes
        // Do not undo a commitment the user has already acted on.
        guard tasks.allSatisfy({ TaskReminders.shared.pending[$0] == nil && !TaskReminders.shared.busy.contains($0) })
        else { throw UndoFailure.changed }
        let savedTasks = try context.fetch(FetchDescriptor<FocusTask>(predicate: #Predicate { tasks.contains($0.id) }))
        let savedNotes = try context.fetch(FetchDescriptor<JournalEntry>(predicate: #Predicate { notes.contains($0.id) }))
        guard savedTasks.count == tasks.count, savedNotes.count == notes.count,
              savedTasks.allSatisfy({ !$0.isCompleted && $0.streamCaptureID == saved.id }),
              savedNotes.allSatisfy({ $0.thoughtSubjects == nil && $0.thoughtCategory == nil && $0.userOverriddenType == nil && $0.useForPlanning == nil && $0.streamCaptureID == saved.id })
        else { throw UndoFailure.changed }
        let parent = savedNotes.compactMap(\.parentThoughtID).first ?? savedTasks.compactMap(\.sourceThoughtID).first
        for task in savedTasks { context.delete(task) }
        for note in savedNotes { context.delete(note) }
        let note = JournalEntry(text: original, type: .reflection)
        note.parentThoughtID = parent
        context.insert(note)
        try context.save()
        StreamMemory.shared.forgetCapture(saved.id)
        for id in tasks { TaskReminders.shared.cancel(id) }
        #if DEBUG
        ConversationHistory.shared.event(saved.id, "Undid sorting")
        ConversationHistory.shared.update(saved.traceID) { $0.saved.append("Undo · Original retained in Thoughts") }
        #endif
        publish(Receipt(id: saved.id, notes: [note.id]))
    }
}

private extension StreamOpening {
    @MainActor static func taskSource(_ tasks: [FocusTask], now: Date = .now) -> TaskSource? {
        let memory = StreamMemory.shared
        let alerts = TaskReminders.shared
        guard Personalization.enabled, memory.generation != nil, !memory.storageError,
              alerts.opened == nil else { return nil }
        let defaults = UserDefaults.standard
        let schedule = FlowSchedule.read(defaults.data(forKey: FlowSchedule.key) ?? Data(),
                                         hours: defaults.data(forKey: ScheduleWindow.key) ?? Data(), now: now)
        var protected = alerts.busy
        for task in tasks {
            if let date = alerts.next(task.id, after: now) {
                if date.timeIntervalSince(now) <= 900 { return nil }
                protected.insert(task.id)
            }
        }
        guard let item = FlowSchedule.invitation(tasks: tasks, schedule: schedule, alerts: protected, now: now),
              let task = tasks.first(where: { $0.id == item.id }),
              !alerts.hasAnswered(item.id), StreamMemory.permitsMemory(task.title) else { return nil }
        return TaskSource(id: item.id, fingerprint: item.fingerprint, time: item.time, expires: item.expires,
                          zone: TimeZone.current.identifier, deadline: item.deadline)
    }
}

import SwiftUI
import UserNotifications

/// The examples never schedule alerts. Only the first visit can ask iOS for permission.
struct FirstVisit: View {
    let replay: Bool
    let finish: () -> Void
    @Environment(PurchaseManager.self) private var purchases
    @State private var page = 0
    @State private var suggestionVisible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var requesting = false
    @Environment(\.scenePhase) private var phase
    @AppStorage(SmartReminderPolicy.key) private var reminderSetting = ""
    private var reminders: TaskReminders { .shared }
    private var smartEnabled: Bool { UUID(uuidString: reminderSetting) != nil }
    private var canAsk: Bool { !replay && smartEnabled && reminders.authorization == .notDetermined }
    @State private var name = ""
    @AppStorage(LearningConsent.nameKey) private var preferredName = ""
    @State private var showOffer = false
    @AccessibilityFocusState private var reading: Bool

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var example: Bool { (1...4).contains(page) }
    private var button: String {
        switch page {
        case 0: "Show me how"
        case 1: "See how River sorts it"
        case 4 where replay: "Done"
        case 4 where purchases.isPro: "Continue"
        case 4: "See River Pro"
        default: "Continue"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if page > 0 {
                    Button { page -= 1 } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44)
                    }.accessibilityLabel("Back")
                }
                Spacer()
                if replay {
                    Button("Close", action: finish)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .disabled(requesting)
            .frame(minHeight: 44)
            .overlay {
                Text(page == 3 ? "Smart reminders" : example ? "Example" : "River")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityFocused($reading)
            }
            .padding(.horizontal, 20)
            GeometryReader { area in
                ScrollView {
                    VStack(spacing: 18) {
                        content
                    }
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, minHeight: area.size.height)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize)
                .id(page)
            }
            Button(action: advance) {
                Text(button).font(.body.weight(.medium))
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(AppColors.accentForeground)
                    .background(AppColors.accent, in: Capsule())
            }
            .disabled(requesting || (page == 3 && !replay && smartEnabled && reminders.authorization == nil))
            .disabled(page == 5 && cleanName.isEmpty)
            .opacity(page == 5 && cleanName.isEmpty ? 0.4 : 1)
            .disabled(page == 4 && !replay && !purchases.hasCheckedEntitlements)
            .padding(.horizontal, 26).padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .background(AppColors.background.ignoresSafeArea())
        .task(id: phase) {
            if !replay && phase == .active && !requesting { await reminders.refresh() }
        }
        .onChange(of: page) { reading = true }
        .sheet(isPresented: $showOffer, onDismiss: { page = 5 }) { ProUpgradeView() }
    }

    private func advance() {
        switch page {
        case 3 where canAsk:
            guard !requesting else { return }
            requesting = true
            Task {
                await reminders.askForNotificationsIfNeeded()
                requesting = false
                page = 4
            }
        case 4 where replay: finish()
        case 4 where !purchases.isPro: showOffer = true
        case 5:
            guard !cleanName.isEmpty else { return }
            let defaults = UserDefaults.standard
            if defaults.string(forKey: Introduction.handoffKey) == nil {
                defaults.set(Introduction.Handoff.pending.rawValue, forKey: Introduction.handoffKey)
            }
            preferredName = cleanName
            finish()
        default: page += 1
        }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case 0:
            heading("Free your mind")
            detail("River is your thought companion. Tell it what’s on your mind throughout the day.")
            wave
            emphasis("River organizes your thoughts, plans your day and reminds you when it’s time to act.")
            caption("Over time, you can see what your mind keeps coming back to.")
        case 1:
            heading("Say it all at once")
            detail("You don’t have to put your thoughts in order.")
            SpokenExample()
        case 2:
            heading("One task, three thoughts")
            VStack(alignment: .leading, spacing: 14) {
                row("list.bullet", "Flow", "Send Mira the proposal by Friday")
                Divider()
                Label("Thoughts", systemImage: "book")
                    .font(.subheadline).foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                    thought(.worry, "The proposal might be too long.")
                    thought(.decision, "Cut the intro.")
                    thought(.idea, "Tell a customer story.")
                }
                row("link", "Related note from last week", "“Mira loved our first customer’s story.”")
                VStack(alignment: .leading, spacing: 12) {
                    Divider()
                    row("bell", "Suggested reminder", "Thursday at 9 am")
                    Text("A day early, so you have time to finish the proposal.")
                        .tourStyle(.body)
                        .padding(.leading, 34)
                }
                .opacity(suggestionVisible || reduceMotion || voiceOver ? 1 : 0)
                .task {
                    guard !suggestionVisible, !reduceMotion, !voiceOver else { return }
                    do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                    withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.2)) {
                        suggestionVisible = true
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
        case 3:
            heading("One less thing to remember")
            detail("You said Friday. River suggested Thursday, without you having to ask.")
            wave
            emphasis("When the timing is clear, River sets reminders for you. If it’s unsure, it asks.")
            if canAsk {
                detail("Allow notifications so River can remind you even when the app is closed.")
            } else if !smartEnabled {
                emphasis("You’ve turned off smart reminders. You can turn them back on in River’s settings.")
            } else if !replay && !reminders.allowed && reminders.authorization != nil {
                emphasis("Notifications are off. You can allow them in iPhone Settings.")
            }
        case 4:
            heading("One step at a time")
            detail("River breaks big tasks into smaller steps and fits them into the hours you’re free.")
            ProposalWeek()
            caption("Finish on Thursday, with Friday to spare.")
            if !replay && !purchases.isPro && purchases.hasCheckedEntitlements {
                caption("River Pro uses AI and memory to help you plan. You can turn off memory in Settings.")
            }
        default:
            detail("Hi, I’m River.")
            heading("What should I call you?")
            PreferredNameField(name: $name, placeholder: "First name or nickname")
                .padding(.horizontal, 12)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 26)
                .onSubmit(advance)
        }
    }

    private var wave: some View {
        WaveformView(state: .idle).frame(height: 104).accessibilityHidden(true)
    }

    private func heading(_ text: String) -> some View {
        Text(text).tourStyle(.title).padding(.horizontal, 24).accessibilityAddTraits(.isHeader)
    }

    private func detail(_ text: String) -> some View {
        Text(text).tourStyle(.body).padding(.horizontal, 28)
    }

    private func emphasis(_ text: String) -> some View {
        Text(text).tourStyle(.emphasis).padding(.horizontal, 24)
    }

    private func caption(_ text: String) -> some View {
        Text(text).tourStyle(.caption).padding(.horizontal, 40).padding(.top, 6)
    }

    private func thought(_ category: ThoughtCategory, _ text: String) -> some View {
        GridRow(alignment: .firstTextBaseline) {
            Text(category.title).tourStyle(.caption)
            Text(text).tourStyle(.emphasis)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ icon: String, _ label: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(label).tourStyle(.caption)
                Text(text).tourStyle(.emphasis)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Fictional availability and estimates, checked against WeekSchedule in WeekScheduleChecks.
private struct ProposalWeek: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Mira’s proposal").font(.headline).fixedSize()
                    Spacer(minLength: 12)
                    Text("Due Friday").tourStyle(.caption).fixedSize()
                }
                VStack(alignment: .leading) {
                    Text("Mira’s proposal").font(.headline)
                    Text("Due Friday").tourStyle(.caption)
                }
            }
            .accessibilityElement(children: .combine)
            .padding(.bottom, 14)
            Divider()
            step("Tue", "10 am", "Cut the intro", 15, first: true)
            step("Wed", "2 pm", "Add the customer story", 30)
            step("Thu", "9 am", "Review and send to Mira", 15, last: true)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 28)
        .padding(.top, 12)
    }

    private func step(_ day: String, _ time: String, _ title: String, _ minutes: Int,
                      first: Bool = false, last: Bool = false) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(day).font(.subheadline.weight(.medium))
                Text(time).tourStyle(.caption)
            }
            .frame(minWidth: 48, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    Rectangle().fill(.primary.opacity(first ? 0 : 0.16)).frame(width: 1)
                    Circle().fill(.primary).frame(width: 6, height: 6)
                    Rectangle().fill(.primary.opacity(last ? 0 : 0.16)).frame(width: 1)
                }.accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).tourStyle(.emphasis)
                Text("\(minutes) min").tourStyle(.caption)
            }
            .padding(.vertical, typeSize.isAccessibilitySize ? 0 : 16)
        }
        .padding(.vertical, typeSize.isAccessibilitySize ? 12 : 0)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day) at \(time), \(title), \(minutes) minutes")
    }
}

/// The example is silent. One local sequence drives both the words and the existing ribbon.
private struct SpokenExample: View {
    private struct Beat {
        let words: String
        let level: CGFloat
        let duration: Duration

        init(_ words: String, _ level: CGFloat, _ milliseconds: Int) {
            self.words = words
            self.level = level
            duration = .milliseconds(milliseconds)
        }
    }

    // Pause between the deadline, worry, decision and idea.
    private static let beats = [
        Beat("“Mira needs", 0.56, 500), Beat(" the proposal", 0.72, 500),
        Beat(" by Friday.", 0.64, 800),
        Beat(" I’m worried", 0.48, 500), Beat(" it’s too long.", 0.58, 900),
        Beat(" I’ve decided", 0.75, 500), Beat(" to cut", 0.46, 400),
        Beat(" the intro.", 0.66, 800),
        Beat(" Maybe", 0.5, 400), Beat(" tell a", 0.35, 400),
        Beat(" customer story?”", 0.74, 800)
    ]
    private static let quote = beats.map(\.words).joined()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var phase
    @State private var revealed = 0
    @State private var level: CGFloat = 0
    @State private var finished = false

    private var playing: Bool { !finished && !reduceMotion && !voiceOver && phase == .active }

    var body: some View {
        VStack(spacing: 18) {
            WaveformView(state: playing ? .listening : .idle, audioLevel: level)
                .frame(height: 104)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // Keep the full line layout from the first frame, even at larger text sizes.
            ZStack(alignment: .topLeading) {
                if playing {
                    ForEach(Self.beats.indices, id: \.self) { index in
                        Self.line(showing: index)
                            .opacity(index < revealed ? 1 : 0)
                            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.2), value: revealed)
                    }
                } else {
                    Text(verbatim: Self.quote)
                }
            }
            .font(.title3).lineSpacing(6)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 32)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.quote)
        }
        .contentShape(Rectangle())
        .onTapGesture { finished = true }
        .task(id: playing) {
            guard playing else { finished = true; return }
            do {
                for (index, beat) in Self.beats.enumerated() {
                    try Task.checkCancellation()
                    revealed = index + 1
                    level = beat.level
                    try await Task.sleep(for: .milliseconds(200))
                    level = 0
                    try await Task.sleep(for: beat.duration - .milliseconds(200))
                }
                finished = true
            } catch is CancellationError {
                // Navigation and accessibility changes cancel the remaining beats.
            } catch {
                finished = true
            }
        }
    }

    private static func line(showing index: Int) -> Text {
        var line = AttributedString()
        for (i, beat) in beats.enumerated() {
            var phrase = AttributedString(beat.words)
            phrase.foregroundColor = i == index ? Color.primary : Color.clear
            line.append(phrase)
        }
        return Text(line)
    }
}

enum TourStyle {
    case title, body, emphasis, caption
}

extension Text {
    @ViewBuilder func tourStyle(_ style: TourStyle) -> some View {
        switch style {
        case .title:
            font(.system(.largeTitle, weight: .light)).lineSpacing(3)
        case .body:
            font(.body).foregroundStyle(.primary.opacity(0.72)).lineSpacing(4)
        case .emphasis:
            font(.body.weight(.medium)).lineSpacing(5)
        case .caption:
            font(.subheadline).foregroundStyle(.primary.opacity(0.62)).lineSpacing(3)
        }
    }
}

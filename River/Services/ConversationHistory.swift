#if DEBUG && os(iOS)
import SwiftUI

/// Keep only transport durations. Never persist the task, URL, request or response headers.
final class VoiceTransferTiming: NSObject, URLSessionTaskDelegate {
    let trace: UUID
    init(trace: UUID) { self.trace = trace }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let transaction = metrics.transactionMetrics.last,
              let start = transaction.requestStartDate, let sent = transaction.requestEndDate,
              let received = transaction.responseStartDate, sent >= start, received >= sent else { return }
        Task { @MainActor [trace] in
            ConversationHistory.shared.update(trace) {
                $0.audioUploadSeconds = sent.timeIntervalSince(start)
                $0.audioWaitSeconds = received.timeIntervalSince(sent)
            }
        }
    }
}

private struct ConversationTraceKey: EnvironmentKey {
    static let defaultValue: UUID? = nil
}

extension EnvironmentValues {
    var conversationTrace: UUID? {
        get { self[ConversationTraceKey.self] }
        set { self[ConversationTraceKey.self] = newValue }
    }
}

/// A local trace of a single attempt. The task-local value follows awaits without
/// confusing simultaneous submissions or capturing other calls to the same API.
@MainActor @Observable
final class ConversationHistory {
    static let shared = ConversationHistory()
    @TaskLocal static var current: UUID?
    private static let key = "river.debug.history.enabled"
    private let directory = URL.applicationSupportDirectory.appendingPathComponent("DebugTurns", isDirectory: true)
    private let files = FileManager.default
    private(set) var enabled = UserDefaults.standard.bool(forKey: key)
    private(set) var turns: [Turn] = []
    private(set) var storageError = false

    enum Feedback: String, Codable, CaseIterable {
        case helpful = "Helpful"
        case missed = "Missed a task"
        case extra = "Unwanted action"
        case context = "Misunderstood me"
        case voice = "Felt unnatural"
        case timing = "Wrong timing"
    }

    struct Turn: Codable, Identifiable {
        let id: UUID
        let date: Date
        let kind: String
        var input: String
        var capture: UUID?
        var feedback: Feedback?
        var events: [String]?
        var audioSeconds: Double?
        var transcriptionModel: String?
        var estimatedAudioMicros: Int?
        var providerAudioSeconds: Double?
        var transcriptionSeconds: Double?
        var audioUploadSeconds: Double?
        var audioWaitSeconds: Double?
        var request: String?
        var response: String?
        var requestSeconds: Double?
        var httpStatus: Int?
        var saved: [String] = []
        var displayed: [String] = []
        var outcome = "Started"
        var elapsed: Double?

        // Old builds recorded only local duration, with Whisper as the sole model.
        var audioUSD: Double? {
            if let estimatedAudioMicros { return Double(estimatedAudioMicros) / 1_000_000 }
            if transcriptionModel == nil, let audioSeconds { return audioSeconds * 0.0001 }
            return nil
        }

        var estimatedUSD: Double? {
            guard let request, let response else { return nil }
            if transcriptionModel != nil && audioUSD == nil { return nil }
            return (Double(request.utf8.count) * 0.10 + Double(response.utf8.count) * 0.50)
                / 4_000_000 + (audioUSD ?? 0)
        }
    }

    private init() { reload() }

    func setEnabled(_ value: Bool) {
        enabled = value
        UserDefaults.standard.set(value, forKey: Self.key)
        if !value { clear() }
    }

    func clear() {
        turns.removeAll()
        do {
            if files.fileExists(atPath: directory.path) { try files.removeItem(at: directory) }
            storageError = false
        } catch { storageError = true }
    }

    func reload() {
        guard enabled else { clear(); return }
        guard files.fileExists(atPath: directory.path) else { return }
        do {
            let urls = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            var items: [Turn] = []
            for url in urls where url.pathExtension == "json" {
                let data = try Data(contentsOf: url)
                guard let item = try? JSONDecoder().decode(Turn.self, from: data),
                      item.id.uuidString == url.deletingPathExtension().lastPathComponent else {
                    try files.removeItem(at: url)
                    continue
                }
                items.append(item)
            }
            turns = items.sorted { $0.date > $1.date }
            storageError = false
            prune()
        } catch { storageError = true }
    }

    func forgetCapture(_ capture: UUID) {
        for turn in turns where turn.capture == capture {
            let file = path(turn.id)
            if files.fileExists(atPath: file.path) {
                do { try files.removeItem(at: file) } catch { storageError = true }
            }
        }
        turns.removeAll { $0.capture == capture }
    }

    func prune() {
        let cutoff = Date().addingTimeInterval(-86400)
        while let last = turns.last, turns.count > 30 || last.date <= cutoff {
            turns.removeLast()
            let file = path(last.id)
            if files.fileExists(atPath: file.path) {
                do { try files.removeItem(at: file) } catch { storageError = true }
            }
        }
    }

    private func path(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }

    private func write(_ turn: Turn) {
        do {
            var folder = directory
            try files.createDirectory(at: folder, withIntermediateDirectories: true,
                                      attributes: [.protectionKey: FileProtectionType.complete])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try JSONEncoder().encode(turn).write(to: path(turn.id), options: [.atomic, .completeFileProtection])
        } catch { storageError = true }
    }

    func begin(_ kind: String, input: String = "", duration: Double? = nil) -> UUID? {
        guard enabled else { return nil }
        let turn = Turn(id: UUID(), date: .now, kind: kind, input: input, audioSeconds: duration)
        turns.insert(turn, at: 0)
        prune()
        write(turn)
        return turn.id
    }

    // Only begin can create a file. Clear, expiry and opt-out invalidate in-flight attempts.
    func update(_ id: UUID?, _ change: (inout Turn) -> Void) {
        guard enabled, let id, let index = turns.firstIndex(where: { $0.id == id }) else { return }
        guard turns[index].date.timeIntervalSinceNow > -86400 else { prune(); return }
        var turn = turns[index]
        change(&turn)
        turns[index] = turn
        write(turn)
    }

    func event(_ capture: UUID, _ description: String) {
        guard let turn = turns.first(where: { $0.capture == capture }) else { return }
        update(turn.id) { $0.events = Array((($0.events ?? []) + [description]).suffix(8)) }
    }

    func finish(_ id: UUID?, _ outcome: String) {
        update(id) {
            $0.outcome = outcome
            $0.elapsed = Date().timeIntervalSince($0.date)
        }
    }

    func shown(_ id: UUID?, _ lines: [String]) {
        update(id) { turn in
            for line in lines where !turn.displayed.contains(line) { turn.displayed.append(line) }
        }
    }
}

struct ConversationHistoryView: View {
    @State private var history = ConversationHistory.shared
    @State private var clearing = false

    var body: some View {
        List {
            Section {
                Toggle("Record new conversations", isOn: Binding(get: { history.enabled }, set: { value in
                    if value { history.setEnabled(true) } else { clearing = true }
                }))
            } footer: {
                Text("Debug only. Saves Stream text, transcripts, AI prompts, replies, results, retries, transcript edits, discards, undos and your feedback on this iPhone. Planning prompts can include earlier tasks and notes. No audio files. Keeps up to 30 turns for 24 hours. Expired turns are removed while River is active or next opens. Turning this off clears history.")
            }
            if history.storageError {
                Text("History could not be read, saved or cleared. Unlock the phone and try again.")
            }
            if history.enabled {
                Section("Recent conversations") {
                    if history.turns.isEmpty { Text("Your next Stream thought will appear here.").foregroundStyle(.secondary) }
                    ForEach(history.turns) { turn in
                        NavigationLink {
                            ConversationDetail(id: turn.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(turn.input.isEmpty ? turn.kind : turn.input).lineLimit(2)
                                if let feedback = turn.feedback {
                                    Text(feedback.rawValue).font(.subheadline)
                                }
                                Text(turn.date.formatted(date: .abbreviated, time: .standard) + " · " + turn.outcome)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if !history.turns.isEmpty || history.storageError {
                Button("Clear history", role: .destructive) { history.clear() }
            }
        }
        .navigationTitle("Conversation history")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Turn off recording and clear history?", isPresented: $clearing, titleVisibility: .visible) {
            Button("Turn off and clear", role: .destructive) { history.setEnabled(false) }
        }
        .privacySensitive()
    }
}

private struct ConversationDetail: View {
    let id: UUID
    var body: some View {
        List {
            if let turn = ConversationHistory.shared.turns.first(where: { $0.id == id }) {
                Section(turn.kind) {
                    Text(turn.date.formatted(date: .abbreviated, time: .standard))
                    Text(turn.outcome)
                    if !turn.input.isEmpty { Text(verbatim: turn.input) }
                }
                Section {
                    Picker("How did River do?", selection: Binding(
                        get: { turn.feedback },
                        set: { value in ConversationHistory.shared.update(id) { $0.feedback = value } }
                    )) {
                        Text("Unrated").tag(ConversationHistory.Feedback?.none)
                        ForEach(ConversationHistory.Feedback.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(Optional(option))
                        }
                    }
                    if let events = turn.events, !events.isEmpty {
                        Text(events.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Only on this iPhone. Feedback clears with history.")
                }
                Section("Saved at the time") {
                    Text(verbatim: turn.saved.isEmpty ? "No save recorded" : turn.saved.joined(separator: "\n"))
                }
                Section("Presented in River") {
                    Text(verbatim: turn.displayed.isEmpty ? "No presentation recorded" : turn.displayed.joined(separator: "\n"))
                }
                Section("Timing and usage") {
                    if let t = turn.elapsed { LabeledContent("Total", value: String(format: "%.2f s", t)) }
                    if let model = turn.transcriptionModel { LabeledContent("Speech model", value: model) }
                    if let seconds = turn.providerAudioSeconds {
                        LabeledContent("Provider duration", value: String(format: "%.2f s", seconds))
                    }
                    if let audio = turn.audioUSD {
                        LabeledContent("Audio estimate", value: String(format: "US$%.6f", audio))
                    } else if turn.transcriptionModel != nil {
                        LabeledContent("Audio estimate", value: "Unavailable")
                    }
                    if let t = turn.transcriptionSeconds { LabeledContent("Transcription", value: String(format: "%.2f s", t)) }
                    if let t = turn.audioUploadSeconds { LabeledContent("Audio upload", value: String(format: "%.2f s", t)) }
                    if let t = turn.audioWaitSeconds { LabeledContent("Wait after upload", value: String(format: "%.2f s", t)) }
                    if let t = turn.requestSeconds { LabeledContent("AI request", value: String(format: "%.2f s", t)) }
                    if let status = turn.httpStatus { LabeledContent("HTTP status", value: String(status)) }
                    if let cost = turn.estimatedUSD {
                        LabeledContent("Rough estimate", value: String(format: "US$%.6f", cost))
                        Text("Includes the audio estimate when available. Text assumes four UTF-8 bytes per token and uncached gpt-6-luna rates. Actual charges may differ.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let request = turn.request {
                    DisclosureGroup("Context sent to AI") { Text(verbatim: request).font(.system(.footnote, design: .monospaced)) }
                }
                if let response = turn.response {
                    DisclosureGroup("Full AI reply") { Text(verbatim: response).font(.system(.footnote, design: .monospaced)) }
                }
            } else { Text("This conversation is no longer available.") }
        }
        .textSelection(.enabled)
        .privacySensitive()
        .navigationTitle("Conversation")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif

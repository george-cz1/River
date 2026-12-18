import SwiftUI
import SwiftData

@main enum GuidedFiling {
    static let mixed = "Maybe pottery or choir. I'll call Jo Friday."
    // Expected Flow and Thoughts counts are checks for reviewers, never sent to Luna.
    static let cases: [(String, String, String, Int, Int)] = [
        ("mixed", "What's on your mind?", mixed, 1, 1),
        ("options", "Any ideas for the garden?", "I might grow peas or beans this year.", 0, 1),
        ("promise", "Any loose ends?", "I promised to return the projector tomorrow.", 1, 0),
        ("reflection", "What's been on your mind?", "I miss how quiet the old library was.", 0, 1),
        ("blank", "Any errands?", "Nothing comes to mind.", 0, 0),
        ("ack", "Want to think about home next?", "Okay.", 0, 0),
        ("correction", "You mentioned the school fair on Tuesday. Anything else?", "Actually the fair is Wednesday, not Tuesday.", 0, 0),
        ("end", "Anything else?", "I'll post the forms tomorrow. That's all for today.", 1, 0)
    ]

    @MainActor static func main() async throws {
        precondition(GuidedDump.privateTurn("Keep this private. I'll call Jo."))
        precondition(GuidedDump.explicitStop("I'm done."))
        precondition(!GuidedDump.explicitStop("Nothing comes to mind."))
        let json = """
        {"mode":"save","reply":"What else comes to mind?",
         "tasks":[{"title":"Call Jo","source":"I'll call Jo Friday","timingPhrase":"Friday"}],
         "thoughts":[{"text":"Maybe pottery or choir","type":"decision"}]}
        """
        let data = Data(json.utf8)
        precondition(StreamDialogue.read(data, message: mixed, meeting: false, guided: true)?.mode == .save)
        for bad in ["Maybe pottery or choir", "I'll call Jo Friday"] {
            let invalid = Data(json.replacingOccurrences(of: bad, with: "unsupported").utf8)
            precondition(StreamDialogue.read(invalid, message: mixed, meeting: false, guided: true) == nil)
        }
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let store = try ModelContainer(for: JournalEntry.self, FocusTask.self, configurations: config)
        let id = UUID()
        let result = try ThoughtClassificationService.parse(data: data, source: mixed)
        try persist(result, id: id, context: store.mainContext)
        try persist(result, id: UUID(), context: store.mainContext)
        let db = ModelContext(store)
        let (tasks, notes) = try reviewRows([id], in: db)
        precondition(tasks.count == 1 && tasks[0].title == "Call Jo" && tasks[0].timingPhrase == "Friday")
        precondition(notes.count == 1 && notes[0].text == "Maybe pottery or choir" && notes[0].resolvedType == .decision)
        let row = ImageRenderer(content: noteRow(notes[0]).fixedSize())
        precondition(row.cgImage != nil)
        print("Mixed save, review filtering, SwiftUI note row, invalid evidence and stop/privacy shortcuts passed")
        if CommandLine.arguments.contains("--live") {
            do { try await compare() }
            catch { print("Evaluation stopped", (error as NSError).code); exit(1) }
        }
    }

    @MainActor static func compare() async throws {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".river-private/river-evaluation.txt")
        let key = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let clock = RiverTime(Date(timeIntervalSince1970: 1797325200), zone: TimeZone(secondsFromGMT: 0)!)
        for (label, question, words, flow, thoughts) in cases {
            var dump = GuidedDump()
            dump.invited(dump.requestID!, text: question, traceID: nil)
            let recent: [StreamDialogue.Exchange] = label == "correction"
                ? [.init(person: "The school fair is on Tuesday.", river: question)] : []
            let input = StreamDialogue.assemble(words, recent: recent, introduction: nil, opening: question,
                                                clock: clock, guided: dump.context)
            let turn = try StreamDialogue.request(input, learningRules: ConversationMemory.capturePrompt,
                memoryRules: StreamMemory.threadRules, changeRules: StreamMemory.changeRules)
            var request = URLRequest(url: URL(string: "https://river-proxy.river-proxy.workers.dev/plan")!)
            request.httpMethod = "POST"
            request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["systemPrompt": turn.systemPrompt, "brainDump": turn.brainDump])
            if label != cases[0].0 { try await Task.sleep(for: .seconds(6.1)) }
            let start = Date()
            let (raw, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                print(label, "HTTP", (response as? HTTPURLResponse)?.statusCode ?? 0)
                throw URLError(.badServerResponse)
            }
            let data = ThoughtClassificationService.stripCodeFences(raw)
            print(label, String(format: "%.1fs", Date().timeIntervalSince(start)), "expected", flow, thoughts)
            guard let answer = StreamDialogue.read(data, message: words, meeting: false, guided: true) else {
                print("Rejected"); continue
            }
            let items = try ThoughtClassificationService.parse(data: data, source: words)
            let matches = items.tasks.count == flow && items.journalEntries.count == thoughts
                && GuidedDump.wrapUp(data) == (label == "end")
            print(matches ? "Match" : "Mismatch", answer.mode, items.tasks.map(\.title), items.journalEntries.map(\.text),
                  "review", GuidedDump.wrapUp(data), answer.reply)
        }
    }
}

import Foundation

// Fictional inputs only. No credentials or network. Models the opening handoff in StreamView.swift.
@main struct RiverOpeningProbe {
    @MainActor static func main() async throws {
        let key = UUID().uuidString
        let defaults = UserDefaults(suiteName: key)!
        defer { defaults.removePersistentDomain(forName: key) }
        let memory = StreamMemory(directory: FileManager.default.temporaryDirectory.appendingPathComponent(key), defaults: defaults)
        memory.enable()
        let text = "I am building Atlas, a sketchbook for designers."
        memory.saveProfile(text, facts: [.init(kind: "project", text: text)])
        let token = memory.generation!
        let id = memory.approved[0].id
        let opening = StreamOpening(cue: .project, memoryID: id)
        for message in ["Atlas", "Yes.", "All of it.", "All of it. I'm handling the whole thing on my own.", "Mostly the illustrations.", "I do everything myself.", "New topic. Buy milk.", "Actually I need to call the plumber."] {
            let matches = memory.relevant(to: message, token: token, opening: id)
            let pinned = matches.contains(where: { $0.id == id }) ? id : nil
            var calls = 0
            let selection = try await RecallReview.select(message, memory: memory, token: token, captured: Date(), excluding: [], baseline: matches, pinned: pinned, recent: nil, answering: false, isEnabled: { true }, send: { _, _ in
                calls += 1
                return Data(#"{"decision":"skip","refs":[],"question":null}"#.utf8)
            })
            guard case .context(let entries) = selection else { continue }
            let cue = opening.questionForReply(message)
            let input = try StreamDialogue.input(message, recent: [], introduction: nil, profile: text, memories: StreamMemory.hints(entries), opening: cue)
            let json = try JSONSerialization.jsonObject(with: Data(input.utf8)) as! [String: Any]
            precondition((json["currentQuestion"] as? String) == (message.hasPrefix("New topic") || message.hasPrefix("Actually") ? nil : opening.question))
            print(message, " | baseline:",matches.count, " | stub calls:",calls," | question:",json["currentQuestion"] != nil," | profile:",json["understanding"] != nil)
        }
    }
}

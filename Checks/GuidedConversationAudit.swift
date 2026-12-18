// Offline contrast with the original five-turn audit in docs/product/35-conversation-audit.md.
// swiftc -swift-version 6 River/Models/{DailyRhythm,StreamPolicy}.swift River/Services/StreamMemory.swift Checks/GuidedConversationAudit.swift -o /tmp/river-guide-audit && /tmp/river-guide-audit
import Foundation

@main struct GuidedConversationAudit {
    static func main() throws {
        var session = GuidedDump()
        let start = "What was the last thing you put down halfway through?"
        session.invited(session.requestID!, text: start, traceID: nil)
        let turns = [
            ("Not sure", "Anything you were going to send someone?"),
            ("I need to send the photos", "Anything you’d like to do with the photos yourself?"),
            ("A couple of ideas. One is a photo book.", "Want to share the other idea?"),
            ("An exhibit in the library", "What do you imagine it looking like?"),
            ("I don't want you to stop asking", "What else would you like to put down here?"),
            ("That's enough for now", "We can pause here.")
        ]
        var recent = [StreamDialogue.Exchange]()
        for (index, pair) in turns.enumerated() {
            var input = StreamDialogue.assemble(pair.0, recent: recent, introduction: nil, opening: session.line)
            input.guidedCapture = session.context
            let request = try StreamDialogue.request(input)
            precondition(request.brainDump.contains("currentQuestion"))
            let id = UUID()
            session.submit(id)
            let end = index == turns.count - 1
            let fixture: [String: Any] = ["mode": "talk", "reply": pair.1, "wrapUp": end]
            let data = try JSONSerialization.data(withJSONObject: fixture)
            let answer = StreamDialogue.read(data, message: pair.0, meeting: false, guided: true)!
            session.receive(id, reply: answer.reply, wrapUp: GuidedDump.wrapUp(data), traceID: nil)
            precondition(session.line == pair.1 && session.reviewing == end)
            recent.append(.init(person: pair.0, river: answer.reply))
            print(index + 1, session.line!, session.reviewing ? "(review)" : "")
        }
    }
}

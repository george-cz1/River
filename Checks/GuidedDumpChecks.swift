// swiftc -swift-version 6 River/Models/{DailyRhythm,StreamPolicy}.swift River/Services/StreamMemory.swift Checks/GuidedDumpChecks.swift -o /tmp/river-dump && /tmp/river-dump
import Foundation

@main struct GuidedDumpChecks {
    static func main() throws {
        var session = GuidedDump()
        let opening = session.requestID!
        let payload = try session.invitation(name: "Jo", recent: [])
        precondition(!payload.contains("Jo") && payload.contains("nameAvailable") && payload.contains("start") && session.line == nil)
        precondition(GuidedDump.display("Hi {{name}}", name: "Jo") == "Hi Jo")
        let sample = Data(#"{"reply":"Anything still on your mind from the ride home?"}"#.utf8)
        let line = GuidedDump.invitationReply(sample)
        precondition(line != nil)
        precondition(GuidedDump.invitationReply(Data(#"{"reply":"I scheduled it."}"#.utf8)) == nil)
        precondition(GuidedDump.invitationReply(Data(#"{"tasks":[]}"#.utf8)) == nil)
        session.invited(opening, text: line, traceID: nil)
        session.another()
        let second = session.requestID!
        session.invited(opening, text: "Old prompt", traceID: nil)
        precondition(session.requestID == second && session.line == line)
        session.invited(second, text: nil, traceID: nil)
        precondition(session.failed == true && session.requestID == nil)
        session.another()
        let retry = session.requestID!
        session.beginAnswer()
        session.invited(retry, text: "Too late", traceID: nil)
        precondition(session.line == line && session.requestID == nil)

        var input = StreamDialogue.assemble("Send the photos", recent: [], introduction: nil, opening: line)
        let ordinary = try StreamDialogue.request(input)
        precondition(!ordinary.systemPrompt.contains("mind sweep") && !ordinary.brainDump.contains("guidedCapture"))
        input.guidedCapture = session.context
        let guided = try StreamDialogue.request(input)
        precondition(guided.systemPrompt.contains("mind sweep") && guided.brainDump.contains("guidedCapture"))
        precondition(!guided.brainDump.contains("introductionAnswers") && !guided.systemPrompt.contains("guideQuestion"))
        // A new invitation and a capture share the facilitator, but only capture can propose writes.
        let invitation = GuidedDump.invitationInstructions
        precondition(invitation.hasPrefix(GuidedDump.sweep) && invitation.contains("{{name}}"))
        precondition(!invitation.contains("wrapUp") && !invitation.contains("timingPhrase"))
        precondition(guided.systemPrompt.contains(GuidedDump.sweep))
        precondition(guided.systemPrompt.hasSuffix(GuidedDump.instructions))
        for coaching in ["suggest one manageable next step", "only if uncertainty affects the next step"] {
            precondition(ordinary.systemPrompt.contains(coaching))
            precondition(!guided.systemPrompt.contains(coaching) && !invitation.contains(coaching))
        }
        for shared in ["sentAt", "timingPhrase", "waitingFor", "Never file a fragment", "claim to save"] {
            precondition(ordinary.systemPrompt.contains(shared))
            precondition(guided.systemPrompt.lowercased().contains(shared.lowercased()))
        }
        let data = Data(#"{"mode":"save","replyKind":"answer","reply":"Want to share the other idea?","tasks":[{"source":"Send the photos"}],"wrapUp":"malformed"}"#.utf8)
        let answer = StreamDialogue.read(data, message: input.message, meeting: false, guided: true)
        precondition(answer?.mode == .save && answer?.reply == "Want to share the other idea?")
        precondition(!GuidedDump.wrapUp(data))
        precondition(StreamDialogue.read(data, message: "Nothing", meeting: false, guided: true) == nil)
        let invalid = Data(#"{"mode":"talk","reply":"I saved everything."}"#.utf8)
        precondition(StreamDialogue.read(invalid, message: "Hello", meeting: false, guided: true)?.reply != "I saved everything.")

        let stale = UUID()
        session.submit(stale)
        session.submit(stale)
        precondition(session.ids == [stale])
        for index in 1...12 {
            let id = UUID()
            session.submit(id)
            session.receive(stale, reply: "Late", wrapUp: true, traceID: nil)
            precondition(session.awaiting == id && !session.reviewing)
            let text = index == 1 ? answer!.reply : "और कौन सा विचार था? \(index)"
            session.receive(id, reply: text, wrapUp: false, traceID: nil)
            precondition(session.line == text && !session.reviewing)
        }
        precondition(session.context.previousPrompts?.count == 6)
        let token = UUID(), now = Date()
        var point = StreamCheckpoint(generation: token, version: "v", updated: now)
        point.guidedDump = session
        let resumed = try JSONDecoder().decode(StreamCheckpoint.self, from: JSONEncoder().encode(point))
        precondition(resumed.guidedDump == session && !resumed.valid(generation: UUID(), version: "v", now: now))
        precondition(!resumed.valid(generation: token, version: "v", now: now.addingTimeInterval(86400)))
        let ending = UUID()
        session.submit(ending)
        session.receive(ending, reply: "Let's leave it there.", wrapUp: GuidedDump.wrapUp(Data(#"{"wrapUp":true}"#.utf8)), traceID: nil)
        precondition(session.reviewing && session.line == "Let's leave it there.")
        session.another()
        precondition(!session.reviewing && session.requestID != nil)
        let pending = session.requestID!
        session.finish()
        session.invited(pending, text: "Late", traceID: nil)
        precondition(session.reviewing && session.line != "Late")
        for line in ["No", "I don't know", "That’s it for work", "I don't want you to stop asking", "Send it. That's all."] {
            precondition(!GuidedDump.explicitStop(line))
        }
        precondition(GuidedDump.explicitStop("That's all for now!"))
        precondition(GuidedDump.privateTurn("Don’t save this."))
        precondition(!GuidedDump.privateTurn("Save this file"))
        print("Opening, retries, interruption, same-topic continuation, multilingual turns, review, privacy and evidence checks passed")
    }
}

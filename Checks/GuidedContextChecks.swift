// swiftc -swift-version 6 River/Models/{DailyRhythm,StreamPolicy}.swift River/Services/StreamMemory.swift Checks/GuidedContextChecks.swift -o /tmp/river-sweep && /tmp/river-sweep
import Foundation

@main struct GuidedContextChecks {
    static func main() throws {
        var guide = GuidedDump()
        let open = Data(#"{"reply":"Anything left to fix?","nextArea":"home"}"#.utf8)
        guide.invited(guide.requestID!, text: GuidedDump.invitationReply(open),
                      traceID: nil, area: GuidedDump.invitationArea(open))
        func turn(_ message: String, _ json: String, _ reply: String) {
            let id = UUID()
            let queued = guide.queuedContext
            precondition(queued.sweep == nil)
            guide.submit(id)
            let data = Data(json.utf8)
            let update = GuidedDump.Update.read(data, source: message, context: guide.context(for: id, queued: queued))
            guide.receive(id, reply: reply, wrapUp: false, traceID: nil, update: update)
        }
        turn("Not really.", #"{"reaction":"blank","nextArea":"people"}"#, "A reply to send?")
        precondition(guide.context.sweep?.blank == [.home])
        turn("Skip that.", #"{"reaction":"pass","nextArea":"travel"}"#, "Waiting on anything?")
        precondition(guide.context.sweep?.declined == [.people])
        turn("Waiting for the visa. Also writing a deck.",
             #"{"topics":[{"area":"travel","status":"waiting","quote":"Waiting for the visa"},{"area":"work","status":"open","quote":"writing a deck"},{"area":"work","status":"open","quote":"I run a company"}],"nextArea":"work"}"#,
             "What is the deck for?")
        let map = guide.context.sweep!
        precondition(map.asked == [.home,.people,.travel,.work] && map.topics.count == 2)
        let visa = map.topics[0].ref
        turn("Another project is a newsletter.",
             #"{"topics":[{"area":"work","status":"open","quote":"a newsletter"},{"area":"work","status":"wrong","quote":"Another"}]}"#, "Tell me more.")
        precondition(guide.context.sweep!.topics.filter { $0.area == .work }.count == 2)
        turn("My visa arrived.", """
            {"topics":[{"area":"travel","status":"resolved","quote":"My visa arrived","replaces":\(visa)}]}
            """, "Anything else?")
        precondition(!guide.context.sweep!.topics.contains { $0.ref == visa })
        precondition(guide.context.sweep!.topics.last?.status == .resolved)
        let before = guide.context.sweep
        turn("Other.", #"{"topics":[{"area":"work","status":"resolved","quote":"Other","replaces":999}],"nextArea":123}"#, "Other direction?")
        turn("Off the record, a secret.", #"{"topics":[{"area":"work","status":"open","quote":"a secret"}]}"#, "Okay.")
        precondition(guide.context.sweep == before)
        let extra = try guide.invitation(name: "Private Name", recent: [])
        precondition(extra.contains("newsletter") && !extra.contains("Private Name") && !extra.contains("secret"))
        let recent = (1...15).map { StreamDialogue.Exchange(person: "Turn \($0) " + String(repeating: "a", count: 950), river: "Answer \($0)") }
        let normal = StreamDialogue.assemble("new", recent: recent, introduction: nil)
        let guided = StreamDialogue.assemble("new", recent: recent, introduction: nil, guided: guide.context)
        precondition(normal.recent.count == 4 && normal.guidedCapture == nil)
        precondition(guided.recent.count == 10 && guided.recent.first!.person.hasPrefix("Turn 6 "))
        precondition(guided.recent.first!.person.count <= 240 && guided.recent.last!.person.count == 900)
        let echoes = GuidedDump.Context(previousPrompts: ["skipped", "Answer 14", "skipped", "current"])
        precondition(echoes.removingEchoes(in: guided.recent, current: "current").previousPrompts == ["skipped"])
        let request = try StreamDialogue.request(guided)
        let ordinary = try StreamDialogue.request(normal)
        precondition(request.brainDump.contains("newsletter") && request.systemPrompt.contains("nextArea"))
        precondition(!ordinary.brainDump.contains("newsletter") && !ordinary.systemPrompt.contains("nextArea"))
        let token = UUID()
        var saved = StreamCheckpoint(generation: token, version: "v", updated: .now)
        saved.guidedDump = guide
        let resumed = try JSONDecoder().decode(StreamCheckpoint.self, from: JSONEncoder().encode(saved))
        precondition(resumed.guidedDump?.context == guide.context)
        precondition(!resumed.valid(generation: token, version: "changed", now: .now))
        let old = try JSONDecoder().decode(GuidedDump.Context.self, from: Data(#"{"previousPrompts":["old"]}"#.utf8))
        precondition(old.sweep == nil)
        let stale = UUID(), latest = UUID()
        guide.submit(stale)
        guide.submit(latest)
        let delayed = GuidedDump.Update.read(Data(#"{"nextArea":"errands"}"#.utf8), source: "Another", context: guide.context)
        guide.receive(stale, reply: "Late", wrapUp: true, traceID: nil, update: delayed)
        precondition(guide.awaiting == latest && guide.context.sweep == before)
        for n in 0..<24 {
            turn("Book \(n)", """
              {"topics":[{"area":"interests","status":"covered","quote":"Book \(n)"}]}
              """, "Whatever else comes to mind")
        }
        precondition(guide.context.sweep?.topics.count == 12)
        precondition(guide.context.sweep!.topics.contains { $0.quote == "writing a deck" })
        print("Guided history, area cues, evidence, same-area threads, corrections, privacy, resume and limits passed")
    }
}

import Foundation

@main enum StreamPolicyChecks {
    static func main() throws {
        precondition(!StreamPolicy.needsReview("Email Neha tomorrow. कल राहुल को फोन करना है।", seconds: 8))
        precondition(!StreamPolicy.needsReview("明日の朝に電話してください", seconds: 5))
        precondition(StreamPolicy.needsReview("ठीक है order つो", seconds: nil))
        precondition(StreamPolicy.needsReview("the invoice", seconds: 95))
        precondition(StreamPolicy.needsReview(String(repeating: "hello ", count: 18), seconds: 20))
        let answer = "Draft a sentence about your idea."
        for value in ["  " + answer, #"{"reply":"Draft a sentence about your idea."}"#] {
            precondition(StreamPolicy.followUpReply(Data(value.utf8)) == answer)
        }
        for value in ["", "null", "[]", #"{"error":"bad request"}"#, #"{"reply":"unfinished"#,
                      "<html>Unavailable</html>", String(repeating: "a", count: 651)] {
            precondition(StreamPolicy.followUpReply(Data(value.utf8)) == nil)
        }
        let message = "Send Jo the draft. How should it end?"
        let mixed = Data(#"{"mode":"talk","reply":"End with a question.","tasks":[{"source":"Send Jo the draft."}]}"#.utf8)
        precondition(StreamDialogue.read(mixed, message: message, meeting: false)?.mode == .save)
        precondition(StreamDialogue.read(mixed, message: "Help me think", meeting: false) == nil)
        precondition(StreamDialogue.read(mixed, message: message, meeting: true)?.mode == .talk)
        precondition(StreamDialogue.read(Data("A simple reply".utf8), message: message, meeting: false)?.mode == .talk)
        let question = Data(#"{"mode":"talk","reply":"We can explore it.","thoughts":[{"text":"Why not both?"}]}"#.utf8)
        precondition(StreamDialogue.read(question, message: "Why not both?", meeting: false)?.mode == .talk)
        func response(_ kind: String, _ reply: String, _ source: String = "Send Jo the draft.") throws -> StreamDialogue.Answer? {
            let data = try JSONSerialization.data(withJSONObject: ["mode": "talk", "replyKind": kind, "reply": reply, "tasks": [["source": source]]] as [String: Any])
            return StreamDialogue.read(data, message: source + " How should it end?", meeting: false)
        }
        let receipts = try [
            response("receipt", ""), response("receipt", "I'll remind you."),
            response("answer", "I can’t send a notification from here."),
            response("reflection", "I’ve saved that."), response("unknown", "Done."),
            response("receipt", "मैं याद दिलाऊँगा।", "मुझे रिपोर्ट भेजनी है।")
        ]
        precondition(receipts.allSatisfy { $0?.mode == .save && $0?.reply == "" })
        let advice = try response("answer", "End with a question.")
        let feeling = try response("reflection", "That sounds exhausting.")
        precondition(advice?.reply == "End with a question." && feeling?.reply == "That sounds exhausting.")
        let empty = Data(#"{"mode":"talk","replyKind":"receipt","reply":"","tasks":[]}"#.utf8)
        precondition(StreamDialogue.read(empty, message: message, meeting: false) == nil)
        let falseClaim = Data(#"{"mode":"talk","reply":"Reminder set."}"#.utf8)
        precondition(StreamDialogue.read(falseClaim, message: message, meeting: false)?.reply == "I didn’t make any changes.")
        let move = Data(#"{"mode":"edit","edit":{"action":"moveEvent","target":"T1","value":"Monday"}}"#.utf8)
        let change = StreamDialogue.read(move, message: "Actually the reviews moved to Monday.", meeting: false)
        precondition(change?.edit?.action == .moveEvent && change?.edit?.value == "Monday")
        precondition(StreamDialogue.read(move, message: "Move it to Tuesday", meeting: false)?.edit == nil)
        precondition(StreamDialogue.read(move, message: "Monday", meeting: true)?.edit == nil)
        precondition(StreamDialogue.read(move, message: "Next Monday", meeting: false)?.edit == nil)
        let both = Data(#"{"mode":"edit","edit":{"action":"complete","target":"T1"},"tasks":[{"source":"Send it"}]}"#.utf8)
        let rejected = StreamDialogue.read(both, message: "Send it", meeting: false)
        precondition(rejected?.mode == .edit && rejected?.edit == nil)
        for action in ["complete", "delete", "stopReminder"] {
            let data = try JSONSerialization.data(withJSONObject: ["mode":"edit","edit":["action":action,"target":"T2"]] as [String: Any])
            precondition(StreamDialogue.read(data, message: "Change this", meeting: false)?.edit?.target == "T2")
        }
        precondition(!StreamDialogue.stream.contains("explain they need to edit the item"))
        let history = (0...6).map { StreamDialogue.Exchange(person: "person-\($0)", river: "reply-\($0)") }
        let encoded = try StreamDialogue.input(message, recent: history, introduction: nil)
        precondition(!encoded.contains("person-2") && encoded.contains("person-3") && encoded.contains("reply-6"))
        let old = try JSONDecoder().decode(Introduction.self, from: Data(#"{"asked":["yesterday"]}"#.utf8))
        precondition(old.question == Introduction.opening)
        let opener = "What part of the festival needs your attention?"
        let generated = Data(#"{"question":"What part of the festival needs your attention?"}"#.utf8)
        precondition(Introduction.generated(generated, avoiding: []) == opener)
        precondition(Introduction.generated(generated, avoiding: [opener.uppercased()]) == nil)
        precondition(!Introduction.valid(Introduction.opening, avoiding: []))
        precondition(!Introduction.valid("What do you do? How often?", avoiding: []))
        precondition(Introduction.generated(Data("invalid".utf8), avoiding: []) == nil)
        let initial = Introduction(prompt: opener, summary: "I help organize a festival.")
        let again = initial.following(opener, summary: nil)
        precondition(again.prompt != opener && again.summary == initial.summary)
        let skipped = again.following(again.question, summary: nil)
        precondition(skipped.prompt != opener && skipped.prompt != again.prompt)
        let final = skipped.following(nil, summary: "I help organize a festival once a year.", finish: true)
        precondition(final.prompt == nil && final.summary?.contains("once a year") == true)
        let data = try JSONEncoder().encode(skipped)
        let restored = try JSONDecoder().decode(Introduction.self, from: data)
        precondition(skipped == restored)
        let special = try StreamDialogue.input("That was a one-off.", recent: [], introduction: restored)
        precondition(special.contains(restored.question) && special.contains(opener))
        for n in Introduction.directions.indices {
            let fallback = Introduction.alternative(n, avoiding: [])
            precondition(Introduction.valid(fallback, avoiding: []))
            precondition(Introduction.alternative(n, avoiding: [fallback]) != fallback)
        }
        precondition(!StreamDialogue.stream.contains(#""estimatedMinutes":15"#))
        // Dismissing an offer is not an entitlement. Replays and restores are inert.
        typealias Gate = Introduction.Handoff
        func gate(_ value: Gate = .pending, checked: Bool = true, paid: Bool = true,
                  memory: String = "on", profile: Bool = false, hidden: Bool = false) -> Gate {
            value.resolved(checked: checked, paid: paid, memory: memory, hasProfile: profile, hidden: hidden)
        }
        precondition(gate(checked: false) == .pending && gate(paid: false) == .pending)
        precondition(gate(memory: "") == .pending && gate(memory: "off") == .skipped)
        precondition(gate(profile: true) == .finished && gate(hidden: true) == .finished)
        precondition(gate() == .started && gate(.finished) == .finished && gate(.skipped) == .skipped)
        let first = initial.following("What would help?", summary: "I want to run.")
        let other = first.skipping(to: "When would that work?")
        precondition(first.answers == 1 && other.answers == 1 && other.summary == first.summary)
        let second = other.following("What might change?", summary: "My shifts vary.")
        precondition(second.readyForReview == false && second.prompt != nil)
        let third = second.following("Which days vary?", summary: nil)
        precondition(third.readyForReview == true && third.answers == 3 && third.prompt == nil)
        precondition(second.availableAngles.isEmpty)
        let one = initial.following(nil, summary: "I prefer one step.")
        precondition(one.readyForReview == false && one.prompt != nil && !one.history.contains(Introduction.opening))
        let sales = Data(#"{"next":"review","question":"What will your pricing be?","reply":"That takes time.","summary":"I work on an app."}"#.utf8)
        let parsed = StreamDialogue.read(sales, message: "I work on an app.", meeting: true)!
        let pivot = initial.following(parsed.question, summary: parsed.summary, angle: parsed.angle)
        precondition(pivot.prompt == initial.nextQuestions["step"] && pivot.readyForReview == false)
        let irregular = initial.following(nil, summary: "My shifts vary.", angle: "step", covered: ["step"])
        precondition(irregular.prompt == initial.nextQuestions["plan"])
        precondition(irregular.nextQuestions["step"] == nil && irregular.nextQuestions["plan"] == nil)
        let personal = initial.following(nil, summary: "I study.", angle: "sort")
        precondition(personal.prompt == initial.nextQuestions["sort"])
        let corrected = personal.following(nil, summary: "", angle: "sort")
        precondition(corrected.prompt != personal.prompt && corrected.summary == "")
        precondition(Introduction.directions.allSatisfy { !$0.1.contains("someone else") })
        let legacy = try JSONDecoder().decode(Introduction.self, from: Data("{}".utf8))
        precondition(legacy.question == Introduction.opening)
        for step in ["stop", "capture"] {
            let payload = try JSONSerialization.data(withJSONObject: ["next": step, "reply": "Okay.", "question": opener, "summary": "discard me", "mode": "save"])
            let parsed = StreamDialogue.read(payload, message: message, meeting: true)
            precondition(parsed?.mode == .talk && parsed?.introductionStep?.rawValue == step)
            precondition(parsed?.question == nil && parsed?.summary == nil)
        }
        let context = try StreamDialogue.input("yes", recent: [], introduction: second, profile: "Old draft")
        precondition(context.contains("My shifts vary.") && !context.contains("Old draft"))
        let personalNote = "Give me one task at a time."
        let combined = String(repeating: "a", count: 700) + "\n\n" + personalNote
        let nextTurn = try StreamDialogue.input("Help me start", recent: [], introduction: nil, profile: combined)
        precondition(nextTurn.contains(personalNote))
        let revision = second.addingMore(to: "I edited this draft.")
        let restoredRevision = try JSONDecoder().decode(Introduction.self, from: JSONEncoder().encode(revision))
        let revisionInput = try StreamDialogue.input("More", recent: [], introduction: restoredRevision, profile: "Old draft")
        precondition(restoredRevision.addingToDraft == true && restoredRevision.nextQuestions.isEmpty)
        precondition(revisionInput.contains("I edited this draft.") && !revisionInput.contains("Old draft"))
        let revised = restoredRevision.following("Another question?", summary: combined, angle: "plan")
        precondition(revised.readyForReview == true && revised.prompt == nil && revised.summary == combined)
        let payload = try JSONSerialization.data(withJSONObject: ["reply": "Okay.", "summary": combined])
        precondition(StreamDialogue.read(payload, message: message, meeting: true, revising: true)?.summary == combined)
        precondition(StreamDialogue.read(payload, message: message, meeting: true) == nil)
        precondition(StreamDialogue.read(Data("Okay.".utf8), message: message, meeting: true, revising: true) == nil)
        try checkNaturalIntroduction()
        print("Stream policy checks passed")
    }

    static func checkNaturalIntroduction() throws {
        let start = Introduction(prompt: Introduction.directions[0].1)
        let input = try StreamDialogue.input("I'm restoring a boat.", recent: [], introduction: start)
        precondition(input.contains("availableAngles") && !input.contains("nextQuestions"))
        for question in start.nextQuestions.values { precondition(!input.contains(question)) }
        func apply(_ state: Introduction, _ message: String, _ question: String,
                   _ angle: String, _ next: String = "continue", _ facts: [[String: String]] = []) throws -> Introduction {
            let data = try JSONSerialization.data(withJSONObject:
                ["reply":"That gives me a picture.", "question":question, "angle":angle, "next":next, "facts":facts])
            let answer = StreamDialogue.read(data, message: message, meeting: true)!
            return state.following(answer, message: message)!
        }
        let project = "I'm restoring a boat called Sol."
        let ask = "What else is competing with Sol for your attention?"
        let direct = try apply(start, project, "", "step", "review",
                               [["kind":"project","text":project,"evidence":project]])
        precondition(direct.readyForReview == true && direct.prompt == nil && direct.takeaway != nil)
        precondition(direct.summary == project && !Introduction.firstUse(direct.facts!).contains("Sol"))
        let useful = Data(#"{"reply":"Compare the two options by cost first.","firstUse":"decide","next":"review","facts":[]}"#.utf8)
        let response = StreamDialogue.read(useful, message: "I have two choices.", meeting: true)!
        let review = direct.following(response, message: "I have two choices.")!
        let resumed = try JSONDecoder().decode(Introduction.self, from: JSONEncoder().encode(review))
        precondition(resumed.firstUseKey == "decide" && resumed.takeaway == response.reply)
        precondition(Introduction.firstUse([], key: resumed.firstUseKey).contains("compare"))
        precondition(Introduction.firstUse([], key: "private guess") == Introduction.firstUse([]))
        let first = try apply(start, project, ask, "sort", "continue",
                              [["kind":"project","text":project,"evidence":project]])
        precondition(first.prompt == ask && first.readyForReview == false)
        let leisure = "I like long walks and watching TV. It can be educational or entertaining."
        let bridge = "Which of those matters most this week?"
        let second = try apply(first, leisure, bridge, "decide")
        precondition(second.prompt == bridge && second.facts?.last?.kind == "preference")
        precondition(second.summary?.contains(leisure) == true)
        let wish = "I'd like to have more time to travel."
        let done = try apply(second, wish, "", "plan", "review",
                             [["kind":"project","text":"I’d like to have more time to travel.","evidence":wish]])
        precondition(done.prompt == nil && done.readyForReview == true && done.answers == 3)
        precondition(done.facts?.map(\.kind) == ["project","preference","goal"])
        for invalid in ["What would you like me to help you with most?", "What would you like to have more time for?",
                        "How can I help you?", "What is your pricing strategy?", "How do you unwind?", ask, "Who? Why?"] {
            let fallback = try apply(first, "I don't know.", invalid, "decide")
            precondition(fallback.prompt == first.nextQuestions["decide"], invalid)
        }
        let repeated = try apply(first, "It depends.", "What do weekends look like?", "sort")
        precondition(repeated.prompt != "What do weekends look like?")
        let translated = try apply(start, "Je travaille en cuisine.", "Qu’est-ce qui passe avant le service ?", "sort")
        precondition(translated.prompt == "Qu’est-ce qui passe avant le service ?")
        for words in ["What can you help me with?", "I like cycling but I stopped.", "I love these private notes.",
                      "I hope you can help me.", "I want to know what I said.", "I like pottery. Don't save this."] {
            let noFacts = try apply(start, words, ask, "step")
            precondition(noFacts.facts?.isEmpty == true, words)
        }
        let pair = try apply(start, "I enjoy jazz. I hope to learn piano.", "", "remember")
        precondition(pair.facts?.map(\.kind) == ["preference", "goal"])
        let hobby = try apply(start, "I really enjoy drawing portraits.", ask, "step")
        precondition(hobby.facts?.first?.kind == "preference")
        let goal = try apply(first, "I hope to learn Japanese.", "", "remember", "review",
                             [["kind":"project","text":"I study Japanese.","evidence":"I hope to learn Japanese."]])
        precondition(goal.facts?.last?.kind == "goal" && goal.facts?.last?.text == "I hope to learn Japanese.")
        print("Contextual questions, early review, preference recovery and goal corrections passed")
    }
}

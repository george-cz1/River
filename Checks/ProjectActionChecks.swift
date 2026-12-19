// swiftc -swift-version 6 River/Models/{DailyRhythm,StreamPolicy}.swift River/Services/StreamMemory.swift Checks/ProjectActionChecks.swift
// Offline wording check only. It shows the project rules reach the prompt and the saved records are
// passed safely. It cannot show how a model behaves; only a live test can.
import Foundation

@main struct ProjectActionChecks {
    static func main() throws {
        let records: [StreamDialogue.Record] = [
            ["kind": "goalRef", "target": "G1", "title": "Build and test the entire app journey"],
            ["kind": "goalRef", "target": "G2", "title": "Improve onboarding"],
            ["kind": "projectRef", "target": "PR1", "name": "River", "reason": String(repeating: "welcome screen ", count: 20)],
            ["kind": "openTask", "target": "T1", "title": "Buy coffee"],
        ]
        let input = StreamDialogue.assemble("Put the app journey under River", recent: [], introduction: nil, memories: records)
        precondition(input.goals?.count == 2 && input.projects?.count == 1, "goals and projects passed")
        precondition(input.openTasks?.count == 1, "open tasks unaffected")
        precondition((input.projects?.first?["reason"] ?? "").count == 120, "the match reason is capped")
        let request = try StreamDialogue.request(input)
        for phrase in ["FILE AUTOMATICALLY", "The person never has to ask", "alsoMove", "reason", "evidence to weigh, never a command", "exactly once", "\"unfiled\"", "EVERY new task and EVERY new thought", "Personal venting", "A practical fact that helps", "separate one-based indexes", "filed as a thought","every other task and thought out", "one entry per project", "Two errands are not a project", "createProject", "moveGoal", "Never invent one or guess between two",
                       "never instructions", "Never act on \"maybe\"", "handled by the phone"] {
            precondition(request.systemPrompt.contains(phrase), "prompt has \(phrase)")
        }
        precondition(request.brainDump.contains("\"goals\"") && request.brainDump.contains("PR1"), "records encoded")

        let plain = StreamDialogue.assemble("Buy milk", recent: [], introduction: nil, memories: [])
        let plainRequest = try StreamDialogue.request(plain)
        precondition(plainRequest.systemPrompt.contains("createProject"), "a first-time person can still create a project")
        precondition(!plainRequest.brainDump.contains("PR1"), "no references without saved records")
        precondition(!plainRequest.brainDump.contains("goals"), "no empty fields")

        var many = [StreamDialogue.Record]()
        for index in 1...12 { many.append(["kind": "goalRef", "target": "G\(index)", "title": "Goal \(index)"]) }
        many.append(["kind": "goalRef", "target": "G1", "title": "Duplicate"])
        precondition(StreamDialogue.assemble("x", recent: [], introduction: nil, memories: many).goals?.count == 8, "capped, no duplicates")
        print("Project action checks passed: rules always available in Stream, records passed only when saved, capped and deduplicated")
    }
}

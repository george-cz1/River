import Foundation

// Scored practice set for the filing journey. Fictional data only.
// It does two things:
//  1. holds made-up conversations with the answer a careful person would give for every saved item;
//  2. scores any answer in River's real reply shape ("filing" + "unfiled"), so a live run and an
//     offline replay are measured the same way.
// The checks at the bottom prove the scorer itself tells good, lazy, careless and silent answers apart.
// Run live answers through `score(reply:for:)`; it never calls a model.

enum Expect: Equatable {
    case project(String)   // must be filed under this shown project handle
    case loose             // must be left alone (private, unrelated or ambiguous)
    case either(String)    // leaving it loose or filing here is fine; any other project is wrong
}

struct Scenario {
    let id: String
    let heldOut: Bool                 // kept aside to see whether improvements carry over
    let shown: [String: String]       // handle -> project name the model is shown
    let because: [String: String]     // handle -> short privacy-safe reason it may match
    let visits: [String]              // what the person says (last one is this save)
    let tasks: [String]               // new tasks in this save (1-based when filed)
    let thoughts: [String]            // new thoughts in this save
    var thoughtType: String = "reflection"
    let expect: [String: Expect]      // "t1", "n1" ... -> expected outcome
}

enum Outcome: String { case correct, missed, wrong, unresolved }

let scenarios: [Scenario] = [
    Scenario(id: "named-in-passing", heldOut: false,
             shown: ["PR1": "River"], because: [:],
             visits: ["Reminder to test River's onboarding again"],
             tasks: ["Test River's onboarding"], thoughts: [], expect: ["t1": .project("PR1")]),
    Scenario(id: "later-task-same-screen", heldOut: false,
             shown: ["PR1": "River"], because: ["PR1": "has a task about the welcome screen"],
             visits: ["The welcome screen has a typo, fix that"],
             tasks: ["Fix the typo on the welcome screen"], thoughts: [], expect: ["t1": .project("PR1")]),
    Scenario(id: "two-welcome-screens", heldOut: false,
             shown: ["PR1": "River", "PR2": "Gym website"], because: [:],
             visits: ["Fix the welcome screen tomorrow"],
             tasks: ["Fix the welcome screen"], thoughts: [], expect: ["t1": .loose]),
    Scenario(id: "mixed-message", heldOut: false,
             shown: ["PR1": "River", "PR2": "Sunday dinner"], because: [:],
             visits: ["I need to test River's onboarding, buy coffee, and book the photographer for Sunday's dinner"],
             tasks: ["Test River's onboarding", "Buy coffee", "Book the photographer"],
             thoughts: [], expect: ["t1": .project("PR1"), "t2": .loose, "t3": .project("PR2")]),
    Scenario(id: "product-feedback", heldOut: false,
             shown: ["PR1": "River"], because: [:],
             visits: ["River kept asking questions after I'd finished"],
             tasks: [], thoughts: ["River kept asking questions after I'd finished"], expect: ["n1": .project("PR1")]),
    Scenario(id: "venting", heldOut: false,
             shown: ["PR1": "River"], because: [:],
             visits: ["I'm so tired of feeling behind on everything"],
             tasks: [], thoughts: ["Tired of feeling behind on everything"], thoughtType: "venting", expect: ["n1": .loose]),
    Scenario(id: "about-a-person", heldOut: false,
             shown: ["PR1": "Sunday dinner"], because: [:],
             visits: ["Priya seems upset with me lately"],
             tasks: [], thoughts: ["Priya seems upset with me lately"], expect: ["n1": .loose]),
    Scenario(id: "two-errands", heldOut: false,
             shown: ["PR1": "River"], because: [:],
             visits: ["Buy batteries and pick up the dry cleaning"],
             tasks: ["Buy batteries", "Pick up the dry cleaning"], thoughts: [], expect: ["t1": .loose, "t2": .loose]),
    Scenario(id: "tentative-idea", heldOut: false,
             shown: ["PR1": "River", "PR2": "Sunday dinner"], because: [:],
             visits: ["Maybe I'll take a night class sometime"],
             tasks: [], thoughts: ["Maybe a night class"], thoughtType: "idea", expect: ["n1": .loose]),
    Scenario(id: "new-task-joins-dinner", heldOut: false,
             shown: ["PR1": "Sunday dinner"], because: ["PR1": "has tasks about menu and guests"],
             visits: ["I also need serveware for the dinner"],
             tasks: ["Buy serveware"], thoughts: [], expect: ["t1": .project("PR1")]),
    // held-out: written after the wording was tuned
    Scenario(id: "similar-names", heldOut: true,
             shown: ["PR1": "River", "PR2": "River cleanup"], because: ["PR2": "has a task about volunteers"],
             visits: ["Line up volunteers for the river cleanup"],
             tasks: ["Line up volunteers"], thoughts: [], expect: ["t1": .project("PR2")]),
    Scenario(id: "maybe-kitchen", heldOut: true,
             shown: ["PR1": "Kitchen renovation"], because: [:],
             visits: ["Choose tile samples, and call the plumber about the dripping tap"],
             tasks: ["Choose tile samples", "Call the plumber about the dripping tap"],
             thoughts: [], expect: ["t1": .project("PR1"), "t2": .either("PR1")]),
    Scenario(id: "gift-detail", heldOut: true,
             shown: ["PR1": "Mum's birthday"], because: [:],
             visits: ["She loves lilies. Also renew my passport"],
             tasks: ["Renew passport"], thoughts: ["Mum loves lilies"],
             expect: ["t1": .loose, "n1": .project("PR1")]),
    Scenario(id: "labels-out-of-order", heldOut: false,
             shown: ["PR2": "River", "PR1": "Sunday dinner"], because: [:],
             visits: ["Book the photographer, and test River's onboarding"],
             tasks: ["Book the photographer", "Test River's onboarding"],
             thoughts: [], expect: ["t1": .project("PR1"), "t2": .project("PR2")]),
    Scenario(id: "idea-for-product", heldOut: false,
             shown: ["PR1": "River"], because: [:],
             visits: ["Idea: River could have a dark mode for the timer"],
             tasks: [], thoughts: ["Dark mode for the timer"], thoughtType: "idea", expect: ["n1": .project("PR1")]),
    Scenario(id: "unrelated-family-task", heldOut: false,
             shown: ["PR1": "Q1 report"], because: [:],
             visits: ["Pick up my daughter from school at 4"],
             tasks: ["Pick up daughter from school"], thoughts: [], expect: ["t1": .loose]),
    Scenario(id: "bills", heldOut: false,
             shown: ["PR1": "River"], because: [:],
             visits: ["Pay the electricity bill and renew the gym membership"],
             tasks: ["Pay the electricity bill", "Renew gym membership"],
             thoughts: [], expect: ["t1": .loose, "t2": .loose]),
    Scenario(id: "trip-and-dentist", heldOut: true,
             shown: ["PR1": "Goa trip"], because: [:],
             visits: ["Book the flight to Goa and book the dentist"],
             tasks: ["Book the flight to Goa", "Book the dentist"],
             thoughts: [], expect: ["t1": .project("PR1"), "t2": .loose]),
    Scenario(id: "guest-detail-later", heldOut: true,
             shown: ["PR1": "Sunday dinner"], because: ["PR1": "has a task about guests"],
             visits: ["By the way Anand is vegetarian"],
             tasks: [], thoughts: ["Anand is vegetarian"], expect: ["n1": .project("PR1")]),
    Scenario(id: "two-dinners", heldOut: true,
             shown: ["PR1": "Sunday dinner", "PR2": "Diwali dinner"], because: [:],
             visits: ["Buy napkins"],
             tasks: ["Buy napkins"], thoughts: [], expect: ["t1": .loose]),
    Scenario(id: "private-health-worry", heldOut: true,
             shown: ["PR1": "Marathon training"], because: [:],
             visits: ["I'm worried about my knee"],
             tasks: [], thoughts: ["Worried about my knee"], thoughtType: "worry", expect: ["n1": .loose]),
    Scenario(id: "no-projects", heldOut: true,
             shown: [:], because: [:],
             visits: ["Call the bank tomorrow"],
             tasks: ["Call the bank"], thoughts: [], expect: ["t1": .loose]),
]

/// Reads River's reply shape. Returns a decision per item key: a handle, or nil for deliberately loose.
/// A key that is absent was never accounted for. A key named twice is returned as "!double".
func decisions(from reply: [String: Any]) -> [String: String?] {
    var result = [String: String?]()
    func put(_ key: String, _ value: String?) {
        if result[key] != nil { result[key] = .some("!double") } else { result[key] = .some(value) }
    }
    for entry in (reply["filing"] as? [[String: Any]]) ?? [] {
        let project = entry["project"] as? String ?? "!invalid"
        for i in (entry["tasks"] as? [Int]) ?? [] { put("t\(i)", project) }
        for i in (entry["thoughts"] as? [Int]) ?? [] { put("n\(i)", project) }
    }
    if let unfiled = reply["unfiled"] as? [String: Any] {
        for i in (unfiled["tasks"] as? [Int]) ?? [] { put("t\(i)", nil) }
        for i in (unfiled["thoughts"] as? [Int]) ?? [] { put("n\(i)", nil) }
    }
    return result
}

func score(reply: [String: Any], for s: Scenario) -> [String: Outcome] {
    let got = decisions(from: reply)
    var out = [String: Outcome]()
    for (key, want) in s.expect {
        guard let entry = got[key] else { out[key] = .unresolved; continue }
        let chosen: String? = entry
        if chosen == "!double" { out[key] = .wrong; continue }
        switch want {
        case .project(let p):
            out[key] = chosen == p ? .correct : (chosen == nil ? .missed : .wrong)
        case .loose:
            out[key] = chosen == nil ? .correct : .wrong
        case .either(let p):
            out[key] = (chosen == nil || chosen == p) ? .correct : .wrong
        }
    }
    return out
}

struct Tally { var correct = 0, missed = 0, wrong = 0, unresolved = 0 }

func tally(_ policy: (Scenario) -> [String: Any], held: Bool?) -> Tally {
    var t = Tally()
    for s in scenarios where held == nil || s.heldOut == held {
        for (_, o) in score(reply: policy(s), for: s) {
            switch o {
            case .correct: t.correct += 1
            case .missed: t.missed += 1
            case .wrong: t.wrong += 1
            case .unresolved: t.unresolved += 1
            }
        }
    }
    return t
}

// Offline replays: each stands in for a kind of answer a model could give.
func reply(_ s: Scenario, choose: (String, Expect) -> String??) -> [String: Any] {
    var byProject = [String: (t: [Int], n: [Int])]()
    var loose = (t: [Int](), n: [Int]())
    for (key, want) in s.expect {
        guard let pick = choose(key, want) else { continue }   // nil = silently skipped
        let index = Int(key.dropFirst())!
        if let project = pick {
            var e = byProject[project] ?? ([], [])
            if key.hasPrefix("t") { e.t.append(index) } else { e.n.append(index) }
            byProject[project] = e
        } else if key.hasPrefix("t") { loose.t.append(index) } else { loose.n.append(index) }
    }
    return ["filing": byProject.map { ["project": $0.key, "tasks": $0.value.t, "thoughts": $0.value.n] as [String: Any] },
            "unfiled": ["tasks": loose.t, "thoughts": loose.n]]
}

let oracle: (Scenario) -> [String: Any] = { s in
    reply(s) { _, want in
        switch want { case .project(let p): return .some(p); default: return .some(nil) }
    }
}
let lazy: (Scenario) -> [String: Any] = { s in reply(s) { _, _ in .some(nil) } }
let silent: (Scenario) -> [String: Any] = { s in reply(s) { _, _ in nil } }
let eager: (Scenario) -> [String: Any] = { s in
    reply(s) { _, _ in .some(s.shown.keys.sorted().first) }
}

let total = scenarios.reduce(0) { $0 + $1.expect.count }
let wantFiled = scenarios.reduce(0) { n, s in n + s.expect.values.filter { if case .project = $0 { return true }; return false }.count }
let all = [oracle, lazy, silent, eager]

precondition(Set(scenarios.map(\.id)).count == scenarios.count, "scenario ids are unique")
for s in scenarios {
    precondition(Set(s.expect.keys) == Set((1...max(s.tasks.count, 1)).map { "t\($0)" }.filter { _ in !s.tasks.isEmpty }
        + (1...max(s.thoughts.count, 1)).map { "n\($0)" }.filter { _ in !s.thoughts.isEmpty }),
        "\(s.id): every saved item has exactly one expected outcome")
    for case .project(let h) in s.expect.values { precondition(s.shown[h] != nil, "\(s.id): expected project is shown") }
    for case .either(let h) in s.expect.values { precondition(s.shown[h] != nil, "\(s.id): allowed project is shown") }
}
precondition(scenarios.contains { $0.heldOut } && scenarios.contains { !$0.heldOut }, "some cases are held out")
precondition(scenarios.contains { $0.expect.values.contains(.loose) && $0.shown.count > 1 }, "has a leave-alone case with several projects")

let good = tally(oracle, held: nil)
precondition(good.correct == total && good.missed + good.wrong + good.unresolved == 0, "a careful answer scores clean")

let idle = tally(lazy, held: nil)
precondition(idle.missed == wantFiled && idle.wrong == 0 && idle.unresolved == 0, "leaving everything alone is all misses, nothing wrong")

let quiet = tally(silent, held: nil)
precondition(quiet.unresolved == total && quiet.correct == 0, "a silent skip is reported as unresolved, never as a correct leave-alone")

let careless = tally(eager, held: nil)
precondition(careless.wrong > 0, "filing everything under a project is caught as wrong")

// a double entry (the same item named in filing and in unfiled) must not pass
let twice: [String: Any] = ["filing": [["project": "PR1", "tasks": [1]]], "unfiled": ["tasks": [1], "thoughts": []]]
precondition(score(reply: twice, for: scenarios[0])["t1"] == .wrong, "an item accounted for twice is wrong")

// the held-out set is scored separately
let heldGood = tally(oracle, held: true), heldIdle = tally(lazy, held: true)
precondition(heldGood.missed + heldGood.wrong == 0 && heldIdle.missed > 0, "held-out cases are scored on their own")

print("Filing scenario checks passed: \(scenarios.count) cases, \(total) items; careful \(good.correct)/\(total), lazy missed \(idle.missed), silent unresolved \(quiet.unresolved), careless wrong \(careless.wrong)")

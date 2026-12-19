import Foundation
import SwiftData

/// Only short, relevant names and turn-local handles leave the device.
/// Applying and reversing links never save independently of the Stream turn.
@MainActor
struct StreamFiling {
    struct Ref {
        let id: UUID
        let name: String
        let parent: UUID?
        var reason: String?
    }
    var projects = [String: Ref]()
    var goals = [String: Ref]()

    static func key(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    static func references(in db: ModelContext, message: String, previous: String = "") throws -> Self {
        guard StreamMemory.permitsMemory(message), !GuidedDump.privateTurn(message) else { return Self() }
        let terms = StreamMemory.terms(message)
        let search = key(message + (StreamMemory.followsThread(message) ? " " + previous : ""))
        return try references(in: db, safe: StreamMemory.permitsMemory, message: message) { title in
            !title.isEmpty && (search.contains(key(title)) || !StreamMemory.terms(title).isDisjoint(with: terms))
        }
    }

    static func references(in db: ModelContext, safe: (String) -> Bool = { _ in true },
                           message: String = "", matching matches: (String) -> Bool) throws -> Self {
        var result = Self()
        let records = try db.fetch(FetchDescriptor<Project>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
        let tasks = try db.fetch(FetchDescriptor<FocusTask>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
        let active = tasks.filter {
            !$0.isCompleted && $0.excludedFromPlanning != true && ($0.isProjectGoal || $0.projectRecordID != nil)
                && safe($0.title) && !GuidedDump.privateTurn($0.title) && matches($0.title)
        }
        let candidates = active.filter(\.isProjectGoal)
        let parents = Set(active.compactMap(\.projectRecordID))
        // Only repeat words already in this turn. Never attach the historical title as evidence.
        let words = message.lowercased().split { !$0.isLetter }.map(String.init)
        var evidence = [UUID: [String]]()
        for task in active {
            guard let parent = task.projectRecordID else { continue }
            let terms = StreamMemory.terms(task.title)
            var shared = [String]()
            for word in words where terms.contains(word) && !shared.contains(word) {
                shared.append(word)
                if shared.count == 5 { break }
            }
            let best = evidence[parent] ?? []
            if shared.count > best.count || (shared.count == best.count && shared.lexicographicallyPrecedes(best)) {
                evidence[parent] = shared
            }
        }
        for p in records where p.resolvedStatus != .done && safe(p.name) && (matches(p.name) || parents.contains(p.id)) {
            result.projects["PR\(result.projects.count + 1)"] = Ref(id: p.id, name: p.name, parent: nil,
                reason: evidence[p.id].map { "Open task mentions " + String($0.joined(separator: " ").prefix(80)) })
            if result.projects.count == 8 { break }
        }
        for goal in candidates.prefix(8) {
            result.goals["G\(result.goals.count + 1)"] = Ref(id: goal.id, name: goal.title, parent: goal.projectRecordID)
        }
        return result
    }

    var hints: [[String: String]] {
        var records = [[String: String]]()
        for (handle, ref) in projects.sorted(by: { $0.key < $1.key }) {
            var hint = ["kind": "projectRef", "target": handle, "name": String(ref.name.prefix(120))]
            hint["reason"] = ref.reason
            records.append(hint)
        }
        for k in goals.keys.sorted() {
            guard let goal = goals[k] else { continue }
            var hint = ["kind": "goalRef", "target": k, "title": String(goal.name.prefix(160))]
            if let parent = goal.parent {
                hint["project"] = projects.first(where: { $0.value.id == parent })?.key ?? "already filed"
            }
            records.append(hint)
        }
        return records
    }

    struct Entry: Decodable {
        var tasks: [Int]?
        var thoughts: [Int]?
        var project: String
        var name: String?
        var alsoMove: [String]?
    }

    struct Action: Decodable {
        let action: String
        let goal, project, ref, name: String?
    }

    struct Envelope: Decodable {
        let mode: String
        let filing: [Entry]?
        let actions: [Action]?
        struct Unfiled: Decodable {
            let tasks: [Int]?
            let thoughts: [Int]?
        }
        var unfiled: Unfiled?

        enum Coverage { case complete, missing, invalid }

        func coverage(tasks: Int, thoughts: Int) -> Coverage {
            func check(_ assigned: [Int], _ loose: [Int]?, _ total: Int) -> Coverage {
                let all = assigned + (loose ?? [])
                guard all.allSatisfy({ $0 > 0 && $0 <= total }), Set(all).count == all.count else { return .invalid }
                return all.count == total ? .complete : .missing
            }
            let groups = filing ?? []
            let results = [check(groups.flatMap { $0.tasks ?? [] }, unfiled?.tasks, tasks),
                           check(groups.flatMap { $0.thoughts ?? [] }, unfiled?.thoughts, thoughts)]
            if results.contains(.invalid) { return .invalid }
            return results.contains(.missing) ? .missing : .complete
        }
    }

    struct Change {
        var before: UUID?
        var after: UUID
    }
    struct Result {
        var tasks = [UUID: Change]()
        var notes = [UUID: Change]()
        var created = [UUID: String]()
        var names = [UUID: String]()
        var message: String {
            let list = names.values.sorted().joined(separator: ", ")
            return tasks.isEmpty && notes.isEmpty ? "Project · " + list : "Filed under " + list
        }
    }
    enum Invalid: Error { case changed }

    // Decode explicit project commands separately. A malformed action can never become a capture.
    func entries(_ envelope: Envelope, source: String) -> [Entry]? {
        if envelope.mode == "save", envelope.actions == nil { return envelope.filing }
        guard envelope.mode == "project", envelope.filing == nil, envelope.unfiled == nil,
              let actions = envelope.actions, (1...12).contains(actions.count),
              source.range(of: #"(?i)\b(create|make|put|move|file|add|group|organize|organise)\b"#, options: .regularExpression) != nil,
              source.range(of: #"(?i)\b(maybe|might|should|don.t|not|never)\b"#, options: .regularExpression) == nil else { return nil }
        var items = [Entry]()
        for action in actions {
            switch action.action {
            case "createProject":
                guard let ref = action.ref, let name = action.name, action.goal == nil, action.project == nil,
                      ref.wholeMatch(of: #/new[1-9][0-9]?/#) != nil, !items.contains(where: { $0.project == ref }) else { return nil }
                items.append(Entry(project: ref, name: name))
            case "moveGoal":
                guard let ref = action.project, let goal = action.goal, action.name == nil, action.ref == nil else { return nil }
                if let i = items.firstIndex(where: { $0.project == ref }) {
                    items[i].alsoMove = (items[i].alsoMove ?? []) + [goal]
                } else if projects[ref] != nil {
                    items.append(Entry(project: ref, alsoMove: [goal]))
                } else { return nil }
            default: return nil
            }
        }
        return items
    }

    /// Stage every change before mutating any model, including newly created projects.
    func apply(_ envelope: Envelope, source: String, tasks: [FocusTask], notes: [JournalEntry],
               in db: ModelContext) throws -> Result? {
        guard let entries = entries(envelope, source: source), (1...8).contains(entries.count) else { return nil }
        let automatic = envelope.mode == "save"
        if automatic && envelope.coverage(tasks: tasks.count, thoughts: notes.count) != .complete { return nil }
        let saved = try db.fetch(FetchDescriptor<Project>())
        let all = try db.fetch(FetchDescriptor<FocusTask>())
        var result = Result()
        var destinations = Set<String>()
        var changed = [UUID: FocusTask]()
        var thoughtChanges = [UUID: JournalEntry]()
        var usedGoals = Set<String>()
        var usedRefs = Set<String>()
        for entry in entries {
            guard usedRefs.insert(entry.project).inserted else { return nil }
            let target: UUID
            let name: String
            if let ref = projects[entry.project] {
                guard entry.name == nil, let p = saved.first(where: { $0.id == ref.id && $0.name == ref.name }),
                      p.resolvedStatus != .done, saved.filter({ Self.key($0.name) == Self.key(p.name) }).count == 1 else { return nil }
                target = p.id
                name = p.name
            } else {
                guard entry.project.wholeMatch(of: #/new[1-9][0-9]?/#) != nil,
                      let title = entry.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                      (1...100).contains(title.count), Self.key(source).contains(Self.key(title)) else { return nil }
                let existing = saved.filter { Self.key($0.name) == Self.key(title) }
                if let p = existing.first {
                    guard existing.count == 1, p.resolvedStatus != .done else { return nil }
                    target = p.id
                    name = p.name
                } else {
                    target = UUID()
                    name = title
                    result.created[target] = title
                }
            }
            guard destinations.insert(Self.key(name)).inserted else { return nil }
            result.names[target] = name
            var group = [FocusTask]()
            var indexes = Set<Int>()
            for index in entry.tasks ?? [] {
                guard index > 0, index <= tasks.count, indexes.insert(index).inserted else { return nil }
                group.append(tasks[index - 1])
            }
            let newGoals = Set(group.filter(\.isProjectGoal).map(\.id))
            // A linked step and its goal cannot land in different projects.
            for task in tasks where task.isProjectStep && task.projectID.map(newGoals.contains) == true {
                guard group.contains(where: { $0.id == task.id }) else { return nil }
            }
            for index in entry.thoughts ?? [] {
                guard index > 0, index <= notes.count else { return nil }
                let note = notes[index - 1]
                guard result.notes[note.id] == nil, ![.worry, .venting].contains(note.resolvedType) else { return nil }
                result.notes[note.id] = Change(before: note.projectRecordID, after: target)
                thoughtChanges[note.id] = note
            }
            guard !automatic || !group.isEmpty || !(entry.thoughts ?? []).isEmpty else { return nil }
            let moves = entry.alsoMove ?? []
            if automatic && result.created[target] != nil && newGoals.count + moves.count < 2 { return nil }
            if automatic && !moves.isEmpty && result.created[target] == nil { return nil }
            for handle in moves {
                guard let ref = goals[handle], usedGoals.insert(handle).inserted,
                      let root = all.first(where: { $0.id == ref.id && $0.isProjectGoal }),
                      all.filter({ $0.isProjectGoal && !$0.isCompleted && Self.key($0.title) == Self.key(ref.name) }).count == 1,
                      root.title == ref.name, !root.isCompleted, root.excludedFromPlanning != true,
                      root.projectRecordID == ref.parent, !automatic || ref.parent == nil else { return nil }
                let members = all.filter { $0.projectID == root.id }
                guard members.allSatisfy({ $0.projectRecordID == nil || $0.projectRecordID == ref.parent }) else { return nil }
                group += members.filter { member in !tasks.contains(where: { $0.id == member.id }) }
            }
            let roots = Set(group.filter(\.isProjectGoal).map(\.id))
            for item in group {
                if item.isProjectStep, let parent = item.projectID, !roots.contains(parent),
                   !all.contains(where: { $0.id == parent && $0.projectRecordID == target }) { return nil }
                guard result.tasks[item.id] == nil else { return nil }
                result.tasks[item.id] = Change(before: item.projectRecordID, after: target)
                changed[item.id] = item
            }
        }
        for (id, name) in result.created { db.insert(Project(id: id, name: name)) }
        for (id, task) in changed { task.projectRecordID = result.tasks[id]?.after }
        for (id, note) in thoughtChanges { note.projectRecordID = result.notes[id]?.after }
        return result
    }

    /// Recheck membership before an undo or correction so newer edits always win.
    static func revise(_ result: Result, to destination: Project? = nil, in db: ModelContext) throws -> Result? {
        let tasks = try db.fetch(FetchDescriptor<FocusTask>())
        let notes = try db.fetch(FetchDescriptor<JournalEntry>())
        let projects = try db.fetch(FetchDescriptor<Project>())
        let existing = Set(projects.map(\.id))
        let previous = result.tasks.values.compactMap(\.before) + result.notes.values.compactMap(\.before)
        guard existing.isSuperset(of: previous), existing.isSuperset(of: result.names.keys) else { throw Invalid.changed }
        let members = tasks.filter { result.tasks[$0.id] != nil }
        let feedback = notes.filter { result.notes[$0.id] != nil }
        guard members.count == result.tasks.count, feedback.count == result.notes.count,
              members.allSatisfy({ $0.projectRecordID == result.tasks[$0.id]?.after }),
              feedback.allSatisfy({ $0.projectRecordID == result.notes[$0.id]?.after }) else { throw Invalid.changed }
        let roots = Set(members.filter(\.isProjectGoal).map(\.id))
        guard !tasks.contains(where: { $0.projectID.map(roots.contains) == true && result.tasks[$0.id] == nil })
        else { throw Invalid.changed }
        if destination != nil {
            guard result.names.count == 1, !members.isEmpty || !feedback.isEmpty,
                  members.allSatisfy({ !$0.isProjectStep || $0.projectID.map(roots.contains) == true })
            else { throw Invalid.changed }
        }
        var revised = Result()
        for item in members {
            guard let c = result.tasks[item.id] else { continue }
            item.projectRecordID = destination?.id ?? c.before
            if let destination { revised.tasks[item.id] = Change(before: c.after, after: destination.id) }
        }
        for item in feedback {
            guard let c = result.notes[item.id] else { continue }
            item.projectRecordID = destination?.id ?? c.before
            if let destination { revised.notes[item.id] = Change(before: c.after, after: destination.id) }
        }
        if let destination {
            revised.names[destination.id] = destination.name
            return revised
        }
        for project in projects where result.created[project.id] == project.name &&
            project.summary == nil && project.endDate == nil && project.resolvedStatus == .active &&
            !tasks.contains(where: { $0.projectRecordID == project.id }) &&
            !notes.contains(where: { $0.projectRecordID == project.id }) {
            db.delete(project)
        }
        return nil
    }
}

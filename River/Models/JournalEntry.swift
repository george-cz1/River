import Foundation
import SwiftData

@Model
final class JournalEntry {
    var id: UUID = UUID()
    var streamCaptureID: UUID?
    // nil = infer locally. An empty saved list intentionally leaves a note unfiled.
    var thoughtSubjects: [String]?
    /// The saved Project this Thought belongs to, if the person or River linked one.
    var projectRecordID: UUID?
    var thoughtCategory: String?
    var parentThoughtID: UUID?
    var revisitHidden: Bool?
    var text: String = ""
    /// Raw value of `ThoughtType` (stored as String for CloudKit).
    var thoughtType: String = "reflection"
    var createdAt: Date = Date()
    /// Raw value of `ThoughtType` when the user reclassifies an entry.
    var userOverriddenType: String?
    /// JSON blob for future use (e.g. extracted date for reminders).
    var metadata: String?
    var planningQuestion: String?
    /// nil follows recent planning defaults, true prioritizes, false excludes.
    var useForPlanning: Bool?
    var memoryKind: String?
    var memoryCorrection: String?
    var memoryConfirmedAt: Date?
    var memoryExpiresAt: Date?
    var learnedGeneration: String?
    var learnedKind: String?
    var learnedQuote: String?
    var learnedUntil: Date?

    init(text: String, type: ThoughtType) {
        self.id = UUID()
        self.text = text
        self.thoughtType = type.rawValue
        self.createdAt = Date()
    }

    var resolvedType: ThoughtType {
        if let override = userOverriddenType, let type = ThoughtType(rawValue: override) {
            return type
        }
        return ThoughtType(rawValue: thoughtType) ?? .reflection
    }

    func reclassify(to type: ThoughtType, in context: ModelContext, onTask: ((Bool) -> Void)? = nil) -> Bool {
        let previous = userOverriddenType
        var created: FocusTask?
        do {
            if type == .task {
                let title = text
                let matching = FetchDescriptor<FocusTask>(
                    predicate: #Predicate { !$0.isCompleted && $0.title == title }
                )
                if try context.fetchCount(matching) == 0 {
                    let task = FocusTask(title: title)
                    task.sourceThoughtID = id
                    context.insert(task)
                    created = task
                }
            }
            userOverriddenType = type.rawValue
            try context.save()
            if type == .task { onTask?(created != nil) }
            return true
        } catch {
            userOverriddenType = previous
            if let created { context.delete(created) }
            return false
        }
    }
}

enum MemoryKind: String, CaseIterable {
    case preference = "Preference", intention = "Intention", project = "Project"
    case role = "Role", routine = "Routine", context = "Context"
}

extension JournalEntry {
    func learned(at now: Date, generation: String?) -> Bool {
        guard let generation, learnedGeneration == generation, useForPlanning == nil,
              userOverriddenType == nil, let end = learnedUntil, now < end,
              let learnedKind, MemoryKind(rawValue: learnedKind) != nil,
              let learnedQuote, text.localizedCaseInsensitiveContains(learnedQuote) else { return false }
        return true
    }

    func learn(_ suggestion: ConversationMemory.Suggestion, generation: String, captured: Date) {
        guard suggestion.automatic, useForPlanning == nil, learnedGeneration == nil else { return }
        learnedKind = suggestion.kind.rawValue
        learnedGeneration = generation
        learnedQuote = suggestion.quote.trimmingCharacters(in: CharacterSet(charactersIn: ".!"))
        learnedUntil = Calendar.current.date(byAdding: .day, value: suggestion.kind == .role ? 90 : 30, to: captured)
    }

    var planningText: String { memoryCorrection ?? text }
    var planningKind: MemoryKind { memoryKind.flatMap(MemoryKind.init) ?? .context }

    func planningEligible(at now: Date) -> Bool {
        if let useForPlanning {
            return useForPlanning && (memoryExpiresAt.map { $0 > now } ?? true)
        }
        guard learnedGeneration == nil else { return false }
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: now),
              createdAt >= cutoff else { return false }
        switch resolvedType {
        case .decision, .reminder: return true
        case .reflection: return planningQuestion != nil
        default: return false
        }
    }

    // Corrections belong to planning only. Never mutate the user's Journal text.
    func setMemory(_ enabled: Bool?, kind: MemoryKind = .context, wording: String? = nil,
                   expires: Date? = nil, now: Date = Date(), in context: ModelContext) throws {
        let previous = (useForPlanning, memoryKind, memoryCorrection, memoryConfirmedAt, memoryExpiresAt)
        let priorLearning = (learnedGeneration, learnedKind, learnedQuote, learnedUntil)
        learnedGeneration = nil
        learnedKind = nil
        learnedQuote = nil
        learnedUntil = nil
        useForPlanning = enabled
        memoryKind = enabled == true ? kind.rawValue : nil
        memoryCorrection = enabled == true && wording != text ? wording : nil
        memoryConfirmedAt = enabled == true ? now : nil
        memoryExpiresAt = enabled == true ? expires : nil
        do { try context.save() }
        catch {
            (useForPlanning, memoryKind, memoryCorrection, memoryConfirmedAt, memoryExpiresAt) = previous
            (learnedGeneration, learnedKind, learnedQuote, learnedUntil) = priorLearning
            throw error
        }
    }
}

extension JournalEntry {
    func linkTask(title: String, in context: ModelContext) throws -> FocusTask {
        let source = id
        let descriptor = FetchDescriptor<FocusTask>(predicate: #Predicate {
            $0.sourceThoughtID == source && !$0.isCompleted
        })
        if let existing = try context.fetch(descriptor).first { return existing }
        let task = FocusTask(title: title)
        task.sourceThoughtID = source
        context.insert(task)
        do { try context.save(); return task }
        catch { context.delete(task); throw error }
    }
}

struct ThoughtEdit {
    var subjects: [String]?
    var category: String?
    var type: String?

    init(_ entry: JournalEntry) {
        subjects = entry.thoughtSubjects
        category = entry.thoughtCategory
        type = entry.userOverriddenType
    }

    private func set(_ entry: JournalEntry) {
        entry.thoughtSubjects = subjects
        entry.thoughtCategory = category
        entry.userOverriddenType = type
    }

    func apply(to entry: JournalEntry, in context: ModelContext) -> Bool {
        let prior = ThoughtEdit(entry)
        set(entry)
        do { try context.save(); return true }
        catch { prior.set(entry); return false }
    }
}

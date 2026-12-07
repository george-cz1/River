import Foundation

// MARK: - Data Models

struct PlanningContext {
    let existingTaskCount: Int
    let timeOfDay: String   // "morning" | "afternoon" | "evening"

    /// Builds a context for the current time of day.
    static func current(openTaskCount: Int, date: Date = Date()) -> PlanningContext {
        let hour = Calendar.current.component(.hour, from: date)
        let timeOfDay: String
        switch hour {
        case 5..<12: timeOfDay = "morning"
        case 12..<17: timeOfDay = "afternoon"
        default: timeOfDay = "evening"
        }
        return PlanningContext(existingTaskCount: openTaskCount, timeOfDay: timeOfDay)
    }
}

enum TaskCategory: String, Codable {
    case warmup
    case deepWork
    case admin
    case creative
}

struct PlanResult {
    let tasks: [ProposedTask]
    let deferredCount: Int
    let acknowledged: String?
}

// MARK: - Service

@Observable
@MainActor
final class AIPlanningService {
    static let shared = AIPlanningService()

    enum PlanningError: LocalizedError {
        case networkError(Error)
        case invalidResponse
        case rateLimited
        case notAuthorized

        var errorDescription: String? {
            switch self {
            case .networkError: return "Check your connection and try again."
            case .invalidResponse: return "Something went wrong on our end. Try again."
            case .rateLimited: return "You've planned a lot today — try again tomorrow."
            case .notAuthorized: return "AI planning is a Pro feature."
            }
        }
    }

    private(set) var isTranscribing = false
    private(set) var isPlanning = false
    private(set) var lastError: PlanningError?

    // Proxy base URL — set to deployed worker URL before release.
    // DEBUG builds use mock data so the UI is testable without a running proxy.
    private let proxyBaseURL = "https://river-proxy.workers.dev"

    private init() {}

    // MARK: - Public API

    func transcribe(audioFileURL: URL) async throws -> String {
        isTranscribing = true
        defer { isTranscribing = false }

        #if DEBUG
        try await Task.sleep(for: .seconds(1.5))
        return "I need to finish the deck for the Tuesday meeting, also reply to Sarah's email about the contract review, oh and I completely forgot to pay the electric bill, and I was thinking I should probably review the Q3 numbers before the call."
        #else
        return try await performTranscription(audioFileURL: audioFileURL)
        #endif
    }

    func plan(brainDump: String, context: PlanningContext) async throws -> PlanResult {
        isPlanning = true
        defer { isPlanning = false }

        #if DEBUG
        try await Task.sleep(for: .seconds(2))
        return mockPlanResult()
        #else
        let result = try await classifyDump(brainDump: brainDump, context: context)
        return PlanResult(tasks: result.tasks, deferredCount: result.deferredCount, acknowledged: result.acknowledged)
        #endif
    }

    func classifyDump(brainDump: String, context: PlanningContext) async throws -> ClassificationResult {
        isPlanning = true
        defer { isPlanning = false }

        #if DEBUG
        try await Task.sleep(for: .seconds(2))
        return mockClassificationResult()
        #else
        let data = try await callClaude(brainDump: brainDump, context: context)
        do {
            return try ThoughtClassificationService.parse(data: data)
        } catch {
            throw PlanningError.invalidResponse
        }
        #endif
    }

    /// Decomposes a large task into concrete, Pomodoro-sized steps (ordered).
    func breakdownTask(title: String, context: PlanningContext) async throws -> [ProposedTask] {
        isPlanning = true
        defer { isPlanning = false }

        #if DEBUG
        try await Task.sleep(for: .seconds(1.5))
        return mockBreakdown(for: title)
        #else
        let data = try await callClaude(
            brainDump: title,
            context: context,
            systemPrompt: PlanningPromptBuilder.breakdownPrompt(taskTitle: title, context: context)
        )
        do {
            return try ThoughtClassificationService.parse(data: data).tasks
        } catch {
            throw PlanningError.invalidResponse
        }
        #endif
    }

    /// Returns the next Unblock Mode question given the thread so far ("Q: ..." / "A: ..." lines),
    /// or `PlanningPromptBuilder.unblockDoneMarker` when the session is complete.
    func unblockQuestion(thread: [String], context: PlanningContext) async throws -> String {
        #if DEBUG
        try await Task.sleep(for: .seconds(1))
        let answers = thread.filter { $0.hasPrefix("A:") }.count
        let questions = [
            "Is there anything you've been putting off?",
            "What's one thing nagging at you right now?",
            "What would make today feel like a win?",
            "Anything you're worried about but haven't said out loud?"
        ]
        return answers < questions.count ? questions[answers] : PlanningPromptBuilder.unblockDoneMarker
        #else
        let data = try await callClaude(
            brainDump: thread.joined(separator: "\n"),
            context: context,
            systemPrompt: PlanningPromptBuilder.unblockPrompt(thread: thread, context: context)
        )
        if let decoded = try? JSONDecoder().decode(UnblockResponse.self, from: data) {
            return decoded.question.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            throw PlanningError.invalidResponse
        }
        // Reject raw JSON (e.g. an unexpected proxy payload), but allow a bare done marker.
        let isDone = text.range(of: PlanningPromptBuilder.unblockDoneMarker, options: .caseInsensitive) != nil
        if !isDone, text.hasPrefix("{") || text.hasPrefix("[") { throw PlanningError.invalidResponse }
        return text
        #endif
    }

    // MARK: - Network (Release)

    private func performTranscription(audioFileURL: URL) async throws -> String {
        guard let url = URL(string: "\(proxyBaseURL)/transcribe") else {
            throw PlanningError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let boundary = UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.m4a\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/m4a\r\n\r\n".data(using: .utf8)!)
        body.append(try Data(contentsOf: audioFileURL))
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            try validateHTTPResponse(response)
            let decoded = try JSONDecoder().decode(TranscriptResponse.self, from: data)
            return decoded.text
        } catch let error as PlanningError {
            throw error
        } catch {
            throw PlanningError.networkError(error)
        }
    }

    /// Sends the brain dump plus the classification system prompt to the proxy and returns the raw response body.
    private func callClaude(brainDump: String, context: PlanningContext, systemPrompt: String? = nil) async throws -> Data {
        guard let url = URL(string: "\(proxyBaseURL)/plan") else {
            throw PlanningError.invalidResponse
        }

        let requestBody = PlanRequestBody(
            brainDump: brainDump,
            existingTaskCount: context.existingTaskCount,
            timeOfDay: context.timeOfDay,
            systemPrompt: systemPrompt ?? PlanningPromptBuilder.systemPrompt(context: context)
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(requestBody)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            try validateHTTPResponse(response)
            return data
        } catch let error as PlanningError {
            throw error
        } catch {
            throw PlanningError.networkError(error)
        }
    }

    private func validateHTTPResponse(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw PlanningError.invalidResponse }
        switch http.statusCode {
        case 200...299: break
        case 401, 403: throw PlanningError.notAuthorized
        case 429: throw PlanningError.rateLimited
        default: throw PlanningError.invalidResponse
        }
    }

    // MARK: - Debug Mock

    private func mockClassificationResult() -> ClassificationResult {
        let plan = mockPlanResult()
        return ClassificationResult(
            tasks: plan.tasks,
            journalEntries: [
                ClassifiedThought(id: UUID(), text: "I'm worried I won't be ready for Tuesday's meeting", type: .worry, metadata: nil),
                ClassifiedThought(id: UUID(), text: "Maybe record a short walkthrough video for the team", type: .idea, metadata: nil)
            ],
            acknowledged: plan.acknowledged,
            deferredCount: plan.deferredCount
        )
    }

    private func mockBreakdown(for title: String) -> [ProposedTask] {
        [
            ProposedTask(id: UUID(), title: "Open a blank note and list everything \"\(title)\" involves", estimatedMinutes: 15, category: .warmup, rationale: "Getting it out of your head makes the whole thing smaller."),
            ProposedTask(id: UUID(), title: "Circle the three items that matter most and put them in order", estimatedMinutes: 15, category: .admin, rationale: "A short ranked list removes the decision of where to start."),
            ProposedTask(id: UUID(), title: "Draft the first deliverable for item one, rough is fine", estimatedMinutes: 25, category: .deepWork, rationale: "Momentum from the first two steps carries you into the real work."),
            ProposedTask(id: UUID(), title: "Share the draft with one person for feedback", estimatedMinutes: 10, category: .admin, rationale: "A small external check keeps you moving."),
            ProposedTask(id: UUID(), title: "Revise the draft using their feedback", estimatedMinutes: 25, category: .creative, rationale: "Refining comes easier once something exists.")
        ]
    }

    private func mockPlanResult() -> PlanResult {
        PlanResult(
            tasks: [
                ProposedTask(
                    id: UUID(),
                    title: "Pay the electric bill online (5 min)",
                    estimatedMinutes: 10,
                    category: .warmup,
                    rationale: "A quick, concrete win to warm up your focus engine before tackling harder tasks."
                ),
                ProposedTask(
                    id: UUID(),
                    title: "Reply to Sarah's email: confirm you've received the contract and will review by Thursday",
                    estimatedMinutes: 20,
                    category: .admin,
                    rationale: "Clearing communication tasks early prevents them from nagging your working memory all day."
                ),
                ProposedTask(
                    id: UUID(),
                    title: "Open the deck and write the agenda slide and three key points for the Tuesday meeting",
                    estimatedMinutes: 50,
                    category: .deepWork,
                    rationale: "This is your most cognitively demanding task — scheduling it mid-morning hits your peak focus window."
                )
            ],
            deferredCount: 1,
            acknowledged: "Q3 numbers review is deferred — that can happen right before the call when the data is freshest."
        )
    }
}

// MARK: - Decodable helpers (private)

private struct TranscriptResponse: Decodable {
    let text: String
}

private struct UnblockResponse: Decodable {
    let question: String
}

private struct PlanRequestBody: Encodable {
    let brainDump: String
    let existingTaskCount: Int
    let timeOfDay: String
    let systemPrompt: String
}

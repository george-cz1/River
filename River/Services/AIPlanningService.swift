import Foundation

// MARK: - Data Models

struct PlanningContext {
    let existingTaskCount: Int
    let clock: RiverTime
    var timeOfDay: String { clock.period.rawValue }
    var greeting: String { clock.period == .night ? "Hello" : "Good " + timeOfDay }

    static func current(openTaskCount: Int, date: Date = Date()) -> PlanningContext {
        PlanningContext(existingTaskCount: openTaskCount, clock: RiverTime(date))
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
        case tooLarge
        case rateLimited
        case notAuthorized

        var errorDescription: String? {
            switch self {
            case .networkError: return "Check your connection and try again."
            case .invalidResponse: return "Something went wrong on our end. Try again."
            case .tooLarge: return "This is too long. Try a shorter thought."
            case .rateLimited: return "AI limit reached. Try again later."
            case .notAuthorized: return "Check your AI access code in Settings."
            }
        }
    }

    private(set) var isTranscribing = false
    private(set) var isPlanning = false
    private(set) var lastError: PlanningError?

    private let proxyBaseURL = "https://river-proxy.river-proxy.workers.dev"

    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 120
        session = URLSession(configuration: configuration)
    }

    private func authorize(_ request: inout URLRequest) throws {
        guard let code = RiverAccess.read() else { throw PlanningError.notAuthorized }
        request.setValue("Bearer " + code, forHTTPHeaderField: "Authorization")
    }

    func verifyAccess(_ code: String) async throws {
        guard let url = URL(string: proxyBaseURL + "/access") else { throw PlanningError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer " + code, forHTTPHeaderField: "Authorization")
        let (_, response) = try await session.data(for: request)
        try validateHTTPResponse(response)
        guard (response as? HTTPURLResponse)?.statusCode == 204 else { throw PlanningError.invalidResponse }
    }

    // MARK: - Public API

    func transcribe(audioFileURL: URL) async throws -> String {
        isTranscribing = true
        defer { isTranscribing = false }

        return try await performTranscription(audioFileURL: audioFileURL)
    }

    func plan(brainDump: String, context: PlanningContext) async throws -> PlanResult {
        isPlanning = true
        defer { isPlanning = false }

        let result = try await classifyDump(brainDump: brainDump, context: context)
        return PlanResult(tasks: result.tasks, deferredCount: result.deferredCount, acknowledged: result.acknowledged)
    }

    func classifyDump(brainDump: String, context: PlanningContext, learning: Bool = false) async throws -> ClassificationResult {
        isPlanning = true
        defer { isPlanning = false }

        let prompt = learning ? PlanningPromptBuilder.systemPrompt(context: context) + ConversationMemory.capturePrompt : nil
        let data = try await callClaude(brainDump: brainDump, context: context, systemPrompt: prompt)
        do {
            return try ThoughtClassificationService.parse(data: data, source: brainDump)
        } catch {
            throw PlanningError.invalidResponse
        }
    }

    /// Decomposes a large task into concrete, Pomodoro-sized steps (ordered).
    func breakdownTask(title: String, context: PlanningContext) async throws -> [ProposedTask] {
        isPlanning = true
        defer { isPlanning = false }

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
    }

    /// Returns the next Unblock Mode question given the thread so far ("Q: ..." / "A: ..." lines),
    /// or `PlanningPromptBuilder.unblockDoneMarker` when the session is complete.
    func unblockQuestion(thread: [String], context: PlanningContext) async throws -> String {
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
        let isDone = text.range(of: PlanningPromptBuilder.unblockDoneMarker, options: .caseInsensitive) != nil
        if !isDone, text.hasPrefix("{") || text.hasPrefix("[") { throw PlanningError.invalidResponse }
        return text
    }

    // MARK: - Network (Release)

    // Read and assemble longer recordings off the main actor so the wave and
    // composer stay responsive while the upload is prepared.
    private nonisolated static func audioBody(_ audioFileURL: URL, boundary: String) async throws -> Data {
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.m4a\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/m4a\r\n\r\n".data(using: .utf8)!)
        body.append(try Data(contentsOf: audioFileURL, options: .mappedIfSafe))
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        return body
    }

    private func performTranscription(audioFileURL: URL) async throws -> String {
        guard let url = URL(string: "\(proxyBaseURL)/transcribe") else {
            throw PlanningError.invalidResponse
        }

        var request = URLRequest(url: url)
        try authorize(&request)
        request.httpMethod = "POST"

        let boundary = UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        request.httpBody = try await Self.audioBody(audioFileURL, boundary: boundary)

        do {
            #if DEBUG && os(iOS)
            let timing = ConversationHistory.current.map { VoiceTransferTiming(trace: $0) }
            let (data, response) = try await session.data(for: request, delegate: timing)
            #else
            let (data, response) = try await session.data(for: request)
            #endif
            try validateHTTPResponse(response)
            guard let decoded = try? JSONDecoder().decode(TranscriptResponse.self, from: data),
                  let transcript = [decoded.transcript, decoded.text]
                    .compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) })
                    .first(where: { !$0.isEmpty }) else {
                throw PlanningError.invalidResponse
            }
            #if DEBUG && os(iOS)
            ConversationHistory.shared.update(ConversationHistory.current) {
                $0.transcriptionModel = decoded.model
                $0.estimatedAudioMicros = decoded.estimatedAudioMicros
                $0.providerAudioSeconds = decoded.audioSeconds
            }
            #endif
            return transcript
        } catch let error as PlanningError {
            throw error
        } catch {
            throw PlanningError.networkError(error)
        }
    }

    #if os(iOS)
    // Keep the shortlist out of conversation traces and bound the optional extra round trip.
    func requestContextJSON(prompt: String, input: String, timeout: TimeInterval = 7) async throws -> Data {
        guard let url = URL(string: "\(proxyBaseURL)/plan") else { throw PlanningError.invalidResponse }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        try authorize(&request)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["systemPrompt": prompt, "brainDump": input])
        let (data, response) = try await session.data(for: request)
        try validateHTTPResponse(response)
        return data
    }
    #endif

    /// Sends the brain dump plus the classification system prompt to the proxy and returns the raw response body.
    func callClaudeRaw(brainDump: String, context: PlanningContext, systemPrompt: String) async throws -> Data {
        return try await callClaude(brainDump: brainDump, context: context, systemPrompt: systemPrompt)
    }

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
        try authorize(&request)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(requestBody)

        #if DEBUG && os(iOS)
        let trace = ConversationHistory.current
        ConversationHistory.shared.update(trace) {
            // Only the model messages. Never log URLRequest, headers or credentials.
            $0.request = "System\n" + requestBody.systemPrompt + "\n\nUser\n" + requestBody.brainDump
        }
        let began = Date()
        defer {
            ConversationHistory.shared.update(trace) { $0.requestSeconds = Date().timeIntervalSince(began) }
        }
        #endif
        do {
            let (data, response) = try await session.data(for: request)
            #if DEBUG && os(iOS)
            ConversationHistory.shared.update(trace) { $0.httpStatus = (response as? HTTPURLResponse)?.statusCode }
            #endif
            try validateHTTPResponse(response)
            #if DEBUG && os(iOS)
            ConversationHistory.shared.update(trace) { $0.response = String(decoding: data, as: UTF8.self) }
            #endif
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
        case 413: throw PlanningError.tooLarge
        case 429: throw PlanningError.rateLimited
        default: throw PlanningError.invalidResponse
        }
    }

}

// MARK: - Decodable helpers (private)

private struct TranscriptResponse: Decodable {
    #if DEBUG && os(iOS)
    let model: String?
    let estimatedAudioMicros: Int?
    let audioSeconds: Double?
    #endif
    let transcript: String?
    let text: String?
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

// Run only with the dedicated synthetic evaluation account. Never read phone credentials.
import Foundation

@main enum ConversationEval {
    static func main() async {
        do { try await evaluate() }
        catch { print("Evaluation failed:", error.localizedDescription); exit(1) }
    }

    static func evaluate() async throws {
        let replay = CommandLine.arguments.contains("--replay")
        let directory = CommandLine.arguments.dropFirst().first(where: { !$0.hasPrefix("--") }).map { URL(fileURLWithPath: $0) }
        guard replay || CommandLine.arguments.contains("--live") else { throw URLError(.badURL) }
        var recent: [StreamDialogue.Exchange] = []
        var intro: Introduction? = Introduction(prompt: Introduction.directions[0].1)
        let cases: [(String, StreamDialogue.Mode)] = [
            ("Yesterday I rehearsed piano all morning and did design work after lunch.", .talk),
            ("I’m experimenting with keeping mornings for music and afternoons for client work. It’s only been a week.", .talk),
            ("I'm designing a museum exhibit and writing a small album. I lose track of client deadlines.", .talk),
            ("Let's wrap this up.", .talk),
            ("I'm torn between teaching a workshop and publishing a guide. Can we think it through?", .talk),
            ("What if neither of those is the right way to teach this?", .talk),
            ("I promised Jo the outline by Friday at noon. How should I frame it?", .save),
            ("और कोई तरीका है?", .talk),
            ("I feel so scattered today. I just needed to say that.", .save),
            ("Can we put together a plan for my day?", .plan)
        ]
        var mismatches = [Int]()
        for (i, pair) in cases.enumerated() {
            if i < 4 && intro == nil { continue }
            if i == 4 { recent = []; intro = nil }
            let message = pair.0
            let input = StreamDialogue.assemble(message, recent: recent, introduction: intro)
            let turn = try StreamDialogue.request(input)
            let data: Data
            let file = directory?.appendingPathComponent("\(i).json")
            if replay {
                guard let file else { throw URLError(.badURL) }
                data = try Data(contentsOf: file)
            } else {
                let home = FileManager.default.homeDirectoryForCurrentUser
                let key = try String(contentsOf: home.appendingPathComponent(".river-private/river-evaluation.txt"), encoding: .utf8)
                var request = URLRequest(url: URL(string: "https://river-proxy.river-proxy.workers.dev/plan")!)
                request.httpMethod = "POST"
                request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONEncoder().encode(["systemPrompt": turn.systemPrompt, "brainDump": turn.brainDump])
                let start = Date()
                let (raw, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                data = raw
                print(i, String(format: "%.1fs", Date().timeIntervalSince(start)))
                if let file { try data.write(to: file) }
            }
            guard let result = StreamDialogue.read(data, message: message, meeting: intro != nil),
                  result.mode == pair.1 else { mismatches.append(i); continue }
            var question = result.question
            if let current = intro {
                let next = current.following(result, message: message)
                question = next?.prompt
                if (i == 0 && question == nil) || ((i == 3 || question == nil) && next?.readyForReview != true) { mismatches.append(i) }
                intro = question == nil ? nil : next
            }
            if i == 6 && !String(decoding: data, as: UTF8.self).contains("Friday at noon") { mismatches.append(i) }
            recent.append(.init(person: message, river: [result.reply, question].compactMap { $0 }.joined(separator: " ")))
        }
        print("Unexpected results", mismatches)
        if !mismatches.isEmpty { exit(1) }
    }
}

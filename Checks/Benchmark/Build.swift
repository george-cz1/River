// Use River's real Stream encoder and decoder. Stand-ins only supply non-UI SwiftData dependencies.
import Foundation
enum ThoughtType: String { case task, reminder, idea, worry, reflection, gratitude, venting, decision }
struct ProposedTask { var title: String; var estimatedMinutes: Int; var category: ThoughtType; var rationale: String; var isMultiStep: Bool; var timingPhrase: String? }
@main struct Build {
    struct Scene: Decodable {
        let id, message, zone, profile: String
        let recent: [StreamDialogue.Exchange]
        let memories: [[String:String]]
        let opening: String?
    }
    static func main() throws {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        if CommandLine.arguments.contains("--read") {
            let rows = try JSONDecoder().decode([[String:String]].self, from:input)
            let results = rows.map { row -> String in
                let data = Data(row["raw"]!.utf8)
                guard let answer = StreamDialogue.read(data, message:row["message"]!, meeting:false) else { return "rejected" }
                return answer.mode.rawValue
            }
            FileHandle.standardOutput.write(try JSONEncoder().encode(results))
            return
        }
        // Preserve the exact prompt used for the archived comparison.
        let prompt = StreamDialogue.streamBase + ConversationMemory.capturePrompt + StreamMemory.instructions
        let scenes = try JSONDecoder().decode([Scene].self,from:input)
        let requests = try scenes.map { scene -> [String:String] in
            let zone = TimeZone(identifier:scene.zone)!
            var calendar = Calendar(identifier:.gregorian)
            calendar.timeZone = zone
            let now = RiverTime(calendar.date(from:DateComponents(year:2026,month:12,day:15,hour:9))!,zone:zone)
            let body = try StreamDialogue.input(scene.message, recent:scene.recent, introduction:nil, profile:scene.profile,
                memories:scene.memories, opening:scene.opening, clock:now, captured:now)
            let object = try JSONSerialization.jsonObject(with: Data(body.utf8))
            let stable = try JSONSerialization.data(withJSONObject:object,options:[.sortedKeys,.withoutEscapingSlashes])
            return ["id":scene.id,"systemPrompt":prompt,"brainDump":String(decoding:stable,as:UTF8.self)]
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(requests))
    }
}

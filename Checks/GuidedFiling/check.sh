#!/bin/bash
# Run from any directory. Optional POLICY points to a reviewed, temporary StreamPolicy.swift.
set -eu
cd "$(dirname "$0")/../.."
dir=$(mktemp -d)
trap 'rm -f "$dir/Parts.swift" "$dir/check"; rmdir "$dir"' EXIT
# Compile the actual mapping, review predicates and note row without the iOS app shell.
# Fail if the source boundaries change. Excludes queue, reminders, learning and project linking.
python3 - "$dir/Parts.swift" <<'PY'
from pathlib import Path
import sys
def part(path, start, end):
    s = Path("River/"+path+".swift").read_text()
    i = s.index(start)
    return s[i:s.index(end, i)]
def save(start, end):
    return part("Views/StreamView", start, end)
def review(start, end):
    return part("Views/Stream/ConfirmationView", start, end)
Path(sys.argv[1]).write_text("""
import SwiftUI
import SwiftData
""" + part("Services/AIPlanningService","enum TaskCategory","struct PlanResult") +
part("Shared/ThoughtType","enum ThoughtType","    var color") +
part("Shared/ThoughtType","    var sfSymbol","\n}") + "\n}" + """
@MainActor func persist(_ result: ClassificationResult, id: UUID, context: ModelContext) throws {
    var order = 1
""" + save("        var tasks: [FocusTask] = []\n        var notes:", "        if voice && !approved") + """
    for task in tasks {
        task.streamCaptureID = id
        context.insert(task)
    }
    for note in notes {
""" + save("            note.streamCaptureID = id\n            note.parentThoughtID", "        if let stamp, !projectEvidence").replace("note.parentThoughtID = stamp?.parentThoughtID","note.parentThoughtID = nil") + """
}
@MainActor func reviewRows(_ ids: [UUID?], in db: ModelContext) throws -> ([FocusTask], [JournalEntry]) {
    let tasks = try db.fetch(FetchDescriptor(predicate:
""" + review("#Predicate<FocusTask> { ids.contains($0.streamCaptureID)", ",") + """
    ))
    let notes = try db.fetch(FetchDescriptor(predicate:
""" + review("#Predicate<JournalEntry> { ids.contains($0.streamCaptureID)", ",") + """
    ))
    return (tasks, notes)
}
@MainActor func noteRow(_ note: JournalEntry) -> some View {
""" + review("                VStack(alignment: .leading, spacing: 4) {\n                    Text(note.resolvedType.displayName)", "            }\n        }\n        let turns") + """
}
""")
PY
swiftc -swift-version 6 River/Models/{DailyRhythm,ConversationMemory,FocusTask,JournalEntry,ReminderSuggestion}.swift \
  "${POLICY:-River/Models/StreamPolicy.swift}" River/Services/{StreamMemory,ThoughtClassificationService}.swift \
  "$dir/Parts.swift" Checks/GuidedFiling/Check.swift -o "$dir/check"
"$dir/check" "$@"

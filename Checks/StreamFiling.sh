#!/bin/bash
# Offline only. Compile the production SwiftData models without the iOS app shell.
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -f "$dir/main.swift" "$dir/Types.swift" "$dir/check"; rmdir "$dir"' EXIT
{
    echo 'import Foundation'
    sed -n '/^enum ThoughtType:/,/^    case task,/p' River/Shared/ThoughtType.swift
    sed -n '/^    init?(fromAILabel/,$p' River/Shared/ThoughtType.swift
    sed -n '/^enum TaskCategory:/,/^}/p' River/Services/AIPlanningService.swift
} > "$dir/Types.swift"
# Run the standalone scorer's self-tests and the persistence replay in the same process.
cp Checks/FilingScenarioChecks.swift "$dir/main.swift"
echo 'try FilingReplay.run()' >> "$dir/main.swift"
swiftc -swift-version 6 River/Models/{FocusTask,JournalEntry,DailyRhythm,ConversationMemory,ReminderSuggestion,Project,StreamFiling,StreamPolicy}.swift \
    River/Services/{StreamMemory,ThoughtClassificationService}.swift "$dir/Types.swift" Checks/StreamFilingChecks.swift Checks/FilingReplay.swift "$dir/main.swift" -o "$dir/check"
"$dir/check"

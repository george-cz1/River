#!/bin/bash
# Offline only. Compile the production SwiftData models without the iOS app shell.
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -f "$dir/scenarios" "$dir/Types.swift" "$dir/check"; rmdir "$dir"' EXIT
{
    echo 'import Foundation'
    sed -n '/^enum ThoughtType:/,/^    case task,/p' River/Shared/ThoughtType.swift
    sed -n '/^    init?(fromAILabel/,$p' River/Shared/ThoughtType.swift
    sed -n '/^enum TaskCategory:/,/^}/p' River/Services/AIPlanningService.swift
} > "$dir/Types.swift"
swiftc -swift-version 6 River/Models/{FocusTask,JournalEntry,DailyRhythm,ConversationMemory,ReminderSuggestion,Project,StreamFiling,StreamPolicy}.swift \
    River/Services/{StreamMemory,ThoughtClassificationService}.swift "$dir/Types.swift" Checks/StreamFilingChecks.swift -o "$dir/check"
"$dir/check"
swiftc -swift-version 6 Checks/FilingScenarioChecks.swift -o "$dir/scenarios"
"$dir/scenarios"

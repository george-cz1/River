#!/bin/bash
# Offline only. Compile the production SwiftData models without the iOS app shell.
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -f "$dir/Types.swift" "$dir/check"; rmdir "$dir"' EXIT
{
    echo 'import Foundation'
    sed -n '/^enum ThoughtType:/,/^    case task,/p' River/Shared/ThoughtType.swift
    echo '}'
    sed -n '/^enum TaskCategory:/,/^}/p' River/Services/AIPlanningService.swift
    sed -n '/^struct ProposedTask:/,/^}/p' River/Services/ThoughtClassificationService.swift
} > "$dir/Types.swift"
swiftc -swift-version 6 River/Models/{FocusTask,JournalEntry,DailyRhythm,ConversationMemory,ReminderSuggestion,Project,StreamFiling}.swift \
    "$dir/Types.swift" Checks/StreamFilingChecks.swift -o "$dir/check"
"$dir/check"

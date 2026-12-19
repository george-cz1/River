#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
dir=$(mktemp -d)
models=River/Models
compile() {
    swiftc -module-name River "$@" "$models"/DailyRhythm.swift "$models"/StreamPolicy.swift "$models"/ConversationMemory.swift "$models"/ReminderSuggestion.swift River/Services/StreamMemory.swift Checks/Thoughts/Check.swift -o "$dir/check"
}
if [ -n "${1:-}" ]; then
    compile -D OLD "$1/JournalEntry.swift" "$1/FocusTask.swift"
    "$dir/check" "$dir/store"
else
    compile -D OLD "$models/JournalEntry.swift" "$models/FocusTask.swift"
    "$dir/check" "$dir/store"
fi
compile "$models/JournalEntry.swift" "$models/FocusTask.swift" River/Services/ThoughtIndex.swift River/Services/PlanningRitualService.swift
"$dir/check" "$dir/store"
"$dir/check" "$dir/store" reopen

#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
swiftc River/Models/DailyRhythm.swift River/Models/StreamPolicy.swift River/Models/ConversationMemory.swift River/Models/JournalEntry.swift River/Models/FocusTask.swift River/Models/ReminderSuggestion.swift River/Services/StreamMemory.swift Checks/Benchmark/Build.swift -o "${TMPDIR:-/tmp}/river-benchmark"

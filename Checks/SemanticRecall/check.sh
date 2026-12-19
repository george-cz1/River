#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
swiftc -swift-version 6 -D DEBUG River/Models/DailyRhythm.swift River/Models/StreamPolicy.swift \
  River/Services/StreamMemory.swift River/Services/SemanticRecall.swift River/Services/SubjectRecall.swift River/Services/MemoryDigest.swift River/Services/RecallReview.swift Checks/SemanticRecall/AutomaticChecks.swift Checks/SemanticRecall/ReviewChecks.swift Checks/SemanticRecall/DigestChecks.swift Checks/SemanticRecall/Run.swift -o "$tmp/check"
"$tmp/check" Checks/SemanticRecall/cases.json "$@"

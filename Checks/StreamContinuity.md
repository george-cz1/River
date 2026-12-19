# Stream continuity

## Offline checks

Run from the redesigned app checkout with Swift 6. These use fictional data.

```sh
swiftc -swift-version 6 River/Models/{DailyRhythm,StreamPolicy}.swift River/Services/StreamMemory.swift Checks/OpeningChecks.swift -o /tmp/river-opening && /tmp/river-opening
swiftc -swift-version 6 River/Models/{DailyRhythm,StreamPolicy}.swift River/Services/{StreamMemory,SemanticRecall,SubjectRecall,MemoryDigest,RecallReview}.swift docs/product/27-opening-probe.swift -o /tmp/river-probe && /tmp/river-probe
```

The probe checks the serialized currentQuestion field. The model's response quality needs a separate evaluation.

## Interruption tests

Use a disposable simulator profile with personalization enabled. Keep conversation logging off to verify recovery has no dependency on it.

1. Begin Get to Know Me. Submit the first answer and terminate the process while the response is outstanding. Relaunch. Expect one follow-up to that answer. Check for duplicate imports and repeated prompts.
2. Type a partial second answer. Terminate, relaunch and verify both the prompt and the draft. Submit it. Continue to the summary. Relaunch at review and verify the same summary. Exercise Back and Add more about me.
3. Start a recording while adding more. Background River, terminate and relaunch. The microphone must stay off. Verify Send and Discard independently. Sending must revise the same draft. Discarding must remove the file and preserve the question.
4. Approve the profile. Terminate and relaunch. Expect ordinary Stream. Repeat with an explicitly closed introduction and check that it stays closed.
5. Get an ordinary conversational question. Relaunch and reply with a fragment. Verify the original question is in the next request, even without matching memory. Repeat with a clear change of subject and verify it is omitted.
6. While a request is outstanding, leave the conversation and start a new one. The old result must never replace the new foreground turn. Check that changing or disabling memory makes the old checkpoint unusable.
7. On hardware, interrupt a real recording with a call. Check the recording is playable, sending it once works, and declining it never sends audio. A simulator using synthetic audio cannot verify this.

## Scope

The protected StreamResume directory holds a single local interaction. Eligibility is checked on load. Ordinary prompts and drafts expire after 24 hours of inactivity, introductions after seven days. A submitted capture waiting for a result uses the existing PendingStream queue and its own import marker. The checkpoint points to its ID. A resumed question does not restore action buttons, authorize edits or replay prior actions. Day planning keeps its existing separate checkpoint.

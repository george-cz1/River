# River roadmap

[Project brief](river-handoff.md) · [Decisions](decisions.md)

**18 December 2026 · First conversation to Flow**

## Current walkthrough

- Claude updated [the guided conversation](../../River/Models/StreamPolicy.swift) to separate choices from promises, change direction after a blank and respect an early finish. The final wording also discourages repeating the user’s first-person statements and asking the same question twice.
- Codex updated [the review](../../River/Views/Stream/ConfirmationView.swift), [Stream](../../River/Views/StreamView.swift) and [tab navigation](../../River/ContentView.swift). After a mixed capture, review the task and Thought, check timing and reminders separately, then tap **See my week**. Return to Stream to keep talking or finish.
- [Flow](../../River/Views/FlowTabView.swift) shares the 14-day date strip with [Plan ahead](../../River/Views/PlanAheadView.swift). The strip shows the accepted schedule. A draft still needs approval. Check **Add available hours** with no free time configured, and **Still open** for work outside an accepted plan. Focus keeps the timer front and center.

## Evidence and limits

- The [offline check](../../Checks/GuidedFiling/check.sh) saved a mixed response, selected the matching records and rendered one note row. An unsupported quote still rejects the whole response.
- Eight fictional examples run once per version matched the expected counts and ending in 6, 7 and 8 cases respectively. Only the third version saved the final promise and ended the conversation on request. These short examples did not reproduce the missing Thoughts in the original voice session.
- A separate iPhone test with guided mode verified across 13 scripted text replies kept three tasks and three Thoughts, skipped the private reply and entered review. Discard the earlier run without guided mode. The final prompt edits and new screens were added later.
- The iPhone, Mac and Watch targets built without signing. A temporary iPhone simulator test used fictional saved records with and without an accepted schedule. It checked review → Flow → next week → Today → Stream. It did not run onboarding, transcription, purchases or alert delivery.

## Next checks

Try a natural spoken promise and idea through the new review on iPhone. Verify the deadline, work time and actual alert independently. Then check an accepted week after a new promise, changed hours and a missed slot. Record whether a replacement draft was needed. Longer goals and follow-up after unanswered reminders remain open.

## Already tested on the phone

The first conversation continued after several empty replies. The previous build recorded 18 Flow entries including steps, zero visible Thoughts and 11 memory excerpts. See [the evidence and its limits](river-handoff.md). A successful offline check alone cannot establish how a new conversation feels on device.

## Later questions

- How should River combine related memories and discard vague acknowledgements?
- Can River reduce response times and avoid bringing an unrelated project into a new subject?
- Once the first conversation works, how should everyday conversations and proactive follow-ups differ?

## When work changes hands

Update the affected row with owner, date, files, actual results and next step. Add decisions to the decision log. Keep private transcripts, secrets and raw device logs out of shared notes. If someone is still editing, coordinate before taking over. A paused Switchboard room does not stop work already in progress.

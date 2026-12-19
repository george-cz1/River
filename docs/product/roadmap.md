# River roadmap

[Project brief](river-handoff.md) · [Decisions](decisions.md)

## 20 December 2026 · Offline journey checks

Run `bash Checks/StreamFiling.sh` on a Mac. Codex’s [replay](../../Checks/StreamFilingChecks.swift) uses in-memory records, assembles Stream context, supplies a fictional decision, saves and reads back the result. One matching project gets the welcome-screen task. With two plausible matches the scripted answer leaves it independent. Matching open tasks contribute only words shared with the current message. An incomplete or contradictory filing leaves the capture intact without applying any proposed links.

The [scenario scorer](../../Checks/FilingScenarioChecks.swift) and [persistence replay](../../Checks/FilingReplay.swift) run together. On 20 December all 22 fictional cases passed with 30 items split across 14 practice and 8 held-out cases. Each runs five ways. A careful answer runs in the original order and with project handles and item order reversed. Three further variants leave everything loose, skip decisions or force a project. The replay opens a fresh context to check actual saved links against the scored answer. It checks that private worries and venting stay loose even when the scripted answer attempts to file them.

These 110 runs test storage and scoring with supplied project candidates and captured items. Only the separate welcome-screen pair tests retrieval. A valid project ID can still be the wrong choice. For a future approved evaluation, measure candidate retrieval and capture accuracy separately, align project names and item identities before scoring and report held-out outcomes separately. Resolve the guest preference case before live testing because the rules currently exclude information about people while that example expects the dinner project.

### Journey coverage

| Journey | Check | Status in this harness |
| --- | --- | --- |
| Organizing | Confirm relevant history, separate unrelated items, reject conflicting links and undo a correction | Offline replay and checks |
| First visit | Contrast repeated empty replies with short replies that add commitments | Proposed next |
| Planning | Contrast a single errand with a goal that needs a planning step | Planned |
| Schedule | Fit work around commitments and move it when availability changes | Planned |
| Reminders | Follow up on open work and cancel pending reminders when completed | Planned |
| Across visits | Capture Sunday dinner, remember a dietary preference, adapt the menu, schedule shopping, then stop reminders after shopping | Planned |

## 20 December 2026 · Automatic filing in Stream

Codex connected [Stream filing](../../River/Models/StreamFiling.swift) to ordinary personalized Stream captures. The app sends relevant project and goal references, validates each proposed group before changing links, and saves links with the capture. Stream shows the result with **Undo filing**. The Projects view also shows related standalone tasks and Thoughts. Guided first visits and captures without memory are outside this pass.

Run `bash Checks/StreamFiling.sh` for fictional in-memory checks. The temporary iPhone simulator used scripted replies and the pending conversation rules. It separated two projects from an unrelated errand, saved feedback without a task, and checked button undo, a spoken-style correction and undo as text. This verifies the app response to supplied decisions. It does not measure AI judgment or speech recognition.

Two fictional live rounds found missed links and feedback classified as venting. In the second round, the app identified a related project through an earlier task but supplied only its name. Both rounds predate the current evidence and coverage checks. Paid testing is paused.

## 19 December 2026 · Schedule, Tasks and Projects

Codex updated [Flow](../../River/Views/FlowTabView.swift). Schedule puts one planning action below the calendar. It changes from **Plan my week** to **Review plan** when free hours exist and **Adjust week** when following an accepted schedule. **Still open** opens Tasks filtered to unscheduled work. Tasks also shows all work, waiting tasks or completed tasks. The timer keeps the focus screen clear.

The isolated iPhone build passed. A temporary simulator walkthrough found an undated errand through Tasks and Still open. It verified all three planning button states, including a return to draft after adding hours. It also completed a scheduled project step and restored it in Tasks. These checks used fictional records and the prior storage model.

## Projects in Flow

Codex saved the [project model and upgrade checks](projects-storage.md) in 3141a41. The Projects list now separates saved projects from goals without a project. Use + to create a destination. Open a goal and choose **Move into a project**. The destination shows its goals and their open, scheduled and completed steps. **Undo move** restores the previous links. A move does not reschedule tasks or run the bulk upgrade.

The local upgrade and store checks passed, including a second upgrade after a goal moved. A signed iPhone build passed. In two fictional simulator runs, a goal moved into a project with an existing goal. One run started from an upgraded project and one from an unfiled goal. Both retained scheduled, unscheduled and completed steps and restored the original grouping on undo. The phone still has 6a00900. Automatic conversion stays off. Verify iCloud sync separately before rollout. Resuming a planning conversation remains open.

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

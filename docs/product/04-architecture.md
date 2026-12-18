# How River turns a thought into a plan

**Architecture proposal · 14 December 2026 · No runtime changes**

[Product direction](README.md) · [Behaviour and release scenarios](03-intelligence.md) · [Try the interactive example](walkthrough.html)

## First implementation checkpoint

The redesign now supports a subset of this proposal. Stream captures use a durable import marker and source IDs. A task can carry a timing phrase quoted from the capture. The Stream receipt offers inline reminder suggestions and time selection for open tasks. All open tasks can be selected in Flow for manual scheduling. The phone uses the system's pending requests as its local scheduling record. Removing an alert leaves the task intact.

The first implementation has no automatic scheduling, separate intent store, offline scheduling for unsorted captures or synced delivery receipts. It uses an optional timing field in the existing classifier response. The versioned contract and shared writer below are the target design. Do not advertise the full walkthrough as shipped.

## The decision

One task can answer three questions. **What did I say?** Follow its source. **What do I owe someone?** Read its commitment. **When will River interrupt me?** Check the device's scheduling receipt. These answers change independently.

Consider Arjun on Monday 14 December in Bengaluru. He tells River, “I promised Mira the proposal by Friday. A podcast could be fun. I'd like to run again.” He already protects 7–8 am on weekdays for the gym.

| When | What Arjun sees | What the system knows |
| --- | --- | --- |
| Monday, 11 am | “Saved on this device.” | Capture C1 is durable. Nothing has been scheduled. |
| After sorting | “When would you like to start Mira's proposal?” | Task T1 has a Friday deadline with no hour. The podcast and running wish are in Journal. |
| He chooses Wednesday at 9 am | “Reminder set for Wed 16 Dec, 9 am.” | His choice is outside the gym block. The iPhone has verified one pending request for T1. |
| He sends it Tuesday | “Done. Wednesday reminder removed.” | The task is complete and the iPhone has verified removal. The podcast and running wish are untouched. |
| At Sunday's review | “Would you like help making room for running?” | Only ask if Arjun brings it up or has permitted this intention in planning. Accepting help still leaves alerts and accountability off. |

The most important test is Tuesday. If River still interrupts him on Wednesday, the architecture has failed.

## Where decisions happen

```mermaid
flowchart TD
    Stream[Stream and planning answers] --> Capture[Local capture queue]
    Capture -->|Verified access only| Worker[River Worker]
    Worker -->|Transcription or typed proposals| Validate[Local validation and matching]
    Validate --> Write[Shared change handler]
    Manual[Manual edits, undo and completion] --> Write
    Write -->|One local save| Store[(SwiftData)]
    Store --> Context[Scoped planning context]
    Context -->|Selected excerpts only| Worker
    Store --> Plan[Local availability and ranking]
    Plan --> Views[Stream, Flow and Journal]
    Store --> Reconcile[Reminder reconciliation on iPhone]
    Reconcile --> OS[Device notifications]
    OS -->|Pending request check| Receipt[Local delivery receipt]
    Receipt --> Views
    OS -->|User action| Write
```

**AI interprets language.** It can propose an action, quote a timing phrase, identify a possible project or ask a question. It cannot grant consent, choose an arbitrary record to change or report that an alert was scheduled.

**The app owns the decisions.** The same local rules apply whether the user speaks, types, edits a task or responds to an alert. Views read saved state. The notification scheduler, planning screen and model each have limited authority.

**The backend controls paid access.** The private Worker verifies credentials, reserves quota and records usage. Keep the personal profile in the app's store. Use the existing private iCloud path where available and make local-only operation visible. A local save says nothing about another device's sync status.

## Record map

The names below describe responsibilities. Start with the first four rows. Add further records when a user-facing scenario needs them. Every new persistent record gets an app-issued stable ID. Use optional or defaulted fields compatible with the existing [RiverStore](../../River/Models/RiverStore.swift).

| Record | Owns | Relationships and lifetime |
| --- | --- | --- |
| Capture | ID, capture instant, original zone, input kind, revision, processing state | One source can produce many items. Pending content stays recoverable locally. After a successful save, remove temporary audio and working copies. Retain minimal provenance. |
| [FocusTask](../../River/Models/FocusTask.swift) | One actionable title, completion state, completion time, optional duration and source link | Flow owns the action. Attach optional commitment details here first. A commitment has an actor, supporting phrase and deadline precision. An ordinary task needs none of them. |
| [JournalEntry](../../River/Models/JournalEntry.swift) | The person's words, kind, optional planning question, planning permission and source link | Keep an idea separate from its later action. Promoting one creates a linked task once. A follow-up owed by someone else stays a note until the user chooses an action. |
| Reminder intent and device receipt | Intent stores target, agreed return time, zone rule, consent source and revision. Receipt stores device, request ID, verified revision, outcome and last check. | One active alert per target occurrence initially. Intent can sync. The receipt is device-local. A date label in Journal is never proof of scheduling. |
| Project and membership | A named outcome, status and confirmed links to tasks, notes or decisions | Many items can contribute to a project. Removing a link leaves its source intact. Archiving a project asks about open commitments. |
| Preference or intention | Value, scope, source references, stated or inferred origin, confirmation and review date | Long-lived only with permission. Suggestions expire. Forgetting a preference removes its influence without deleting the user's writing. |
| Routine or habit plan | Protected window or desired frequency, duration, flexible anchors, effective dates, pause status and independent permissions | A routine can reserve time without checklist items. A wish becomes a habit plan only after confirmation. |
| Occurrence | Plan ID, stable original slot, current slot and outcome | Move one occurrence without editing its series. Completion, explicit skip and unknown are distinct. An occurrence may have its own reminder. |

**A profile is a view over these records.** Build the answer to “What does River remember about me?” from current sources and permissions. Do not maintain a second prose biography that can disagree with a correction. A daily plan is likewise a view until the person accepts a change.

See the [memory architecture](05-memory.md#records-and-ownership) for proposed identity fields, source permissions, evidence links and the lifecycle of a correction.

## From language to a safe change

1. **Capture.** Assign the ID, device time and zone before any network request. Use a recoverable local queue for text or audio. Preserve the input on errors. After transcription, checkpoint text before removing audio. Offer manual saving and timing while offline.
2. **Interpret.** Extend the existing [prompt](../../River/Services/PlanningPromptBuilder.swift) and [decoder](../../River/Services/ThoughtClassificationService.swift) in a versioned response. Extract timing alongside the task in the same request. The current single-category format can otherwise separate a deadline from its action.
3. **Validate.** Check types, bounds, source evidence, owner, negation, conditional language and past completion. Interpret relative phrases from capture time. Keep date-only deadlines separate from exact instants. Reject unknown references and unsupported operations. Preserve an uncertain phrase for review without scheduling it.
4. **Match.** Reuse explicit source links. A follow-up such as “I sent it” may close the single task the user is viewing. If multiple proposals fit, ask which one. Similar titles only suggest a match. Model output alone never merges two clients' work.
5. **Commit.** One serialized writer checks the source revision, writes all accepted items and marks the import applied in one save. Use the capture ID and revision for replay detection. If the app crashes before file cleanup, resume cleanup without another inference. Preserve every deferred item for review even if Flow shows only five.
6. **Reconcile.** Only after the save succeeds, run local scheduling and refresh the views. If the model or the disk fails, never display a successful action receipt. A retry after an ambiguous network failure may incur another provider charge. Local replay protection alone cannot guarantee exactly-once billing.

### Example classification contract

This proposed response uses temporary references valid within one result. The client supplies source identity and validates references against that source. No persistent IDs, notification commands or user permissions come from the model.

```json
{
  "version": 2,
  "items": [
    {
      "ref": "a",
      "kind": "task",
      "title": "Send Mira the proposal",
      "evidence": "I promised Mira the proposal by Friday",
      "actor": "self",
      "deadlinePhrase": "by Friday",
      "alertPhrase": null
    },
    { "ref": "b", "kind": "idea", "evidence": "A podcast could be fun" },
    { "ref": "c", "kind": "intention", "evidence": "I'd like to run again" }
  ]
}
```

For this fixture, Friday is 18 December 2026 in Asia/Kolkata. No hour or start time was specified. Ask about preparation first. If Arjun leaves, T1 remains open with no alert. A legacy response can still produce a task or note. Never upgrade old reminder metadata to a scheduled alert on migration.

## One change path across the app

Introduce a shared Swift service with explicit operations such as apply capture, change timing, complete, reopen, forget and undo. Give each operation an expected revision and source. Pass immutable values across asynchronous boundaries. Re-fetch current records before writing. Keep iOS notification work behind a platform interface.

| Current path | First integration change |
| --- | --- |
| [Stream capture and undo](../../River/Views/StreamView.swift) | Replace the first saved item's ID as the import marker with a durable capture record. Undo removes only untouched outputs, withdraws related alerts and preserves the original as one reflection. Ask before discarding later edits. |
| [Planning](../../River/Views/Stream/PlanningView.swift) and [unblocking](../../River/Views/Stream/UnblockView.swift) | Use the same validated proposals and matching rules. Link short replies to their questions and targets. Do not reinsert a task on a later turn. |
| [Journal promotion](../../River/Models/JournalEntry.swift) and [task breakdown](../../River/Views/Stream/TaskBreakdownSheet.swift) | Retain the source link. Completing a parent does not silently transfer its deadline or alert to each child. |
| [Flow](../../River/Views/FlowTabView.swift), [task list](../../River/Views/TaskListView.swift) and [Mac](../../RiverMac/Views/MacTaskListView.swift) | Route completion, deletion and restoration through the writer. [DeletedTask](../../River/Models/DeletedTask.swift) currently creates a fresh ID. Preserve original identity separately. Restoring work never revives an obsolete alert automatically. |

When someone manually schedules an unsorted capture offline, the original capture owns that alert. On reconnection, offer to link the existing intent to the relevant task. Keep the same notification ID, verify the updated destination and never infer a second alert. If the person declines, preserve the original alert until they turn it off.

## When to interrupt

Use the [behaviour rules](03-intelligence.md#choose-the-least-disruptive-useful-response) to decide whether to stay quiet, resurface in the app, ask, or schedule. Keep the repeating [planning ritual](../../River/Services/PlanningNotificationService.swift) separate. One designated iPhone schedules the first release.

| Desired state | Device action | Receipt the UI may show |
| --- | --- | --- |
| No permission, missing time or unresolved conflict | Do not create an alert. Offer one concrete decision. | Saved, no alert set. |
| Active, authorized and future | Persist the intent. Add or replace by stable target ID. Verify identifier, revision and trigger. | Scheduled only after a match. |
| Changed during scheduling | Serialize work per target. After each await, compare revisions. Reconcile the latest intent again if stale. | Change pending until verified. |
| Completed, cancelled, paused or deleted | Retain a cancellation record until pending and delivered alerts are removed and checked. Ignore stale notification actions. | Work can be done while removal is still pending. |
| Trigger elapsed | Distinguish elapsed time from a tap or a confirmed outcome. | Ask at a relevant review if still useful. |

Reconcile on launch, foreground, observed sync changes, relevant edits and permission or zone changes. A disconnected Mac cannot guarantee immediate cancellation on the phone. Show “Waiting for iPhone” until confirmed. Never claim a remote cancellation succeeded from a local edit. Until acknowledgements exist, direct reminder edits to the iPhone.

## How River chooses the next step

Start from the [current planning context](../../River/Services/PlanningRitualService.swift). Apply exclusions, expiry, completion and consent before ranking. Resolve the user's selected task and latest answer first, then time-sensitive commitments, related project decisions and confirmed preferences. Bound both item count and total input size. Keep the active answer intact. Drop lower-priority background first.

1. Subtract confirmed busy windows from availability the person actually gave. Unknown time stays unknown.
2. Protect fixed commitments. For flexible work, consider deadline, available uninterrupted time and the user's explicit priority. Ask about a conflict instead of silently moving something.
3. Offer one feasible start. With 20 minutes before a call and a 60-minute proposal, offer a short outline. Keep the original task open.
4. For three weekly runs, use confirmed outcomes and existing future slots. Unknown past outcomes warrant clarification before adding catch-up work. Moving Wednesday to Thursday keeps one identity and revises only its alert.
5. Use AI for a targeted question when the answer changes the plan. Local checks, weekly counts, recurrence, completion and alerts incur no inference. Keep routine permissions independent from accountability and reflection.

The [conversation contract](06-conversation.md#implementation-contract) adds local coverage, resumable decisions and proposed plan revisions. The size of a model request never defines the size of the user's review.

## Privacy, cost and recovery

- **Before entitlement.** Bundled fixtures only, including the clock and sample receipt. Keep demo records out of customer storage. The present beta code is separate from future verified subscription access.
- **After entitlement.** Send only the current input and permitted excerpts needed for the operation. Keep credentials in Keychain. No thoughts, source phrases, model responses or reminder titles in usage analytics. Keep missing provider costs visibly unpriced.
- **Forgetting.** Remove derived links and invalidate stale context when a source changes. Rebuild before the next request. If a previously shared source is excluded mid-conversation, invalidate the affected turn and discard late proposals. Explain that an already sent request cannot be recalled. Confirm what to do with separately accepted work.
- **Expiry or outage.** Existing reminders, changes, cancellation and access to saved data continue locally. Hold paid work until eligibility returns. Never turn a demo, a retry loop or a daily schedule into an unbounded source of charges.

## Delivery sequence and proof

| Increment | Proof required before moving on |
| --- | --- |
| 1. Trace one capture through the shared writer | Migrate a copy of an old store. Verify counts and IDs, legacy notes, pending files, replay after a crash, undo after an edit and a rejected stale result. Use optional fields or defaults. No alerts on upgrade. |
| 2. One reliable iPhone reminder | Run the [Mira scenarios](03-intelligence.md#release-scenarios) with a fake clock and on a physical device. Include permission loss, an offline restart, changed deadline, completion during scheduling and a failed cancellation. |
| 3. Context, projects and protected time | Test two clients with the same title, a forgotten preference, conflicting hours and a week away. Show why an item appeared. No excluded source enters the next request. |
| 4. Flexible habits and optional reflection | Run the [routine checks](03-intelligence.md#acceptance-checks-for-routines). Verify pause, one-off moves, unknown outcomes and separate consent. |
| 5. Paid release readiness | Independently verify entitlement, restore, cancellation, trial budget, usage reconciliation and zero pre-trial AI calls. Compare synthetic extraction fixtures on the actual deployed model with expected outcomes before prompt changes ship. |

The first implementation should stop at a reliable end-to-end commitment. Project clustering, automated pattern discovery, additional delivery devices and a habit dashboard are unnecessary for that test.

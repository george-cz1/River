# One conversation in Stream

**Product and engineering proposal · 15 December 2026 · Daily planning in testing on iOS**

[Product direction](README.md) · [Five conversation journeys](conversation-journeys.md) · [Memory](05-memory.md) · [Shared architecture](04-architecture.md)

**One question at a time. Every commitment accounted for.** Someone who asks “What do I do first?” should be able to leave after one useful suggestion. Someone who asks “Can we plan my whole day?” should be able to keep going until they have a plan they trust. Neither should need to find a different screen.

[Open the interactive Stream prototype](stream.html). Start with Arjun, interrupt a question with a typed idea, then return to the plan. Switch to Neha to test a 47-task review. These scripted branches illustrate the proposed interaction. The prototype also shows future planning features.

## What works in the iOS app

[Stream](../../River/Views/StreamView.swift) keeps the waveform and input in place through capture, sorting, receipts and planning. Tap **Plan my day**, or type or say “Plan my day”. While a question is open, River treats the next reply as an answer. Tap **New thought** to capture something unrelated, then **Resume planning** to return to the question and any unfinished reply. Stream saves a same-day checkpoint on this device. After a restart, choose **Resume planning**. Typed replies are saved after a brief pause. An interrupted voice recording is not part of this checkpoint.

The clock opens recent captures, including paused items you can retry. If you leave Stream during recording, River stops and holds the recording for you to send or discard.

[PlanningSession](../../River/Views/Stream/PlanningView.swift) saves answers in Journal and new commitments in Flow. The five-answer cutoff is gone. For an existing task list, River first asks how much free time you have. Tap a duration, say “30 minutes”, or answer in your own words. For an empty list it starts with a conversation. Review the draft to include or leave out tasks, then choose **Use this plan**. Leaving the conversation or discarding a draft does not undo tasks or answers already saved.

[The local planner](../../River/Services/DayPlan.swift) considers every included open task on this phone. It ranks the current selection and dates, uses duration estimates, and keeps tasks explicitly dated for another day out of its automatic proposal. A deadline like “by tomorrow” can warrant work today. A partial start keeps the full task open. Tasks without estimates require review. Acceptance checks the current list and changes the order shown in Flow for this day only. Reminders and task dates stay untouched.

[PlanningRitualService](../../River/Services/PlanningRitualService.swift) selects up to ten tasks for each model call, including relevant matches and a rotating portion of the remaining list. It sends up to four recent exchanges and permitted context. Time and priority phrases must occur in the latest answer. An ambiguous task reference cannot change the draft. [Planning checks](../../Checks/DayPlanChecks.swift) exercise local rules and recovery.

**Still open.** The first implementation uses a flexible time budget. It does not read a calendar, subtract routine windows, schedule overlapping appointments, synchronise draft plans across devices or complete a full interactive review of every pending item. Date and time zone changes retire the local plan. Draft changes are separate from actual reminders. The remaining sections describe the target experience.

## What stays on screen

Keep the white canvas, waveform, microphone, typing field and tabs in place. The space above the waveform carries the current thought. Use the existing typography and restrained colour. Leave room for silence.

| Moment | Above the waveform | What the person can do |
| --- | --- | --- |
| Opening | A relevant local cue, a small resume offer or empty space. Show at most one. | Speak or type immediately. Ignoring a cue does nothing. |
| Listening | Keep the outstanding question and its subject visible. | Stop, cancel or switch to typing without losing the draft. |
| Saving and sorting | Acknowledge the local save. Show progress or a paused state against that capture. | Continue talking. An older result cannot replace the live question. |
| Sorted | Show task titles with inline reminder controls and Journal excerpts. Show what still needs attention. | Act, ignore or continue. No compulsory Done step. |
| Planning | One question, its relevant constraint and an optional **See plan so far** action. | Answer, change a decision, skip, pause or introduce another thought. |
| Review | A readable draft grouped into fixed commitments, flexible work and items left open. **See everything considered** expands inline. | Accept, adjust one item, leave a partial plan or discard the draft. |
| Closing | A short confirmation, the first step and any unresolved risk. | Start work, undo an eligible change, start a new thought or leave. |

Earlier turns recede into a scrollable history for this conversation. Keep a visible route back to the current turn. On reopening, collapse the transcript by default. A long plan scrolls without hiding the input. Preserve VoiceOver focus on the active question, announce save status once, and support large text, reduced motion and a fully silent path. A reminder, task decision and question always name their subject.

## How far to go

Use the person's latest request to determine scope. If “help me with this” has two plausible targets, ask which one. Avoid a depth question when the request is clear.

| Request | Work River owes the person | Completion |
| --- | --- | --- |
| “Just tell me what to start.” | Check urgent conflicts and offer one feasible step with a reason. | Stop after the suggestion. Leave any longer draft resumable. |
| “Plan my day.” | Consider all eligible open commitments, real availability, routines, deadlines and capacity. Resolve consequential conflicts. | The person accepts the day or a clearly labelled partial plan. |
| “Go through everything pending.” | Cover each eligible open item individually or through an explicit group decision. | Every item has a reviewed outcome, including explicit decisions to leave things open. Unreviewed items mean the review is incomplete. |
| “I need to get this out of my head.” | Capture each part and distinguish action, note and uncertainty. | A truthful receipt is enough. If sorting is delayed, say so and preserve the input. |
| “I'm stuck on the brief.” | Stay with that task. Find the blocker or reduce the first step. | Offer an achievable start. Ask before changing the task. |
| “My afternoon just disappeared.” | Protect completed work, fixed time and unaffected choices. Reconcile the remainder. | Show the difference and get agreement before replacing the accepted plan. |
| “Let's wrap up today.” | Ask about outcomes that matter, preserve unknowns and offer carry-over. | Confirm what changed and what remains open. No automatic rollover. |
| “Help me plan the week.” | Consider deadlines, protected routines, capacity and projects across days. | Agree broad outcomes and trade-offs. Leave daily detail flexible. |
| “I just want to vent.” | Acknowledge without coaching, profiling or extracting tentative wishes into work. | Stop when the person wants to stop. Silence is a valid outcome. |

**Stopping is always allowed.** Pausing, declining, ending early and completing the objective are distinct. “That's enough” ends questioning. “That looks good” accepts only the draft the person just saw. Neither grants permission for notifications. When the user asks for a shorter answer, shorten the interaction immediately.

## How a day comes together

### 1. Establish coverage locally

Read every open Flow record in the current owner's permitted scope in stable batches. Record the starting revision and track changes during the session. Apply exclusions before ranking or making groups. Present the scope honestly, for example “Reviewing tasks included in planning.” Never reveal excluded titles, counts or timing through a summary. Allow people to inspect Flow separately.

Keep one row per stable task ID. A group references rows instead of copying them. Journal intentions, routine windows and external events inform planning separately. An idea never inflates the outstanding task count. Check for new, changed, completed and deleted records on resume and before acceptance.

| Day outcome | Meaning |
| --- | --- |
| Planned | A feasible block or a flexible window the person has agreed is available. |
| Already arranged | Existing placement respected. A reminder alone does not reserve work time. |
| Waiting | Blocked by a named dependency, with the next check explicit if one was agreed. |
| Left for later | Outside today's plan. Keep the underlying task, deadline and existing alerts unchanged. |
| Resolved | Completed or cancelled with adequate authority. A deleted item exits active scope and retains a minimal change record. |
| Undecided | A surfaced issue that remains open. Flag deadline risks. |
| Unreviewed | River has yet to consider the item. Never hide it in “later.” |

Each row also records **who decided** and **review status**. A local proposal can account for a task in a daily draft. Full review additionally requires a user decision, through individual or group acceptance, for every remaining item. A person can plan today without completing a full backlog review.

For a fixed snapshot the seven mutually exclusive counts must sum to the snapshot size. Record additions and removals separately when the snapshot changes. A completed day draft has zero unreviewed rows and no unresolved conflict that could invalidate the schedule. A partial draft must say exactly what remains. Never claim full coverage after a failed fetch, a partial sync or a model stop marker.

### 2. Find usable time

Start with the local date, time zone and remaining day. Use availability the person supplied and authorised sources only. Calendar integration is outside the first release. Ask “What's already taking up time today?” when the answer matters. If the person prefers a loose plan, accept windows such as “after lunch” without inventing exact hours.

Subtract the union of fixed commitments, travel, breaks and protected routines from confirmed availability. Treat overlapping busy intervals once. Leave room for transitions. Check durations, dependencies and deadlines against the remaining contiguous windows. Offer a smaller step when a whole task cannot fit. A step advances its parent without completing it.

If work exceeds capacity, say how much does not fit. Ask about the trade-off with the greatest consequence. A proposal to move work past a deadline must surface the risk and leave the deadline unchanged. Never assume an evening or weekend is free.

### 3. Choose the next question

After each answer, apply all clear decisions, update the draft and recompute the remaining gaps. In order, consider an ambiguous consequential change, a deadline at risk, missing availability, competing priorities, then an optional preference that would materially change the result. Use known answers. A useful question has at least two plausible answers that lead to different plans.

If no answer would materially improve the draft, show it. After two unproductive attempts on one issue, offer **Leave open** or **Show the rest**. That limit is a usability hypothesis. No fixed number of replies ends a day or review. Never ask several questions just to exhaust a script.

### 4. Close the loop

Show the proposed plan, its assumptions, what can wait, and any unresolved risk before acceptance. Show what will actually change. “Use this plan” saves placements and agreed changes. A specific, independent instruction such as “Mark the accountant call done” can take effect earlier with a visible receipt and Undo. Discarding the draft preserves separately saved captures and completed actions.

An accepted plan references Flow IDs. Flow shows the first action and the day's remaining sequence. Stream can recall or revise the plan. A proposed time is not an alert. Offer reminders separately and claim scheduling only after [device verification](04-architecture.md#when-to-interrupt).

## Interruptions and recovery

| Event | Required transition |
| --- | --- |
| Answer plus unrelated thought | Resolve the answer against its pending question when unambiguous. Save the new thought separately, acknowledge it, then return to the highest remaining decision. |
| Unrelated thought alone | Leave the question unanswered. Save the interruption. Offer to continue once, without forcing a return. |
| “Actually, let's do this instead.” | Ask only if it is unclear whether to replace the current choice or change the whole objective. Preserve the prior draft as paused. |
| “Yes” after a different question or a long gap | Restate the target before a consequential change. Never apply the reply to a hidden old question. |
| Background, crash or switch tabs | Checkpoint each committed turn. On return, revalidate and offer one concise resume cue. Do not replay the opening sequence. |
| Return tomorrow or in a new zone | Keep historical decisions. Retire elapsed slots and offer a fresh plan with relevant unfinished items. Never apply yesterday's draft silently. |
| Offline, access expired or budget reached | Preserve captures, decisions and the draft. Offer local review or pause. No invented AI response and no continuing paid retries. |
| Late response, new edit or withdrawn consent | Reject stale proposals. Rebuild eligible context. A late sorting result may update its own receipt without taking focus. |

## Implementation contract

Persist one active objective and a resumable checkpoint for an interrupted objective. Begin with one current day draft per owner, date and zone. Separate this short-lived conversation from [longer-term memory](05-memory.md#records-and-ownership).

| Local record | Minimum state |
| --- | --- |
| Conversation | Owner, ID, objective, scope, date and zone, state, revision, last completed turn, optional resume target. States are gathering, reviewing, paused, accepted, ended and discarded. |
| Turn | Stable ID, source reference, question ID and targets, user answer reference, consent revision, processing and save status. Bind answers to the question visible when input began. |
| Coverage row | Task ID and revision, current outcome, proposed or agreed status, supporting turn, group membership and unresolved reason. |
| Pending decision | Target IDs, alternatives, why this matters, last question, skip status and when it becomes irrelevant. |
| Plan revision | Accepted base revision, busy intervals and sources, proposed placements, flexible windows, risks, changes and acceptance time. |
| Applied operation | Unique operation ID, target revision and result. Reuse the result on retry and keep enough history for a safe undo. |

**One turn.** Persist input locally. Resolve simple controls on device. For an ambiguous language turn, send a bounded selection of permitted context and the latest input. Ask the model for proposed decisions, incidental captures and at most one follow-up. Check ownership, scope, evidence, revision, consent and feasibility locally. Save through the [shared change path](04-architecture.md#one-change-path-across-the-app), then render a receipt. Treat a model request to finish as a hint to run the coverage checks.

For the reply “Yes, after lunch. Also, a podcast about design might be fun,” the model could return this illustrative extension to the existing capture contract.

```json
{
  "version": 1,
  "answers": [
    {"question": "q1", "target": "t1", "choice": "after_lunch", "evidence": "Yes, after lunch"}
  ],
  "captures": [
    {"kind": "idea", "evidence": "a podcast about design might be fun"}
  ],
  "nextQuestion": null
}
```

The app issued q1 and t1 for this request only. It knows which proposal they refer to. Validate the offered choice and evidence against the current answer. A stale q1 leaves the placement unresolved. An independently valid idea can still be saved once. The model cannot supply persistent IDs, mark the whole inventory reviewed, grant consent or write to the notification scheduler.

**Privacy and cost.** Keep inventory, grouping, scheduling, conflict checks, resume and acceptance on device. Select a small changing set of relevant references for each request. Preserve the latest answer and pending question, then include only required decisions, permitted memory and scoped task details. Replace older turns with structured decisions and source references. Never send the entire backlog or an ever-growing transcript. Do not use an assistant question as evidence of a personal fact.

Use no paid inference on app open, demo, local button actions or routine resume. After verified access, target one language request per substantive turn plus transcription when needed. Measure input, output, audio, failures, retries and cost per completed objective. Test small and large backlogs against the same input budget. A budget limit offers a partial plan and resume. It never changes the coverage counts.

Expire temporary transcript caches on discard and invalidate dependent summaries when a source is forgotten. Preserve intentional Journal entries and independently accepted work under their own controls. Keep personal text and target IDs out of telemetry. Restrict off-device processing to permitted data. A disconnected device can only confirm local state.

## Build and release sequence

1. **Prototype Stream continuity.** Run the [five journeys](conversation-journeys.md) with local fixtures. Check that the user can switch topic, interrupt, resume and stop without a mode switch.
2. **Implement local coverage and drafts.** Verify the ten-item and 47-item examples, duplicate IDs, new arrivals, overlapping busy time, changed revisions, offline relaunch and day rollover. Exercise a sixth answer and a first-turn finish.
3. **Connect conversational interpretation.** Replay typed and transcribed fixtures through the deployed model. Test ambiguous answers, exclusions, hostile stored text, duplicate responses, pause during inference and a premature finish. Compare cost against today's planning path.
4. **Release in stages.** Begin with daily planning, quick direction, capture and resume. Add full review and replanning after coverage is reliable. Add weekly and evening conversations after day-level decisions remain reliable across devices.

Block release for an unaccounted commitment presented as reviewed, an unauthorised mutation, a contradicted reminder receipt, a lost accepted decision, a forbidden disclosure or a paid pre-activation request. In usability sessions ask people what happens next, what was left out and whether they feel safe closing River. Measure repeated questions, successful resumes, corrected plans, useful first steps and cost. A longer conversation is not a success metric.

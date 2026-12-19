# What does River need to tell me?

15 December 2026 · iPhone redesign · Product audit

**Show my words first. Show what changed underneath. Ask only when the answer matters.** Someone should be able to put the phone down knowing what River has taken care of and what is still open.

I traced the active iPhone screens and storage paths, reviewed existing simulator screenshots and sent three fictional thoughts to the live classification endpoint with the app prompt. This is a design assessment. The examples below are proposed copy unless marked as observed. No user study or fresh device walkthrough was performed. Onboarding and billing are outside this pass.

## Stream implementation update

The first iPhone pass now keeps submitted text and available transcripts above the result. The resting wave breathes gently in place and stays still with Reduce Motion. Recording responds to voice, then the old idle rotation runs during transcription and sorting. No routine status text appears after Stop. A failed request keeps recovery actions. Routine processing uses the wave. The main receipt can show a brief English acknowledgement for venting, using the same classification response.

Closing the view keeps a temporary preview under Recent thoughts. Long-press a finished preview to remove it. The clock is a shortcut to this session, not an archive. Stream keeps pending audio on the device until a successful import or explicit discard. If the words look unreliable, the user can edit, retry transcription, export the audio or discard it. Closing a review leaves it recoverable under Recent thoughts, including after relaunch. The menu beside a saved destination can replace eligible results with one original Journal note.

The next pass separates the submitted words, River’s answer and saved items. A standalone follow-up such as “What should we do next?” can use the open result for 15 minutes. It carries forward the original thought and latest reply, without searching Journal or saving the question as a new entry. Without that context, the shortcut opens day planning. This only covers recognized phrases. A genuine new thought still goes through sorting.

For a regression check, vent about struggling to concentrate, follow up immediately after the reply, then send a deadline and unrelated idea together. Expect one coherent note, a reply without a new note, then separate Flow and Journal items. Check that an uncertain voice capture survives relaunch, that only the approved text is used and that discarding removes the pending recording.

The audit below describes the starting point. Independent edits, permanent originals, destination links, planning and other surfaces remain separate work.

## Start with the moment after Send

On the current proposal screen, the first line is “Saved 1 task in Flow.” The task and deadline follow, then three reminder choices, then “Undo sorting.” The original sentence sits behind a disclosure at the bottom. Someone who spoke a name or amount has to search for the most important evidence that River heard it correctly.

Keep one place in Stream for the thought. Let the result appear beneath it without moving the thought away. Keep the composer available for the next thought. Never replace a newer thought with an older result.

| Moment | Show | Leave out |
| --- | --- | --- |
| Typed and saved locally | The submitted words immediately. Keep short thoughts whole. For longer ones show a few lines with “Show all”. | An empty screen while the AI works. |
| Recording saved locally | The rotating wave. Show the transcript as soon as available. | “Waiting to sort”, “Turning your recording into text…” and “Sorting your thoughts…” |
| Transcript arrives | Replace the recording label with the transcript as soon as it exists. Let the user flag a wrong name, number or time. | A second wait for classification. A claim that a transcript is an exact record of speech. |
| Still waiting | Keep the composer available and the wave active. Provide an accessible status for people who cannot see the wave. | A stream of progress announcements. |
| Ready | Put the outcome under the words. Use a single confirmation when the saved note or task repeats the whole thought. | A summary count above a one-item result, then a section heading, then the same text again. |
| Something went wrong | Identify the thought, say what is safe, what has yet to happen and how to recover. Preserve retry and export. | A success check on a failed save, or a promise of an automatic retry without a scheduled retry. |

### Three real backend checks

**1. A promise and an idea.** The live response contained a task, its full timing phrase and a separate Journal idea. Here is the proposed in-app order.

> I promised Mira the proposal by Friday at noon. I also keep wondering if a podcast for new founders would be fun.
>
> **Flow** · Send Mira the proposal · Due Friday at noon  
> **Journal** · Podcast for new founders
>
> Want a reminder Thursday at 9 am to start, then Friday at 10 am if it’s still open?
>
> **Set both**  ·  Just one  ·  No thanks

The short Journal line is a preview. Keep the actual saved note intact. Show both destinations before asking about one of them. After successful scheduling, replace the question with the two verified times. If no choice is made, the deadline remains visible and the reminder stays unset. Avoid a second question about learning here.

**2. A short task.** “Call Dad tomorrow” came back as “Call Dad” with the day preserved and a 20-minute estimate. Show the original once, then “Saved in Flow” and “What time tomorrow should I remind you?” Make skipping easy. Reserve the estimate for planning. For “Buy toothpaste” without timing, a quiet reminder control is enough.

**3. A difficult day.** A fictional complaint about a cancelled meeting came back as a Journal entry, no tasks and the following acknowledgement from the live model.

> That sounds really frustrating after spending all morning on the proposal.

Show the user's words, then this response and a small “Saved in Journal”. Keep the acknowledgement out of the person's Journal text. Skip coaching and learning prompts here. If the line is absent, repetitive, advice or an unsupported promise, the save confirmation is enough.

## What the app knows

| Information | Where it exists today | Recommendation |
| --- | --- | --- |
| Submitted text or voice transcript | Pending file, then the completed receipt in memory. The main screen hides it under “Original thought”. | Surface it early. Preserve speech transcript wording separately from the cleaned-up task title. |
| Warm response to venting | The model returns `acknowledged`. The parser reads it. Main Stream drops it while building the receipt. The separate review view can display it. | Pass it through for appropriate moments. No extra model call. |
| Titles, notes and timing | Saved records. Visible in the receipt. | Keep. Make each destination open the actual saved item. Permit a correction to one item without undoing the others. |
| Time estimate, category, rationale, multi-step flag | Returned and stored. Flow shows an estimate. “Make it smaller” is available even for simple tasks. The parser can supply a 25-minute default. | Use estimates when fitting the day together. Emphasize breakdown for larger tasks. Keep internal categories and generic rationales hidden. Never present a default estimate as a personal fact. |
| Extra tasks beyond the first five | The prompt requests deferred titles. Stream saves these as regular Flow tasks with fewer details. | For a large capture, account for every item. Offer “Show 3 more” with the actual count. Avoid implying a later time was scheduled. Preserve timing evidence before promising deadline coverage. |
| Alerts | The phone knows permission, verified times, automatic status and scheduling errors. | Keep deadline, suggestion and confirmed alert visually distinct. Show the specific task and what failed if an alert could not be verified. |
| What River learned | A validated quote, kind and expiry can exist on a note. Some controls show only a category and date. | Lead with the actual fact when relevant, e.g. “I’ll keep mornings free for writing.” Use this wording only if planning can honour it. Keep the source, expiry and Forget easy to reach. |

## Other screens

| Area | Keep | Reduce or change | Missing feedback |
| --- | --- | --- | --- |
| Recent thoughts | Time and recovery actions. | Lead with recognizable words over counts and processing labels. For untranscribed audio use time and duration. | Closing a receipt currently removes its preview. Separate closing the view from removing history. Explain what is kept. |
| Planning conversation | One question at a time, earlier replies on demand. | Remove “Answer saved. Thinking…” and transcription narration. | Keep the latest answer above the next question. Name newly added Flow tasks. Make it clear that ordinary planning replies are saved to Journal. The availability shortcut is a separate path. |
| Plan review | Chosen tasks, available time, conflicts and what was left out. | Replace “tasks considered” with useful information such as “15 minutes free”. | After acceptance, show the first task and a way to open it. Explain a surprising choice only with evidence from the plan. |
| Flow | Current task, due time, actual alerts, Mark done and Undo. | Avoid “Now” on a future task with no reason to start today. Hide the captured date unless it resolves ambiguity. | Explain whether something is due today, chosen for today or simply next in the queue. A notification for a closed task should say why there is nothing to open. |
| Journal | Words, search, related thoughts, source notes in Ask River and disclosure about AI sharing. | Replace “Reclassify” with “Change type”. Keep technical memory labels in details. | After Add to Flow, distinguish “Added to Flow” from “Already in Flow”. The model checks for an existing title but only returns success or failure. Keep a link back to the note. |
| Settings | Permission state, control over learning and reminders. | Distinguish the daily planning prompt from smart task reminders by purpose. | When discussing memory, explain what will influence planning and what stays only in Journal. Keep these controls reachable from the relevant item. |

## What actually needs building

1. **First pass, no new AI request.** Publish pending text and transcripts to the visible thought, keep that view stable, group results, remove routine stage labels, carry through the existing acknowledgement and limit the receipt to one question. Preserve failure, accessibility and permission feedback.
2. **Corrections and continuity.** Add item-level fixes for a wrong name, day or destination. Recheck scheduled alerts before applying edits. Give planning an immediate echo of the latest answer. Make task creation and deduplication return distinct results.
3. **Decide how long originals should live.** Completed previews are temporary, trimmed to 20 and dismissible. Successful processing cleans up pending files. The audio is removed once the transcript is written. Tasks and notes persist separately. Showing words immediately is possible today. Searchable, durable originals require a deliberate retention, privacy, sync and deletion design. Avoid silently keeping recordings or adding a duplicate Journal entry for every capture.

### How to tell if this helped

Try a voice capture with an unusual name, a long mixed thought, a vent, two quick submissions, a failed connection and a denied alert. Ask someone to point out what River heard, what was saved, whether an alert will fire and whether anything still needs their attention. They should be able to answer without expanding a menu or waiting for a status message to change. Verify large text and VoiceOver, including that private speech is never read aloud unexpectedly.

### Implementation references

[Stream and capture queue](../../River/Views/StreamView.swift) · [Receipt and recovery](../../River/Views/Stream/ConfirmationView.swift) · [Prompt](../../River/Services/PlanningPromptBuilder.swift) · [Parser](../../River/Services/ThoughtClassificationService.swift) · [Planning](../../River/Views/Stream/PlanningView.swift) · [Plan review](../../River/Views/Stream/DayPlanReview.swift) · [Flow](../../River/Views/FlowTabView.swift) · [Reminders](../../River/Services/TaskReminders.swift) · [Journal](../../River/Views/Journal/JournalEntryRow.swift) · [Journal actions](../../River/Models/JournalEntry.swift) · [Learning](../../River/Views/LearningControls.swift) · [Settings](../../River/Views/SettingsView.swift)

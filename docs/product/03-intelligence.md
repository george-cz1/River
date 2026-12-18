# What River remembers and when it speaks

**Product brief 3 of 3 · 14 December 2026 · Proposed behaviour and acceptance criteria**

[Customer](01-customer.md) · [Customer journey](02-journey.md)

> Dump and forget. Say it once. See what River has taken responsibility for. Get it back while there's still time to act.

**Saving, scheduling and delivering are three different events.** A user should never need to wonder which happened. The product earns trust twice, first when it makes an accurate promise and later when it keeps it.

## Where the redesign stands

| Exists in the current workspace | Still to build |
| --- | --- |
| [Stream capture](../../River/Views/StreamView.swift) saves a local queue and records applied imports alongside their outputs. A validated timing phrase can stay on a Flow task with the capture timestamp and zone. | Richer actor, deadline and uncertainty handling. An alert tied to an unsorted offline capture remains future work. |
| [Planning context](../../River/Services/PlanningRitualService.swift) includes open work, recent completions, selected notes and dated exchanges. [What River remembers](../../River/Views/PlanningMemoryView.swift) supports user-confirmed categories, corrections, expiry and exclusion. | Automatic project links, inferred patterns and explicit rules for using a memory to interrupt. |
| [Task reminders](../../River/Services/TaskReminders.swift) support one confirmed, editable local alert per task. The iPhone checks pending requests, reconciles completed and missing tasks and asks for permission in context. The [daily ritual](../../River/Services/PlanningNotificationService.swift) stays separate. | Cross-device acknowledgement, automatic rules, recovery of lost scheduling intent and follow-up after a missed alert. |
| Private beta access controls and request metering. | Verified customer entitlements, trial budgets and a pre-trial path with zero inference. |

This updates the earlier [redesign scope](../superpowers/specs/2026-12-07-river-redesign-design.md). Timely follow-through is now a core capability. A full calendar and autonomous scheduling of the user's day remain outside the first release.

## Current planning memory

In Settings → Planning → What River remembers, save a preference, intention, project, routine or context. Direct additions create a Journal entry. From an existing entry, open Planning memory to use the same controls. Today ends at the next local midnight. Seven days ends at the same local time seven calendar days later. These cutoffs are stored as absolute instants. An expired entry stays in Journal and is excluded until explicitly changed.

Corrections change the planning excerpt while preserving the source. Forget for planning clears the correction, kind and dates and excludes that entry. Return to automatic clears the override and restores the usual eligibility rules. Ask River in Journal still searches the original. A separate task, alert or other entry that mentions the same subject is independent. A Flow switch controls inclusion in Plan my day, including after completion. No memory action authorizes an alert.

Each planning turn uses up to ten open tasks, five recent completions, eight confirmed memories and eight recent eligible notes. Among the latest 64 active confirmations, shared words with the selected work and latest answer raise relevance. Decisions, reminders and answers from the past seven days are selected from the latest 80 automatic entries. Other Journal entries require explicit inclusion. Excerpts are limited to 400 characters. Memory maintenance makes no model calls. Planning still incurs normal text processing costs. [Regression checks](../../Checks/PlanningMemoryChecks.swift) cover exclusion, correction, expiry, selection and deletion.

The [conversational memory proposal](05-memory.md) describes how River could learn from Stream and planning answers without asking people to maintain this list. It includes correction, consent and forgetting across linked sources.

## A memory needs a purpose and a lifetime

| Evidence | Use | Revisit or expire |
| --- | --- | --- |
| “I'm exhausted today.” | Offer a smaller step today. | Drop from active planning tomorrow. |
| “I told Mira I'd send the proposal by Friday.” | Track one commitment with a source and deadline. | Close on completion, cancellation or correction. A missed deadline needs review. |
| Several references to a proposal | Suggest a project link with supporting entries. | Separate unrelated clients. Allow rename, unlink and archive. |
| “Keep mornings for creative work.” | Offer it as a planning preference. | Persist after confirmation, allow correction. |
| Several postponed admin tasks | Ask once whether a different approach would help. | Treat as a tentative pattern. Discard if rejected or stale. |
| Worry, private reflection or passing idea | Keep in Journal by default. | No unsolicited reminder or personality inference. |

Record the source reference, time, provenance (stated, confirmed or inferred), scope, last confirmation and expiry. Prefer a reference to the original over a second copy of sensitive text. Let people inspect, correct, exclude and forget these in **What River remembers**. Expiring a derived preference leaves the original Journal entry intact.

Removing or excluding a source invalidates derived suggestions. If a separately confirmed reminder or Flow task exists, show it and offer cancellation or retention explicitly. Never use excluded text to generate a new prompt. Pinning something for planning does not authorize a notification.

## Planning around routines

The first job is to make a believable plan. An empty gap in River may contain breakfast, a commute, caregiving or rest. Present times as suggestions based on what River knows. Ask about availability when it matters.

| What River heard | What to remember | Planning behaviour |
| --- | --- | --- |
| “I go to the gym at seven on weekdays.” | Existing routine. Confirm duration and whether to protect it. | Leave that time free of competing work, without a daily task or alert. |
| “I'd like to run again.” | An intention, linked to its source. | Offer help once. Leave it in Journal if the person declines. |
| “Help me run three mornings a week.” | A desired habit. Confirm frequency, time needed and flexibility. | Suggest feasible opportunities and ask before replacing an existing routine. |
| “Send Mira the proposal by Friday.” | A one-time commitment. | Preserve the deadline and find preparation time around existing routines. |

### Four separate choices

1. **Planning.** Keep confirmed routines in the availability calculation. For variable days, offer an anchor such as “after breakfast” or an open window. If the week is full, show the trade-off. Never silently displace sleep, family time or another commitment.
2. **Remembering.** Save agreed opportunities in Flow. Offer alerts separately under the reminder rules below. A habit target grants no notification permission. “After breakfast” needs an agreed clock time or a reliable trigger before River can promise an alert.
3. **Accountability.** Ask separately whether the person wants check-ins, how often and when. Keep these off by default. A person can keep the plan and reminders while turning check-ins off. Never carry a missed target into next week as debt.
4. **Reflection.** Later, use confirmed history to offer observations during a requested review. Show the evidence, invite correction and avoid guessing motives. A preference changes only when the person agrees.

### Minimum information and rules

Keep the source, goal or routine, frequency and period, duration, preferred windows or anchors, time zone, flexibility, active dates, pause state and independent reminder and check-in choices. Separate the repeating plan from its dated occurrences. Let a change apply to one occurrence or the future series. Preserve confirmed history.

For each occurrence distinguish planned, confirmed done, explicitly skipped and unknown. Moving one keeps its identity and replaces its old alert. Silence leaves the outcome unknown. If two of three runs are confirmed, say “Two runs confirmed.” Ask before offering a catch-up session when the third might already have happened. Pause cancels future alerts and check-ins. Resume starts from today.

Detect candidates during an existing authorized classification call. Compute availability, frequency, conflicts, alert changes and counts locally. Scheduling the next occurrence or opening Flow should incur no inference cost. A short weekly plan does not imply a year of recurring alerts.

### Acceptance checks for routines

- A recurring gym block affects suggestions without adding a daily item to check off. A hard deadline that conflicts prompts a choice.
- A passing wish creates no recurring plan. Accepting a plan with alerts and check-ins off produces no notifications.
- Moving Wednesday's run to Thursday once leaves next Wednesday unchanged. A duplicate capture, sync or retry does not add a second occurrence.
- A silent Saturday stays unknown. A pause or week away creates no overdue pile. A user who disables accountability still gets the reminders they chose.

## Notice a commitment without a command

**Current iPhone behaviour.** The [local resolver](../../River/Models/ReminderSuggestion.swift) reads a Flow task’s source-checked English timing phrase from the existing classification. It proposes one local alert for explicit times on a named day, relative minutes or hours, and morning (9 am), afternoon (1 pm), noon or evening (6 pm). A “by” or “before” deadline can suggest 9 am the preceding calendar day, including weekends. These are editable starting points. A bare day preselects the day in the editor. The Stream receipt asks about at most one undated task. Journal entries get no prompt.

**Smart reminders start on.** River preserves any previous off choice. Onboarding requests iPhone notification permission separately. Only new visible Stream captures made while smart reminders and iOS alerts are enabled carry the current device token. Switching off in Settings invalidates it. Switching back on starts a new token. A matching, direct English commitment with an explicit time or a supported day deadline can schedule one private alert. Automatic times run from 8 am up to but excluding 9 pm on this phone. No automatic alert for vague times, another person’s task, a changed time zone, a time collision or several tasks in one capture. Turning off automation leaves verified reminders in place. A separate [two-reminder option](10-follow-through.md) is available for specific preparation tasks with an exact deadline. Only tapping Set both authorizes that pair.

With automation off, a tap on a time requests manual scheduling, subject to notification permission. Unclear, expired or missing times fall back to manual selection. The phone keeps the last 256 answered task IDs locally to avoid repeating suggestions after confirmation or dismissal. The model still determines task ownership and links the phrase to the task. Run the [date checks](../../Checks/ReminderSuggestionChecks.swift) when changing these rules.

**Longer-term design.** Use the existing post-entitlement classification call to propose candidate commitments alongside tasks and notes. Include evidence from the user's words, actor, action, timing phrase, implied deadline, uncertainty and whether the action is already complete, negated or conditional. Link the candidate to the same Flow task. Do not create a second task for the reminder.

Resolve dates locally against **capture time** and the recorded time zone. Keep the original phrase. Distinguish event time, deadline, preparation time and notification time. A model confidence score alone cannot authorize a notification. Apply the following rules locally.

| What the person says | River's decision | What the person sees |
| --- | --- | --- |
| “I'll call Mira tomorrow at 10.” | Clear owner, action and time. If automatic reminders are enabled and the time is unambiguous and allowed, schedule it. Otherwise offer one tap to accept. | “Call Mira · Tomorrow, 10 am” with the actual date, status and Change action. |
| “I promised Mira the proposal by Friday.” | Deadline known, useful starting time unknown. Ask about preparation. Preserve Friday as the deadline without inventing an hour. | “When would you like to start?” Offer a specific earlier time, another time or just save. |
| “White shirts for school on Thursday.” | A likely preparation need. Check ownership or timing before committing. | “Would Wednesday evening help you get the shirts ready?” Show a precise time before scheduling. |
| “I need to call Mum sometime.” | Keep an open task. Offer a timing question during planning if useful. | “Saved in Flow · No reminder set.” |
| “Mira will send me the proposal on Friday.” | The other person owns delivery. Offer a check-in only if the user wants to follow up. | No task to write the proposal. |
| “Maybe I should start swimming.” | Aspiration. Preserve the idea. | Journal only. |
| “I already sent it” or “Don't remind me about this.” | Resolve the reference. Stop the matching reminder. If several match, ask which one. | Show which reminder stopped. Do not mark work complete merely because alerts were muted. |

### Choose the least disruptive useful response

1. **Stay quiet** for non-actions, completed work, declined prompts and uncertain personal inferences. Silence is a valid successful outcome.
2. **Bring it back in the app** at a relevant planning or review moment when no interruption is justified. A person who never opens River may never see this. Make that distinction visible.
3. **Ask one question** when a missing answer changes a meaningful outcome. Prefer the most time-sensitive unresolved item. Put further choices in the receipt without blocking capture. If the user leaves, show “Timing needed · No reminder set.” Never interpret silence as consent.
4. **Schedule automatically** only after a user enables that behaviour and grants system permission. Require a clear personal commitment, a resolvable future time or previously confirmed rule for that context, and no conflict. Show the exact result and let them undo it. Explicitly requested reminders can be confirmed individually even when automation is off.

Default to asking before the first scheduled alert. Explain the ongoing option with a concrete example. Keep automatic reminders, daily planning prompts and lock-screen previews independently controllable. Do not request system access during the demo.

## The promise on the device

**First release proposal.** Use one designated iPhone for local delivery. Show that device on other clients. Only claim a reminder is scheduled after the designated device confirms it. Avoid scheduling duplicates on the Mac or Watch. Until cross-device acknowledgements exist, limit scheduling and changes to the iPhone and state that limitation.

| State | Honest receipt | Required action |
| --- | --- | --- |
| Saved locally, sorting delayed | “Saved on this device. No reminder set yet.” | Keep the original. Let the user set a time manually without AI. |
| Timing unresolved | “Proposal saved. When should I bring it back?” | Present choices without obstructing the next thought. |
| In-app only | “I'll show this when you next plan. No alert set.” | Persist the review item until shown or dismissed. |
| Scheduling pending | “Setting reminder…” | Store the intent first. Verify the request identifier and trigger with the device. |
| Scheduled | “Reminder set for Wed 16 Dec, 9 am.” | Show the zone if ambiguous, a link to the task, Change and Turn off. |
| Blocked or failed | “No alert set. Notifications are off.” or “Couldn't set this reminder.” | Offer Settings, retry or in-app review. Never silently downgrade. |
| Time passed | “Still relevant?” at next review when appropriate. | Distinguish an elapsed trigger from a known interaction. Never assume delivery, attention or completion. |

On an alert tap, open the source task with a useful next step. Offer **Done**, **Later**, **Change time** and **Stop reminding**. Snoozing changes the next alert, not the deadline. If the new time falls after a deadline, explain that before accepting. Do not keep escalating ignored alerts. Default to one alert per agreed occurrence and a private lock-screen preview.

### Reliability rules

- Give each commitment a stable ID, source ID, revision, deadline, agreed return time, zone policy, delivery mode, device, scheduling outcome and last interaction. Use a stable notification identifier per occurrence. Reject outdated async results after edits or completion.
- On retry, reuse the same commitment. If two captures appear to describe the same obligation, offer to update it. Keep different commitments to the same person distinct.
- On completion, deletion, cancellation or a changed date, reconcile pending and delivered notifications with the current revision. Verify replacement and cancellation. If cancellation cannot be verified, warn that the previous alert may still appear. Recheck on foreground, permission changes and time-zone changes.
- Resolve “tomorrow” from when it was spoken, even after midnight or offline retries. Confirm ambiguous dates, daylight-saving gaps and travel-sensitive times. Preserve a meeting's stated zone. Show the local equivalent. Never move a time past its useful window to accommodate quiet hours without asking.
- If authorization is denied, revoked, or scheduling capacity is exhausted, show unscheduled items clearly. The operating system may silence or delay alerts. Say “scheduled” only for accepted requests and never guarantee that someone saw one.
- Already scheduled reminders must work without another model call, a network connection or a fresh subscription. Manual changes and cancellation remain available. Never turn a quota error into a lost capture or a false promise.

## Release scenarios

Start with a single end-to-end case. On Monday 14 December 2026 at 11 am, capture “I promised Mira the proposal by Friday. A podcast could be fun.” No command is spoken. River saves the thought, creates one task, preserves Friday 18 December, and offers a preparation time. Accept Wednesday 16 December at 9 am. Verify one device request and one quiet Journal idea. Test both branches on a real device.

- **Still open.** Go offline, close the app, wait for the trigger, open the task, snooze once and finish it. Verify no unrelated item is exposed and no further alert remains.
- **Already sent.** Mark complete on Tuesday. Verify no Wednesday alert. Repeat after rescheduling, restarting and retrying the same capture.

Then check permission denial, dismissed clarification, an offline capture sorted after its deadline, a changed time zone, an ambiguous “next Friday,” an expired trial, an AI limit, a sensitive reflection, several commitments in one dump and a second device. Any false “scheduled” receipt, duplicate alert or alert after confirmed cancellation blocks release of the affected path.

## How to tell if this helps

Ask at the receipt, “What do you expect River to do next?” At a later voluntary review, ask “Did it come back while you could still act?” Offer **Useful**, **Too early**, **Too late**, **Unnecessary** and **Didn't notice it**. Track declines, corrections, unresolved timing, duplicate reports and disabled alerts alongside usefulness. Count unanswered feedback separately. Notification opens alone cannot establish relief.

Build in order. First make one commitment reliable on one device. Next support reusable, user-approved timing preferences. Then add related project memory and proactive planning. Expand automation only when people can predict and correct River's decisions.

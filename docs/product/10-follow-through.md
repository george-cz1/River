# When should River ask again?

**15 December 2026 · iPhone Debug experiment**

**A second reminder has to earn the interruption.** It should help the person take a different step, catch a shrinking opportunity to act or honour a direct request to keep checking. A person who never opened a notification might already have finished the task.

## What exists

[Due](https://www.dueapp.com/support/osx/fine-tuning-reminders.html) can keep alerting after a due time until the person finishes, changes the time or stops the repeats. [Todoist](https://www.todoist.com/help/todoist/features/introduction-to-reminders-9PezfU) supports automatic and custom reminders. [Nudge](https://usenudge.ai/reminder-app-that-follows-up) describes following up on open tasks after a swipe or a missed deadline. Persistent reminders are an established feature. River can earn trust by choosing fewer, better moments and explaining why.

A [randomized field trial of overdue tax reminders](https://orca.cardiff.ac.uk/id/eprint/146926/) found that weekly messages helped compared with a single message, with diminishing value at higher frequencies. A [237-person notification experiment](https://static1.squarespace.com/static/57a40c19414fb54f51f8095f/t/614a55faa7b89e25f4e48ad1/1632261627146/2019%2Bfitz%2Bbatching.pdf) found that people receiving notifications in batches reported more control and fewer interruptions. Neither study determines the right timing for a personal assistant, or for people with ADHD. Use these findings to test a trade-off, not to set a universal frequency.

## What River should decide

Classify the help needed in the background. Never ask someone to assign a severity score. A task can feel hard without being urgent. A five-minute errand can matter more than a week-long project.

| Situation | Example | River’s first move | Another interruption? |
| --- | --- | --- | --- |
| Keep an idea | Maya wonders about a podcast. | Save in Journal. Revisit when she looks for ideas. | None. |
| Help me start | Neha keeps avoiding a brief. | In planning, offer to outline three points in ten minutes. | Only at a time she agrees to. After a missed start, offer a smaller step in Stream. |
| One moment matters | “Call Dad tomorrow at 11.” | One confirmed reminder. | Only if snoozed or explicitly requested. |
| Preparation and delivery | Arjun promises a proposal by Friday. | Offer a start and a separate final check together. | Check only while still open and before the agreed cutoff. |
| Waiting for someone | Sarah needs her partner to confirm a pickup. | Ask when she wants to check back. | Never treat another person’s job as Sarah’s. |
| Keep checking | “I can’t miss this. Keep reminding me until I send it.” | Agree on a cadence and stop time. | Explicit permission only. Stop at the agreed limit. |

Look for a deadline, the work needed before it, consequences the person actually mentioned, and their preferences. Use what they said about their day. Urgency or repeated postponement alone cannot authorise more notifications. When a date lacks a time, do not assume close of business.

## The smallest experiment

**First test.** One task, at most two agreed alerts. Offer it for a clear deadline that needs preparation. Start with exact deadlines and a gap of at least a day. Keep the date-only case as a question.

> **Arjun** · I promised Mira the proposal by Friday at noon.
>
> **River** · Want a reminder Thursday at 9 am to start, and another Friday at 10 am if it’s still open?

Show both times under the task. Make **Set both** the clear forward action. Keep editing and declining easy. If Arjun finishes Thursday, cancel Friday. If he snoozes until Friday morning, merge the two rather than stacking them. If the deadline moves, retire the old schedule before confirming a replacement.

The first reminder helps him start. The final one checks the outcome. Use private lock-screen copy and show details inside River. “Still need to send Mira the proposal?” leaves room for work already done elsewhere. Offer **Done**, **Later** and **Stop reminders**. Opening, dismissing and silence do not mean done. Never repeat indefinitely by default.

## Engineering gate

The iPhone Debug build now offers **Set both**, **Just one** and **No thanks** under an eligible task in Stream or Flow. The local rule looks for preparation verbs or named deliverables in English and an explicit “by” or “before” deadline with a supported day and clock time. It offers 9 am the previous day and two hours before the deadline. Both must be ahead, at least 24 hours apart, within the alert window and in the capture time zone. A date without a clock time keeps the existing one-alert behaviour. Smart reminders never opt anyone into a pair.

The start uses the original task notification ID. The check adds a stable `.check` suffix. Local requests carry a task revision and both instants. Change replaces the remaining alerts with one chosen time. Stop reminders, completion and deletion remove both. Reconciliation depends on the phone seeing the change. Work done elsewhere without a task update cannot suppress a notification. Independent editing of two times, snoozing and lock-screen actions remain future work.

Production checks

- One Flow task owns the sequence. Persist each occurrence’s purpose, time, stable ID, device and task revision. Reuse IDs on retries. Keep existing one-off alerts intact.
- Verify both pending requests before saying both were set. Report partial failure honestly. Check scheduling capacity and avoid collisions with other alerts. Respect quiet hours and never delay past the deadline silently.
- Cancel every pending and delivered occurrence after completion, deletion or a stop request. Verify cancellation at relaunch, after sync and after offline changes. Recheck permission and stale responses.
- Require separate consent for follow-ups. A single-alert preference never authorises a sequence. Keep scheduling on device after consent. No AI polling to decide whether the next alert should fire.

## How to judge it

Compare one agreed reminder with an optional two-step plan for similar eligible tasks. Ask whether the reminder arrived in time and whether the person could stop rehearsing the task. Measure on-time completion where confirmed, interruptions per completed task, unnecessary follow-ups, duplicate alerts and people disabling notifications. Treat unknown outcomes separately. Any alert after verified completion or stop blocks release. Expand only if fewer commitments slip and people still want River to interrupt them.

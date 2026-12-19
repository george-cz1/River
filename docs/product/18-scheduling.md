# Planning ahead · Stages 5C–5G

Flow → Plan ahead shows a rolling draft for today and the next 13 local dates. It recalculates while open. Opening it does not commit times, change today's plan, set alerts, or update a calendar. The main Flow screen still shows one action.

## Seeing the week

The Monday–Sunday strip starts on the current week with today selected. A dot means at least one block is planned. Dim dates are outside the rolling 14-day draft. Use the arrows to see each week that overlaps the draft, including a partial third week. Moving to another week selects its first planned day, or its first available date if empty. Returning to the current week selects today.

Tap a date for its chronological blocks and total estimated work, excluding breaks. VoiceOver announces the full date and workload. Today returns to the current day. Still open covers all 14 days, even when the selected day has no blocks. Browsing dates never switches the active Flow task.

## Giving River time

Try “I’m free from 9 am to noon on weekdays.” Then “I’m busy from 10 am to 11 am tomorrow.” Stream asks for confirmation for each. Only standalone English statements with clear start and end times and a supported day are handled locally. Other captures follow normal conversation processing. Voice still requires transcription.

Your hours allows adding and removing recurring or single-date ranges. Busy wins over free. Hours are local to this device and follow the phone clock. Single dates keep their calendar date. Clearing account preferences clears these ranges. No free hours means no schedule. River has no external calendar access.

## What goes into a draft

- Combine overlapping free hours, subtract busy hours and apply eligible routine memories with recognizable clocks. Wake and evening bedtime bound the day. For a routine starting inside a free stretch, stop there unless busy hours already protect the start. Enter the busy interval to make the remaining time usable. Skip ambiguous clock changes.
- Fit whole tasks into available stretches. Prioritize fixed starts among ready tasks, then earlier deadlines, today's chosen order and task order. Leave ten minutes between tasks. This greedy approach may leave work open even if rearranging the draft could fit it.
- Respect supported project deadlines and pass time constraints back to earlier steps. A later step depends on actual completion even if it has a tentative time. Keep open prerequisites blocking even when excluded from planning.
- Keep external waits, minimum elapsed periods, missing estimates, unclear dates and overflow visible under Still open. A week of testing requires confirmation of completion. It is never converted into seven full workdays. Independent work can still fit.

Run Checks/WeekScheduleChecks.swift using the command in its header. For a UI check, confirm weekday hours in Stream, restart, then inspect Flow → Plan ahead. Verify an upload follows proofreading, a wait stays open and editing busy hours changes the draft. Evaluate Luna's interpretation of real project conversations separately.

Check a quiet day, the last partial week and a return to Today. Verify the total excludes pauses and that the hours editor remains available.

## Following the schedule in Flow

Use in Flow accepts the whole draft. Only local task references, scheduled times, revision digests, the time zone and expiry are saved. The app does not start a timer, issue a notification or create a calendar entry. Accepted times stay fixed unless you change the plan or allow River to move missed tasks. A change of hours or time zone invalidates those times. Changes in routine memories inform the next draft.

Flow gives priority to a running session, then a task explicitly opened by the user. Back to plan resumes scheduled suggestions. Otherwise Flow shows the earliest remaining ready slot. A future slot offers Start early. A current slot shows Now. Focus sessions retain the configured timer duration. Ending a timer never marks its task complete.

Missing a slot never completes its task. Its dependents remain blocked until the prerequisite is complete. New or changed tasks need a new draft. Review a new draft keeps the existing schedule in place until replacement. Stop using this plan restores the regular Flow queue. The existing day plan can still inform future drafts.

Check acceptance, relaunch, early start, completion, undo, a blocked upload and the ability to preview a replacement without committing it.


## Moving missed tasks

Move missed tasks is on by default for new drafts. Schedules accepted before this feature stay fixed until the user opts in. Turn it off in Plan ahead to keep the current times. It does not undo past moves.

River checks locally while the app is active, on returning to the app and after a focus session. It waits for the session to end, including while paused. A missed flexible slot gets another full estimate. When a timer runs into another task's slot, River allows ten minutes before rescheduling interrupted work. Ending a timer early leaves its own current slot alone. The existing timer identifies work by title, so equal titles can be ambiguous.

Only unchanged work from the accepted schedule and its affected downstream steps can move. River keeps independent future blocks and specific clock times in place. It checks current permitted routine memories, available hours, deadlines, prerequisite order and the original plan expiry. Missed fixed times, work with no room and new or edited tasks stay open for review. Changes to hours still require a fresh draft.

A moved task shows its previous time in Plan ahead. The replacement is saved locally without changing reminders, task completion, calendar events or the focus timer. No model call or background execution is required. Check a delayed prerequisite with a protected later appointment, a missed deadline, relaunch after a move and an overrun across a scheduled start.


## Learning from focus time

Flow → Plan ahead → Learn from focus time starts off. Turn it on to use measured work from Flow on this device. Turning it off clears the observations and prevents a timer from a previous consent period from contributing. Changes affect future drafts. Accepted times stay intact, including during automatic moves.

River counts elapsed work in completed or skipped Pomodoro phases plus the current work phase. Pauses and breaks add no work. It combines same-day sessions by task ID. The user must mark the task done within five minutes of the final session. Tasks under two minutes, over eight hours, excluded tasks and project goals do not train the estimates. Undoing a completion in Flow removes that observation. The timer measures focus time, which may differ from total effort.

The device uses the latest 60 days, up to 200 task records. Records contain IDs, local dates, timer seconds, completion status and eligible model estimates with their categories. No text, audio or model request is needed for calibration.

- After five comparable completions, adjust new automated estimates in that category halfway toward the median observed ratio. Bound the adjustment to 80–150% of the original. Never change the stored task estimate. Leave explicit estimates, manual edits, older tasks without estimate provenance and fixed times alone.
- After five past days with at least two timed completions each, use the upper quartile of daily measured work, with a 90-minute floor, as a soft target. Prefer a later day for flexible work if it would exceed this target. Keep the earliest feasible time as a fallback. Do not defer prerequisite work or deadlines inside the draft horizon for this preference.

Check timer restoration, pause and skip accounting, incomplete tasks, different task categories, low sample counts, opt-out, and a rescheduled personalized block. These thresholds are initial product assumptions. Verify them with real use.

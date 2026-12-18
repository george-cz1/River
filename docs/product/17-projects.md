# Project goals in Stream and Flow

A goal answers “What am I trying to finish?” A step answers “What can I do next?” The goal is an ordinary Flow item with its own identity. Its steps refer to that identity. Renaming the goal changes what linked steps show. Completing or removing the goal leaves any unfinished steps available individually.

## Example

Imagine a launch discussed on 15 December in India. “Launch within the next two weeks” sets a target of 29 December in the capture zone. “Test for at least a week” sets a minimum of seven calendar days. Neither phrase authorizes an alert. A testing period has no implied effort estimate or start date.

After discussing the steps, “Turn all of this into tasks” can create new actions linked to the same goal. A separate errand in the message stays independent. Flow prefers a step while the goal has open work. The goal remains available in All tasks for the person to finish. The day planner avoids budgeting the parent and steps together.

## Boundaries

- One active project per Stream response. The model identifies a goal and indexes new steps. Invalid links leave ordinary saves intact. No extra AI request is required.
- The next related turn can include the current objective plus up to ten open steps drawn from the newest 32 eligible steps. Minimum durations take priority. Active context can outlast the four raw exchanges. Resuming from a fresh conversation depends on opted-in matching. Completion, exclusion and deletion remove the affected record from subsequent lookup.
- Existing records are not grouped retroactively. The supported deadline and minimum-duration forms use English whole days and weeks. A target date can move via an explicit edit. Project membership does not move reminders.
- The initial project increment did not estimate effort, model dependencies, reserve time, schedule a week or predict third-party review times. Those need separate checks against real availability.

## Verification

Run the day plan and reminder checks. Test a conversation with five intervening follow-ups, then restart and inspect All tasks. Check one unrelated errand, a changed deadline, a hidden step and an excluded goal. A simulated structured response verifies the app's behavior. Separately validate whether Luna selects the right goal and step indexes in real conversation.

## Effort and prerequisites

Stage 5B adds active effort and ordering to new Stream captures. “Proofread for 45 minutes” can supply an explicit duration. “Send it in 45 minutes” is timing. A seven-day trial is an elapsed period and does not fill the day plan with seven days of labor.

Luna proposes estimates and step references within the existing capture call. Estimates are whole minutes. A grounded numeric effort phrase in hours or minutes takes priority over the suggested estimate. Unknown or out-of-range estimates remain unset. Estimate totals cover unfinished work in the displayed batch or project. They include eventual effort on blocked steps. They exclude the goal itself and passive waiting. Partial totals flag missing estimates.

The phone resolves prerequisites only within a linked project. They can refer to other new steps and existing steps supplied in that turn. Missing, invalid and circular references do not create blockers. Flow and today's plan check for open prerequisites, including tasks excluded from AI planning. Deleting or finishing a prerequisite releases the link. Reopening the same item blocks the dependent step again. External waits require a manual decision. River does not monitor outside services.

In All tasks, the options menu lets the person correct an estimate or choose “Ready now” to clear all prerequisites and waits on that task. An existing reminder is separate from readiness. Confirmed notifications are not moved by this change.

Check the release of an upload after proofreading, an independent design step, multiple prerequisites, a reopened prerequisite, an external response, a cycle and a partial total. Test the estimate quality on real conversations separately. See [Planning ahead](18-scheduling.md) for the draft scheduler.

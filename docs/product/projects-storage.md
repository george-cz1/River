# Projects: how River should save them

The project model and local checks are built. Automatic upgrade remains off. See the [roadmap](roadmap.md).

## Before the upgrade

- A project is a task marked as the goal. Its steps point at that task (`FocusTask.projectID`). There is no project record, no name of its own, no status and no link to Thoughts other than through those tasks.
- Flow shows a small header over grouped steps. Scheduling a step moves it out of that group.

## What a person should be able to do

Open a project and see its goals, steps (scheduled, open and finished), related Thoughts, next action and end date. A project can stay open through many goals ("River") or end after one event ("Sunday dinner"). A task belongs to one project at most. Areas of life such as Travel or Home stay separate and a task can have several.

## Saved record

One new saved record, **Project**: id, name, status (needs planning, active, paused, done), optional end date and an optional short summary. Progress is worked out from its steps, never stored twice.

Links are added to existing records, not copied:

- Task: `projectRecordID` (optional). Goal and steps keep their current `projectID`, so nothing already working changes.
- Thought: `projectRecordID` (optional).

## Upgrade rules

1. Additive only. No field is renamed, retyped or removed. An older build ignores the new fields.
2. Every new property is optional or has a default, as iCloud sync requires.
3. Each existing goal that has at least one step becomes one project named after the goal. Its steps and the goal get the link. Goals without steps stay ordinary tasks.
4. No merging. Two goals that might belong together become two projects. A person can merge them later.
5. Repeatable. A project's id is derived from its goal's id, so running the upgrade twice creates no duplicates.
6. Dates, reminders, estimates, waits and completed work are not touched.

## Checks before it touches a real phone

Run the upgrade on a copy of sample data and compare before and after: task count, titles, dates, reminders, completions and sort order identical. Run twice. Open the copy in the previous build. Only then install.

## Product decisions (George agreed, 19 December 2026)

1. When every goal in a project is done, River asks "Is this project finished?" rather than closing it. Open-ended projects such as River stay open until the person says so.
2. A new commitment that belongs to an existing project is added there as a goal, not as a second project.

## Upgrade check

[ProjectUpgrade.swift](../../River/Models/ProjectUpgrade.swift) plans which goals become projects, using plain values and never editing a task. [ProjectUpgradeChecks.swift](../../Checks/ProjectUpgradeChecks.swift) checks fictional records: only goals with steps become projects, two goals with one title stay separate, ordinary tasks, empty goals and orphan steps are left alone, the order of saved tasks doesn't matter, and a second run adds nothing. The store checks below use fictional records.

## Not covered

Merging projects, sharing, archives and project templates.

## Moving a goal into another project

The upgrade gives every goal that has steps a project of its own, so a goal like "Build and test the entire app journey" starts as its own project. It belongs under "River". The person chooses **Move into a project** on a goal. River changes the goal and step links together without copying tasks. An empty source project is retained if it has a summary, end date or linked Thought. Rerunning the upgrade skips groups that already have links, so a move cannot recreate an empty project.

## Old-database check (19 December 2026, fictional records, local store only)

A store written by the previous model code (no Project record) was opened by the new code. All tasks were readable, the upgrade added one project for the one goal with a step, and no task detail changed. The previous model code then opened the upgraded file and wrote to it without error. iCloud sync is still unchecked.

## Move check (19 December 2026, fictional records, local store only)

Moving a goal into another project moved the goal and its steps together, copied nothing, removed the emptied project (but kept one that still holds a summary or a linked Thought), left other goals alone and changed no task detail. Moving again did nothing. Undo restored the links and the removed project. The move can be repeated after an undo. `ProjectUpgrade.move` and `undo` are available in [Flow](../../River/Views/FlowTabView.swift). Automatic conversion is disabled.

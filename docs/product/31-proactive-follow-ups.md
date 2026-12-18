# When River offers to help

An invitation should save the person a decision. For example, someone opens Stream at 8:55 with a 9:00 work block in Flow. River can ask “You set aside time at 9:00 AM. Want a small first step?” They can reveal the task, answer by voice, dismiss the question or capture something else.

## Stage 5 audit

| Existing path | What was missing | Change |
| --- | --- | --- |
| [Stream openings](../../River/Services/StreamMemory.swift) used local time, routines, recent topics and time away. | A decision label alone could bring back a settled choice. A fast return could reuse a question during sleep. | Require evidence of an open choice in the excerpt. Check sleep and source validity before reusing an idle question. |
| [Conversation recovery](../../River/Views/StreamView.swift) restored questions after interruption. | A saved idle greeting could bypass the visit rules. | Restore unfinished work first. Reconsider an idle greeting unless an answer is in progress. |
| [Flow](../../River/Services/WeekSchedule.swift) already checked accepted blocks against availability, timezone, revisions and prerequisites. | Stream did not consider them or explicit deadlines. | Use the same task inventory and accepted plan for one local suggestion. |
| [Reminders](../../River/Services/TaskReminders.swift) already supported an initial alert, a later check and dismissal. | The initial snapshot could arrive after the prompt. | Wait for the snapshot, observe imminent reminders and skip tasks with a pending, changing or previously answered reminder. |
| [Dialogue](../../River/Models/StreamPolicy.swift) could use recent excerpts and editable task references. | A time-only question gives “yes” no clear subject. | Give Luna the verified title as read-only data for direct answers. Bypass task, thought, profile and scheduling writes on this path. |

## Selection on the phone

1. Leave active conversations, introductory questions, drafts, recordings, focus sessions and unfinished plans alone. Respect the openings switch, memory consent, explicit sleep window, four-hour dismissal and quiet visit after repeated unanswered visits. An eligible alert within 15 minutes takes priority.
2. On a return within 30 minutes keep the same question only if still eligible. Do not replace a stale task with a different task mid-answer.
3. Outside night hours, allow one personalized invitation per 24 hours across task and memory prompts. Prefer an explicit timed deadline within three hours, captured at least 30 minutes ago in the current timezone. Skip tied earliest deadlines. Date-only phrases, appointment times and preparation alerts do not supply deadlines.
4. Otherwise consider the next ready accepted block from ten minutes before it starts until the earlier of its end and fifteen minutes after its start. Skip completed, blocked, excluded, waiting or duplicate tasks. If the chosen subject fails privacy checks, abstain. The last offered task ID stays suppressed until a different task is offered or the opening session is reset.
5. Fall back to the existing return, work, focus, recent topic and general prompts. Silence never proves a task was missed. No new notifications, polling service or background model requests.

The windows are initial product choices. Test how often a useful invitation gets suppressed as well as how often one feels intrusive.

## Answer and privacy boundaries

The session stores a task ID, revision digest, timing and cue metadata. It carries no task title. “Show task” reveals the title locally and the reveal resets on backgrounding. A direct answer can send the title to Luna without tapping reveal. The normal capture and optional debug history policies still apply.

For a recognized answer, recheck consent, version, task, reminder state and time before the request and again before using the result. Send the current message, question, local time and up to 160 title characters. No other memories, edit targets or selector request are needed. Discard a stale result. Only a conversational response can be shown. Other messages use normal Stream processing without pinning the offered task.

Direct answers and open choices currently use conservative English patterns. Free-form replies or other languages can miss that connection. A later statement resolving an older choice may still leave an open-looking excerpt until memory changes. River does not infer completion or continually monitor the user.

## Verification

- [Opening checks](../../Checks/OpeningChecks.swift) exercise sleep boundaries, cold session reuse, direct replies, cooldowns, invalidation and settled decisions.
- [Week checks](../../Checks/WeekScheduleChecks.swift) cover exact deadlines, alerts, ties, travel, task state, accepted blocks, revisions and expiry.
- [Context checks](../../Checks/StreamContextChecks.swift) inspect the serialized subject and prompt isolation.
- On device, test a spoken acceptance, a changed subject, an interruption while answering, a competing reminder and a task completed on another device during a request. Review actual usefulness and timing separately from local policy checks.

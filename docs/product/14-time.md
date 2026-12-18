# Time in Stream and planning

River uses the phone’s clock and time zone. A local Gregorian date, weekday, UTC offset and time zone travel inside the existing AI request. The Worker forwards the system prompt and user message. A separate request field alone will not reach the model. This adds some input tokens and no new model calls.

Stream distinguishes when someone sent a thought from when River is answering. For example, a thought sent just before midnight on Tuesday and processed on Wednesday still means Wednesday by “tomorrow”. A retry uses the original capture stamp. Relative timing in saved tasks stays in the person's own words. A change of zone does not move a confirmed alert.

A new opening uses morning from 05:00, afternoon from 12:00, evening from 18:00 and night from 22:00. These are defaults. River cannot infer that a person is tired or free from the hour. An existing session can keep the same question across a boundary.

## Continuity and privacy

- The active thread supplies the gap since the preceding message. With Stream memory enabled, River also keeps one last-message timestamp on the device for ordinary Stream submissions. It ignores timestamps from the future or at least 30 days old. Turning memory off deletes the stored timestamp and prevents pending requests from using cross-session timing.
- Related excerpts carry both elapsed minutes and calendar days in the current zone. One can be ten minutes old and from yesterday. The excerpt retention window still uses elapsed time.
- Stream can include timing and the next known reminder for up to two matching open Flow tasks when conversation memory is enabled. Planning prioritizes the selected task, then upcoming items in a sample of up to ten open tasks. Completed or excluded items cannot enter this list. Reminder times and deadlines are separate. Neither view has access to the user's external calendar.
- Existing reminder parsing limits still apply. Reading a time in a conversation does not authorize a notification.

## Task dates relative to an event

“I have two reviews on Friday. Send the figures the day before.” River uses Thursday for the task, asks for a time inline and opens the editor on Thursday. The Friday event does not create an extra preparation day or supply a reminder hour.

For new captures, Luna extracts the original timing phrase. The phone looks in the same message for a single clear day reference in English (today, tomorrow or a weekday). It can shift that day forward or back by one to seven calendar days in the capture zone. Flow keeps the reference word alongside the original phrase. Day planning uses the resulting task date. A clear time attached directly to the offset can be offered for confirmation. This path never schedules an alert automatically.

Multiple candidate days, unresolved offsets, past task dates and ambiguous times need manual input. There is no cross-message event linking or automatic rescheduling when an event moves. Existing captures are left alone.

## Verification

Run the command at the top of Checks/TemporalChecks.swift for five zones, local midnight, both daylight-saving changes and delayed delivery after travel. The optional --live flag sends two fictional questions through the separate evaluation account. Also run the Stream, memory, planning, day plan and reminder checks. Model answers can vary.

## Conversational changes in Stream

When someone follows “I need to send the figures the day before Friday’s reviews” with “Actually, the reviews have moved to Monday,” the task belongs on Sunday. River proposes the new day inline. The person confirms or leaves the task alone. Only the linked task changes. No calendar event is created or edited.

- Stream considers up to six open, planning-eligible tasks. The last four turns within 15 minutes provide immediate context. With Stream memory enabled, up to two title matches from the 80 most recent eligible tasks can also be included. Each request assigns temporary references.
- A single edit can move the event anchor, move the task directly, rename, complete or delete the task, set a reminder, or stop its reminders. The model proposes a change. River checks the proposed words against the current message, resolves timing on the phone and renders the confirmation. The pending proposal expires after 15 minutes and does not survive relaunch.
- A confirmation checks the task and notification state again. Conflicting or stale changes require a fresh request. Removing a task uses Flow’s deleted-task list, which only restores its title.
- A single existing alert can follow a moved task at its local clock time. The preview discloses changes to reminders. Two-alert plans require a new choice after a move. A failed notification update does not roll back a successful task edit. Check Flow if the alert cannot be verified.
- Test the event change, a direct task move, a declined proposal, and a completion. Check that the number of tasks stays constant and that a reminder can be stopped without completing its task. Test an ambiguous reference and a task changed in Flow while the preview is open. Validate interpretation with live Luna separately from replaying structured edit proposals.

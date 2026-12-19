# Stage 2 — How River updates a memory

A new fact can start as a temporary excerpt. Repeating it never promotes it to an approved profile fact. New permanent information still goes through profile review.

| What the person says | What River can do |
| --- | --- |
| “I teach art.” again | Match case, spacing and simple punctuation. Keep one memory and its identity. |
| “I teach ceramics too.” | Offer to combine a related quote with the old one. Show the proposed result before saving. |
| “I run at 8 am on weekdays.” | Match a known running routine with the same days. Ask before changing an approved routine. Keep a separate weekend routine. |
| “I no longer work on Atlas.” | Offer to retire the identified fact. Leave the original tasks and notes alone. |
| “Only this week I run in the evening.” | Offer an exception until the end of the local week. Keep the usual fact underneath. Avoid guessing an exact start or duration. |
| “Forget Atlas.” | Offer removal when River can resolve the memory. This does not erase original journal entries or separately pinned planning information. |
| “I stopped working on it.” with two plausible projects | Reject an ambiguous change. The dialogue prompt asks River to clarify. |

## How a proposal reaches Stream

The ordinary Stream request can return one optional memoryChange with action, prior and evidence. The app matches the full earlier quote to one indexed profile fact or an excerpt shown in the request. Raw database IDs stay on the device. Local checks reject unsupported evidence and expired or stale changes. A full, parseable correction of an approved routine can also produce a proposal without the optional model field.

Stream shows the earlier fact, the proposed wording when relevant, and a choice to accept or keep the original. Pending proposals live in the in-memory receipt. They expire after 24 hours at most and are never applied on relaunch. Approval rechecks the target, generation, version and time. Changes invalidate earlier conversation context. Retirement and forgetting both remove the current fact. There is no separate archive of retired profile facts.

Temporary exceptions are local excerpts. They end at the next calendar day or week boundary in the capture zone, or sooner if the source expires. They count toward the 60-excerpt limit. An exception can be ended early from conversation memory. New plans and schedule repairs respect the end date. Existing tasks, commitments and accepted plans are not silently rewritten.

## What to verify with real usage

- A model may omit a change, paraphrase the old quote or choose the wrong fact. Keep the confirmation step and test everyday speech, multiple projects and languages. English time and intent cues currently have the most local validation.
- A change to one fact does not search for every paraphrase across the journal. Explicitly pinned planning notes remain separate. Manually written profile prose without a matching indexed fact remains editable in profile review.
- One exception can suspend a usual routine. A broad phrase such as “evening” cannot reserve an exact block.
- SwiftData and local memory storage have separate writes. If writing a correction fails, check that older automatic planning excerpts and the visible memory still agree.

## Repeatable checks

Run the commands at the top of Checks/StreamMemoryChecks.swift and Checks/WeekScheduleChecks.swift. The former covers duplicate identity, scope, retirement, evidence, expiry, corrections, account changes and relaunch. The latter covers a one-day exception inside a longer plan.

For UI testing, use a fictional indexed project. Decline retirement and ask again. Confirm retirement, relaunch, then check the next request for the absence of that project in the profile. Test existing notes separately. For same-session testing, check that the earlier turn no longer appears in the model's recent exchanges after approval.

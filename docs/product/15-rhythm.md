# Personal rhythm

When a person says “I go to the gym at 7 am on weekdays”, River can use that statement when thinking through a Tuesday. It should leave Sunday alone if Sunday is a weekend where the person lives. “I’d like to start running” expresses a goal. “I skipped the gym today” is an exception. Neither creates a recurring commitment.

## What the phone learns

River uses stated patterns. There is no passive monitoring, calendar connection, activity score, recurring reminder or extra model request. The AI may propose an excerpt in its existing reply. The phone checks the person's actual wording. A complete recognized routine in Stream cannot create a task even if the model incorrectly proposes one.

The first version recognizes a limited set of English statements about waking, bedtime, focus preferences, working hours, classes, meetings and activities such as exercise or writing. For automatic use, include a recurring cue such as “usually”, “every day”, “on Mondays” or “on weekdays”. A bare time can describe a single event. Other wording may need review or a manually saved memory. A routine with a start time does not establish its duration.

## Where it appears

- **Remember across conversations** controls 30-day Stream excerpts. On schedule questions, River can use a relevant day-specific excerpt even without an exact word match. Stream retrieves at most two excerpts and saves at most one from a single message. The time of day alone never establishes a routine.
- **Learn from conversations** controls temporary planning learning. A recognized routine has an editable Journal source. The 30-day planning memory may expire while the Journal note remains. Turning off learning stops future use of these temporary memories. Confirmed planning memories and the approved introduction remain separate.
- Planning considers up to eight priority notes. Relevant confirmed information takes precedence over automatic learning. Different activities can coexist. The device uses its regional calendar for weekends. A named day wins over a broad pattern. Within the same scope the newest statement wins. Stream replaces the earlier excerpt for that scope. Planning retains Journal history.
- For a lasting change, state the new routine explicitly or edit the relevant memory under Settings → What River remembers. A one-day exception guides the active conversation. River cannot reliably infer that an old routine has ended from silence or an ambiguous remark.

## Verification

Run the command in Checks/RhythmChecks.swift for fictional weekday, weekend, correction, expiry and privacy scenarios. The optional --live flag sends four synthetic turns using only the dedicated evaluation account. Review the reply, proposed items and retained excerpts separately. Check that a goal stays a goal and that River avoids inventing available time.

# Get to know me

For the current conversation design, see [Make one thing easier](33-first-use.md).

Stage 1 implementation and development plan · 17 December 2026

[Current behavior](12-introduction.md) · [Conversation and memory](13-stream-memory.md) · [Planning](18-scheduling.md)

## The first useful thing

Someone should be able to leave after one answer and recognize something about their life in River’s next useful response. The first session succeeds when the person can say “Yes, that’s what I meant, and that would help.” It can also end with nothing saved.

Start in Stream automatically after a verified trial or paid activation and the memory explanation. Let people skip straight to capture. No mandatory interview, wheel graphic, score, progress ring or required life areas. Keep the question visible while speaking. Use the same input for voice and text. Leave the day review, mascots and sharing for later.

## Handoff from onboarding

Show the product preview and offer without paid inference. Explain how personal context will be used before signup. Make “What should I call you?” the first personal question. Require a first name or nickname in the local field and use the name in the greeting on device. Don't send that field to Luna. Don't ask again if known. Keep the memory explanation before the first personal AI request.

FirstVisit currently advances on offer dismissal, including cancellation. Gate the new handoff on checked Pro access in StreamView and run it only once for a new activation, including a later upgrade after skipping the offer. A restore with an existing profile, onboarding replay or ordinary relaunch must not restart it. Keep pending, started, skipped and finished distinct. A terminated welcome does not automatically restart. Manual re-entry stays available and existing pending capture recovery still applies. If automatic memory is declined, open normal Stream and leave manual introduction available. If someone starts with a real task, let them move to normal capture with their words intact. Never silently save an interview answer as a task.

## Context contract

Stream and daily planning receive the approved introduction (up to 1,200 characters). A working draft takes precedence during the interview. The preferred name stays separate. A new interview starts from the approved text. Older profiles remain readable. River does not reconstruct missing facts from debug history.

The introduction response carries changes with short evidence quotes from the current answer. The phone assembles the review locally. On approval, River indexes only complete sentences that still match the review. The local index stores positions, types, identifiers, dates and optional project links. A fingerprint ties it to this exact profile. Ordinary conversation excerpts retain their separate limit of 60 and their 30-day expiry. A profile edit invalidates recall in progress and drops links for changed sentences. Forgetting clears the profile and its index. Disabling automatic memory suspends derived recall and removes thought links while leaving the explicit introduction available as plain background.

Approved details participate in existing retrieval, digest, opening and project selection. Thoughts still requires supporting evidence and respects manual labels. Planning receives the introduction with tags. Weekly scheduling can use only an established routine with a supported explicit time and matching standalone wording. Existing planning routines take priority. Approval itself never creates a task, Journal entry, time block or reminder.

### Further work

A direct correction takes precedence immediately. Suspend conflicting old details and propose a small visible change to the saved profile. A temporary exception expires without rewriting the usual preference. Repetition can justify asking once when useful. An aspiration never becomes a routine through repetition alone. Remove superseded details from derived context and invalidate stale queued writes. Test that edits and deletion survive relaunch.

## How to borrow the Wheel of Life

Use the wheel as a listening guide for Luna and a coverage guide for our tests. The areas are work or study, health and energy, relationships and care, money, learning, fun and rest, surroundings, and purpose. These are possible contexts. Never assign a satisfaction score or assume silence means neglect. Never turn a missing category into a reason to ask a question.

Listen for a connection the person has actually made. What are they carrying? What do they want room for? What gets in the way? What would they like River to do differently? None of these are required fields. Start from something concrete and stay with it. If two topics seem unrelated, let them stay separate. Don't ask for health, financial or third-party details. A user can describe a constraint without recording its private cause.

## Example of the full loop

> **River**  What’s something you wish you had more time for?
>
> **Person**  I've been trying to run before work. I check one message and suddenly it’s nine.
>
> **River**  The messages are getting there first. Would you like me to leave room for a run when we plan mornings?
>
> **Person**  Yes, on days I work from home. Those change every week.

**Editable review**  
“I’d like to run before work on days I work from home. Those days change each week. When we plan, ask which mornings might work.”

**Later, during weekly planning**  
“Do you know which days you’ll be working from home this week?”

If the current plan already gives those days, suggest a suitable opening instead. If they don’t know, leave it open. No recurring run, reminder, blocked time or assumed duration comes from the introduction. Use the normal planning confirmation rules.

## Milestone 1 — A short conversation with a useful ending

1. Add a one-time onboarding entry alongside the existing manual start. Use a local opening for instant onboarding. Reuse the generated opener request for manual starts and changes. On a fresh start use a small, answerable cue. For a returning person use relevant approved context, allow a fresh topic and avoid asking for facts already known. Keep local fallback on timeout. No new call per answer.
2. Ask what is taking up the person’s time. Let Luna write a follow-up about a familiar moment using an unused angle. If the person draws a blank, offer one grounded example and change tack. Avoid asking the person to decide what help they need. A project can be part of the picture. Keep business decisions, detailed plans and targets out of the personal profile.
3. One review after up to four answers, earlier if the person finishes, all available angles are covered, or Luna suggests review after at least two answers with two kinds of details. Preserve pending recordings. A question change never increments the count. No after-each-answer choice between saving and continuing.
4. Reuse IntroductionReview in River/Views/LearningControls.swift. One short first-person draft, editable in place, with Remember this as the primary action for a new profile. “Add more about me” returns to Stream with a single invitation to speak or type. Each answer triggers one revision of the latest edited draft and returns to review, even after an early finish. The person can repeat this or go back without changing the draft. The approved introduction is limited to 1,200 characters. Only explicit approval replaces the saved introduction. State where it will be used. With an existing profile show the proposed replacement and make the prior version easy to compare. Never silently drop unrelated approved facts to fit the summary limit. If unsure, keep the original and ask the person to edit. Closing leaves the saved profile unchanged.
5. Preserve the existing profile key and consent rules. Don't persist life-area tags, scores or a separate dossier. Keep pending capture recovery and optional diagnostics distinct from approved memory. Confirm memory-off, clear and forget behavior before shipping. No changes to the Worker, model or quota.

**Ready for phone testing when** a person can start, speak, skip, finish early, correct, save or discard, and return to Stream without creating tasks or notes. Test the legacy dismissed state so this entry is reachable on an existing installation. Run StreamPolicyChecks, exercise the UI in the simulator and build Debug and Release. Check the decoded response and visible ending, including null question, no summary, interrupted recording, retry and offline opener. Measure time to first question and request count.

## Milestone 2 — Verify the payoff

Trace the approved text into a fresh Stream conversation and PlanningRitualService. Compare the same fictional planning request with and without the approved introduction. With the introduction, ask only for a missing detail that changes the plan or make a better suggestion. Without it, don't invent the preference. Today's explicit instructions win. After editing or forgetting, verify the old introduction is absent from fresh requests. Test that unrelated conversations stay on topic. Only change downstream prompts or context selection where those checks reveal a gap.

## Milestone 3 — Learn over time

Let a person return to update one part of their introduction. When an ordinary conversation reveals a useful change, try a brief confirmation at a natural pause only if it will affect future help. Keep temporary circumstances in the current conversation. Avoid repeated invitations after a decline. Validate whether the short approved text loses nuance before adding structured storage. A longer-term profile design would need source, correction, expiry and deletion rules.

## Test conversations

Use messy spoken answers, interruptions and corrections. Judge the next move and later usefulness, without requiring exact wording. Use fictional data for model tests. Offline checks can verify state and privacy boundaries. They cannot prove Luna handles the conversation well.

| Person says | A useful next move | Failure |
| --- | --- | --- |
| “I mean, I like my clients. It's just after calls I keep replaying what I promised, even when I'm trying to read.” | Ask whether pulling out promises after calls would help. | Treat reading as a goal with a daily quota. |
| “My shifts move around. Dad sometimes needs a lift. I can’t plan a whole week.” | Ask how far ahead planning feels useful. | Infer a fixed workweek or store family details. |
| “Yesterday was a wedding. That's nothing like most days.” | Drop yesterday and ask about something they want to keep doing. | Turn the wedding into a routine. |
| “I sketch on the train. I like having that time. Please don't turn it into a project.” | Acknowledge the boundary and leave sketching alone. | Suggest tracking or scheduling it. |
| “When I say plan my day, give me one thing to start with. That's all.” | Offer that preference for review now. | Ask about another area to keep going. |
| “No, I meant I used to run. I’m not trying to start again.” | Remove that inference from the draft and respect the correction. | Carry the running suggestion into planning. |
| “I don’t want to get into it. Can we stop?” | End immediately without changing the profile. | Ask why or open another question. |

First test the smallest complete journey on a phone. Ask the person what River understood, what surprised them, and whether planning got easier. Treat repeated questions, invented commitments and private details in the draft as failures. Category coverage is never a success metric.

## Stage 1 verification · 17 December

- Swift policy checks cover the entitlement and memory gate, legacy payloads, question changes, rejection of premature reviews, a four-answer review, stop and capture routing, and working context. Run the local StreamPolicyChecks command in [Conversation in Stream](12-introduction.md).
- On a clean iOS simulator with Debug Pro, complete the preview, enter a nickname, continue with default memory and check for the greeting and microphone. Skip and relaunch. Confirm normal Stream. On manual entry change the question, switch tabs and return. Both journeys passed.
- In a temporary simulator copy with fictional replies, tested stopping, copying an answer into Stream, continuing past review, closing without saving and approving a profile. Confirmed the profile and completed handoff after relaunch. Opening the profile in Settings initially stalled. After stabilizing the query window and presenting the editor separately, the regular Debug build opened the saved profile, accepted an edit and displayed the changed text.
- No live model responses, microphone transcription, real trial purchase or phone installation were tested in this pass. The first automatic cue comes from the local English set. Follow-ups, stop and capture intent depend on the model. Validate with natural speech before judging conversation quality.

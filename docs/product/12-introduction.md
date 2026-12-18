# Conversation in Stream

**17 December 2026 · iOS development build**

People can use the same mic to think out loud, ask for a different perspective, describe a hard day or make a commitment. River should respond to the person first. Sometimes the only useful outcome is the conversation itself.

## One turn

The Pro Stream composer sends the latest message to the private Worker with up to four completed exchanges from the open thread, each less than 15 minutes old. Previous turns are capped at 900 characters from the person and 500 from River. The optional, explicitly accepted introduction goes with the request. Closing the thread starts fresh. The person can reopen a recent result to continue. No general Journal search occurs. Ordinary conversation previews are temporary. Pending submissions retain recovery files and debug history remains separately opt-in.

The model responds in the speaker's language. It can explore an alternative, ask a question, listen, give advice or request planning. Every interactive turn can carry both a reply and proposals for Flow or Journal. The app checks that each proposed task cites text in the newest message and each note quotes it. Matching text is evidence, not a guarantee of correct interpretation. A plain-text response has no write authority. A direct conversational question returned as its own idea can be discarded. Scheduling still belongs to the reminder policy. A new task remains visible. Details of saved notes, including memory controls, expand in place.

When someone explicitly wants to plan the day, Stream hands off to its existing planning session. The planning, unblocking, shortcut and free manual task paths still have their own logic. The regular conversation cannot edit existing tasks. The model should explain when the person needs to make that change.

## Getting acquainted

A new visitor enters a first name or nickname after the tour. Blank input cannot advance. Use the name locally in the greeting. The memory screen explains personalization and AI context. Continue enables it by default. Users can turn off automatic learning under Settings → What River remembers. Preserve an existing off choice. A separate, explicitly approved introduction remains editable there.

With Pro access and memory enabled, a new welcome starts in Stream. The opening asks what’s been taking up their time lately. It assumes neither employment nor caregiving. It requires no model request. Users can skip it. An existing approved introduction or hidden entry prevents automatic restart.

For a manual start or question change, a short request asks for one question in the device’s preferred language. It uses a rotating conversational angle, the approved introduction or current draft, the last five questions from this session and at most one broad topic label from eligible Stream memory. It doesn't send the memory excerpts or open tasks for the opener. A cold start has no personal details to build on.

Ask something else switches direction without adding an answer. Each manual start or switch can make one extra authenticated model call. The waveform moves while waiting. If the request fails, times out or returns an unusable question, River selects a local cue. The device keeps an angle number and a digest of the last opener to reduce repetition. A pending recording carries the actual question on screen. Older recordings keep their original wording.

The question stays visible during recording. Switching tabs keeps the active question. Finishing after an answer opens review when there's a draft. Starting the introduction no longer hides its entry point. Use the × to hide it, or restore it in Settings → What River remembers.

Each reply asks Luna for one observation or direct answer and one short question in the person’s language. River sends the current draft, recent exchanges and available topics. Luna writes the wording. The question should connect a detail to an everyday moment that is easy to picture. River falls back to a local question if the topic is unavailable, the question repeats, or the wording fails basic checks. English checks reject broad requests to identify support needs or find more time. No extra model request is needed.

The same response proposes evidence-backed updates to the private draft. Keep distinct interests and preferences. Treat a wish as a goal and reserve project for an active undertaking. For clear first-person English answers, local checks can correct a mistaken label or recover a preference or goal that was omitted entirely. The fallback keeps the original wording. It avoids uncertain statements, questions and common privacy signals. A correction identifies the exact previous sentence. Omitting an existing detail leaves it in the draft. The quote check verifies the source string. People review the meaning before approval.

The interview ends after at most four guided answers. Luna can suggest review after at least two answers with at least two kinds of details. People can finish earlier. River also ends when there are no remaining topics. A question change does not count as an answer. If the last answer includes a question, the reply appears above the draft. There is no Keep talking loop. An explicit stop response ends the interview. A capture response offers to copy the original words to the normal composer for separate confirmation. One busy day is weak evidence of a pattern. An experiment should stay an experiment. Get curious about competing priorities, roles and where help would matter. Never probe for sensitive details. The prompt asks the model to omit them from the summary. That filter is fallible.

This path creates no Journal entries, tasks or reminders. Finish brings up the editable summary without another model call. The person can also close it. Only an explicit tap on Remember this or Replace my introduction persists a profile on this device. It is sent to AI for Stream and daily planning. It can be edited or forgotten in Settings under What River remembers. Approval also indexes matching sentences for recall, project connections in Thoughts and planning. The index contains positions in the approved text and a fingerprint. Edited sentences lose their old tags. Untagged text remains in the profile. See [the context contract](26-get-to-know-me.md#context-contract). Saving or closing the introduction removes its completed preview chain. It does not erase pending recovery files or separately enabled debug history. In-memory edits survive tab switches but not termination. Ordinary conversational learning follows the unified memory choice, evidence rules and expiry. Long-term inference across all conversations remains future work.

## Verify

Use the dedicated development account. Never substitute a phone code. The live test requires explicit --live and sends only fictional conversations. Create an empty results directory outside Git before running the commands.

```sh
swiftc River/Models/DailyRhythm.swift River/Models/StreamPolicy.swift Checks/ConversationEval.swift -o /tmp/river-eval
/tmp/river-eval --live /tmp/river-results
/tmp/river-eval --replay /tmp/river-results
swiftc River/Models/DailyRhythm.swift River/Models/StreamPolicy.swift Checks/StreamPolicyChecks.swift -o /tmp/river-policy && /tmp/river-policy
```

The first full run took 1.7–4.9 seconds per text request. One response treated a follow-up question as an idea. All ten recorded responses routed as expected after the local question check. This is regression coverage on the same sample. It does not estimate general accuracy. The older IntroductionCases and IntroductionScore fixtures describe the retired topic picker only.

Next tests should vary the speakers and conversational histories, especially interruptions, voice transcription errors, contradictory preferences, multiple deadlines, language changes, sensitive information, unsolicited advice and responses after long pauses. Score the quality of the actual answer as well as routing, memory, latency and cost.

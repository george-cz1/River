# River product direction

For current work see the [shared brief](river-handoff.md), [decisions](decisions.md) and [roadmap](roadmap.md).

**15 December 2026 · Working product decisions for the redesign**

**Free your mind.** So you can get back in the flow.

Use [How can River help?](32-how-can-river-help.md) for the capability inventory and [Get to Know Me](33-first-use.md) for the earlier profile interview.

[River’s Guided Mind Dump](34-guided-mind-dump.md) covers the first conversation. Decisions about later conversations are deferred until the first experience has been tested and refined. The first iPhone implementation is ready for testing.

[Who decides what River says?](35-conversation-audit.md) traces the first conversation and shared controls, with an offline replay.

Start with the [brand voice and AI persona](08-brand-voice.md) for positioning, language and conversation examples.

| Read | Use it to decide |
| --- | --- |
| [1. Who River is for](01-customer.md) | Whose daily, weekly and monthly habits to design around, and which assumptions to test. |
| [2. The customer journey](02-journey.md) | What someone can try before paying, what the three-day trial needs to prove, and what brings them back. |
| [3. Product intelligence](03-intelligence.md) | When to remember, ask, schedule, resurface in the app or stay quiet. Includes delivery and release checks. |
| [4. Intelligence architecture](04-architecture.md) | How a capture becomes linked records, a realistic plan and a verifiable reminder. Includes implementation order and failure cases. |
| [5. How River gets to know someone](05-memory.md) | What to ask on day one, how to learn from conversation, what to forget and how to test the cost and usefulness of memory by day 30. |
| [6. One conversation in Stream](06-conversation.md) | How River plans the whole day, handles a changing backlog and decides when to stop. Includes [five prototype journeys](conversation-journeys.md). |
| [7. First visit research](07-onboarding.md) | Try the [first visit](onboarding.html) from a messy thought to a timely reminder and a personal planning question. |
| [Planning quality and cost](09-planning-evaluation.md) | Compare actual planning replies, decisions and the Worker’s estimated cost for fictional examples. |
| [When should River ask again?](10-follow-through.md) | Decide which commitments deserve a second reminder, how to ask and when to stop. |
| [What does River need to tell me?](11-ui-audit.md) | Review what people see after Send, which AI results are hidden and where clearer feedback would help. |

[Try the unified Stream prototype](stream.html) · Choose any of the five journeys. Tap suggested replies, drag the wave, or type an interruption. The microphone previews a fictional reply. The prototype works offline and makes no real changes to River.

[Try the interactive example](walkthrough.html) in a browser. Choose Wednesday at 9 am, then send the proposal early. Replay with notifications off or an offline capture. The example uses fictional data and makes no network requests.

## First product test

Ask a participant to imagine leaving a meeting. They have promised a proposal by Friday and had a passing idea for a podcast. Can they put both down in one breath, choose when the proposal should return and walk away knowing exactly what will happen?

Run the same story in a free scripted demonstration and, after verified activation, with a real capture. Compare what the participant expects with what the device schedules. Test finishing early. The absence of an obsolete alert matters as much as a timely one.

## How routines fit

Protect the time people already use. Help them find room for a change they want to make. Remember the plan, ask before offering accountability, and let people decide whether to explore patterns later. Keep this within Stream, Flow and Journal. A dedicated habit tab, streaks and scores are outside the initial scope.

See [Arjun's week](02-journey.md#making-room-for-a-run) and the [rules for planning around routines](03-intelligence.md#planning-around-routines).

## Decision status

- **Agreed direction.** Paid product, zero paid AI calls before activation, guided first capture, a profile that grows through conversation with user control, proactive reminder detection and clarification when timing is uncertain.
- **Proposals to test.** Initial audience, three-day trial, permission timing, example scripts, automatic reminder rules and a single delivery device.
- **Open decisions.** Subscription price, allowance by plan, whether a longer trial demonstrates more value, and when cross-device scheduling is trustworthy enough to ship.

These briefs describe intended behaviour. The [implementation baseline](03-intelligence.md#where-the-redesign-stands) separates existing code from future work. The earlier [redesign specification](../superpowers/specs/2026-12-07-river-redesign-design.md) remains historical context.

[12. Conversation in Stream](12-introduction.md) covers thinking together, background organization, the introduction and evaluation.

[13. Remembering a conversation](13-stream-memory.md) describes opt-in continuity across sessions and how to verify it.

[14. Time in Stream and planning](14-time.md) covers local time, delayed messages, upcoming commitments and privacy.

[15. Personal rhythm](15-rhythm.md) describes how stated routines and preferences inform conversations and planning.

[16. Openings and user feedback](16-opening-and-feedback.md) covers quiet periods, local question selection and opt-in testing.

[Project goals and linked steps](17-projects.md) describes how Stream keeps a deadline and minimum durations together in Flow.

[Planning ahead](18-scheduling.md) explains availability, draft schedules and unscheduled work.

[Semantic recall](19-semantic-recall.md) covers the on-device debug comparison and the five-user replay.

[Subject connections](20-subject-recall.md) describes how the debug comparison finds related excerpts and handles competing subjects.

[Memory summary](21-memory-summary.md) covers the debug preview, source history and uncertainty around changed decisions.

[AI-assisted memory review](22-recall-review.md) covers the manual Luna selector, safeguards and evaluation.

[Automatic recall in Stream](23-private-stream-recall.md) describes the four-stage conversation path and how to test it.

[Shared subjects](24-shared-subjects.md) describes how a saved subject can help find linked work across Thoughts, Flow, Stream and daily planning.

[Finding the project behind a thought](25-project-inference.md) explains automatic grouping, ambiguity, the optional model clue and how memory controls affect a suggestion.

[Get to know me](26-get-to-know-me.md) proposes a short introduction guided by the Wheel of Life and a way to verify its effect on planning.

[Memory architecture](27-memory-architecture.md) covers the research and design for conversation continuity and long-term memory.

[Memory evolution](28-memory-evolution.md) describes corrections, temporary exceptions, approval and the checks for Stage 2.

[Stream retrieval audit](29-retrieval-audit.md) compares automatic selection with manual review and records the Stage 3 changes.

[Stream context audit](30-stream-context.md) describes the request Luna receives, the role of each field and the offline checks.

[Proactive follow-ups](31-proactive-follow-ups.md) covers the Stage 5 audit, local invitation rules, read-only task replies and remaining device checks.

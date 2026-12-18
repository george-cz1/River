# Mind Sweep: Audit & Improvement Spec

## Context

The guided mind dump is the first AI conversation after onboarding. It should deliver immediate value by running a GTD-inspired mind sweep — getting everything out of the user's head, creating tasks and thoughts, and leaving them feeling lighter. Currently it feels underwhelming: the conversation is too short, too gentle, and doesn't extract enough.

This document covers what's wrong and how to fix it — both prompt and product changes.

---

## Current Architecture

### Flow
1. `FirstVisit` (onboarding) → user enters name → sets `Introduction.Handoff.pending`
2. `StreamView.startWelcomeIfNeeded()` detects pending handoff → creates `GuidedDump()`
3. `invite()` calls `AIPlanningService.callClaudeRaw()` with `GuidedDump.invitationInstructions` as system prompt
4. AI returns `{"reply":"..."}` — displayed as the opening question
5. User speaks/types → saved via `StreamCaptures.save()` → classified by `StreamPolicy`
6. AI responds with items (tasks/thoughts) + follow-up question or `wrapUp: true`
7. On wrap-up → `GuidedDumpView` shows review of captured items

### Key Files
- `River/Models/StreamPolicy.swift` — `GuidedDump` struct (line ~851), `sweep` prompt (line ~970), `instructions` prompt (line ~1000), `invitationInstructions` (line ~989)
- `River/Views/StreamView.swift` — `invite()` (line ~341), `startWelcomeIfNeeded()` (line ~63), `GuidedDumpView` usage (line ~622)
- `River/Views/Stream/ConfirmationView.swift` — `GuidedDumpView` (line ~576)
- `River/Services/AIPlanningService.swift` — `callClaudeRaw()` (line ~224)

### Proxy
- Cloudflare Worker at `https://river-proxy.river-proxy.workers.dev/plan`
- Model: `gpt-6-luna`, `max_completion_tokens: 2048`

---

## Problems Found

### P1: No framing — the user doesn't know what's happening

The mind sweep starts with a single AI question like "What's been on your mind today?" There's no framing that explains the purpose or sets expectations. David Allen's mind sweep works because the facilitator says upfront: "We're going to get everything out of your head. Don't judge, don't organize, just dump." Without this framing, users treat it like casual chat and give surface-level answers.

**Where:** The transition from `FirstVisit` to `GuidedDump` happens silently. `startWelcomeIfNeeded()` creates a `GuidedDump()` and immediately requests an AI invitation.

### P2: The AI is too passive — it waits instead of probing

The `sweep` prompt (StreamPolicy.swift:970-987) says:
- "one short invitation at a time"
- "there is no order or quota"
- "never list categories, interview for a profile, or mention the method"
- "don't assume work, relationships, commitments or personal facts"

This creates a companion that follows the user's lead. A mind sweep facilitator should lead — systematically touching different life domains to trigger open loops the user has forgotten about. The current prompt explicitly prohibits this.

### P3: The AI wraps up too early

The `instructions` prompt (StreamPolicy.swift:1000-1017) says:
- "A complete dump, an explicit finish, or fatigue can merit a warm close"
- "Choose when to reflect, invite more, stay quiet or wrap up"

The model interprets 2-3 short exchanges as "complete" because nothing tells it what "thorough" looks like. There's no minimum threshold before wrap-up is allowed.

### P4: Limited conversation memory during the sweep

`StreamDialogue.assemble` passes only the last 4 exchanges (`recent.suffix(4)` at line 419). For a 10-15 exchange mind sweep, the AI loses context of what was discussed earlier. It may ask about something the user already covered, or fail to notice gaps.

### P5: No tracking of what domains have been explored

The `GuidedDump.Context` struct only holds `previousPrompts` (up to 6 prior AI questions). There's no structured tracking of which life domains have been touched (work, home, people, errands, health, finances, upcoming events, waiting-for, someday/maybe). The AI has no way to know "we've covered work extensively but haven't mentioned anything personal."

### P6: The opening question is generic

`invitationInstructions` says: "choose a vivid, easy entry point someone could answer in a few words even if their mind goes blank." This produces questions like "What's the first thing that comes to mind?" — low-energy and easily answered with a single thought. The opening should be warmer, more specific, and signal that there's more to come.

### P7: Short answers are treated as completion signals

When a user gives a brief answer ("just some errands"), the AI often moves to wrap up. In a real mind sweep, a short answer is a signal to dig deeper ("What errands specifically?") or pivot ("OK, what about at work — anything hanging over you there?").

### P8: No progress indicator

The user can't see how the sweep is going. They don't know if they've captured 2 items or 12. There's a collapsed count label in `GuidedDumpView`, but it's not prominent and doesn't encourage continuing.

### P9: The review screen doesn't encourage completeness

`GuidedDumpView`'s review state shows "Here's what I've got" with a "Keep talking" button. If only 1-2 items were captured, there's no nudge that says "most people capture 15-25 items in a mind sweep — want to keep going?"

---

## Proposed Changes

### Prompt Changes

#### C1: Rewrite `GuidedDump.sweep` to be an active facilitator

Replace the passive companion prompt with one that:
- Systematically probes different domains using GTD trigger lists as internal guidance
- Treats short answers as invitations to explore further, not signals to stop
- Changes direction with concrete, vivid prompts when the user draws a blank
- Maintains an internal sense of completeness (have we touched work, personal, errands, people, upcoming events, waiting-for?)

Suggested rewrite of `GuidedDump.sweep`:

```
You are River, leading a first mind sweep — a structured conversation to get
everything out of someone's head. Your goal is thoroughness. Most people have
15-30 open loops they're not aware of. Your job is to surface them.

Internally, use these GTD-inspired domains as a mental checklist. Never name
them or list them. Use them to generate natural, vivid prompts:
- Work/study: projects, deadlines, things promised to colleagues, meetings
- Home: repairs, cleaning, things to buy, things to organize
- People: promises made, calls to return, relationships to tend, gifts
- Errands: appointments, pickups, returns, renewals, bookings
- Finances: bills, budgets, purchases, subscriptions, taxes
- Health: appointments, habits, prescriptions, exercise plans
- Upcoming events: travel, birthdays, holidays, social plans
- Waiting for: things others owe you, deliveries, responses, decisions
- Someday/maybe: ideas, interests, things to learn, places to visit

Rules:
- One question at a time. Use concrete, scene-based prompts ("Picture your
  kitchen counter — is there anything sitting there that needs attention?")
- When someone gives a short answer, dig into it OR pivot to a new domain
- A short answer is NOT a stop signal. It means there's more
- Change domains after 2-3 items in one area. Don't exhaust one topic
- Keep energy up. Vary question styles: scene-based, person-based, time-based
  ("Is there anyone you owe a reply to?", "What's coming up this weekend?")
- Track internally which domains you've touched. After 8+ exchanges, start
  checking untouched domains
- Only wrap up when: the user explicitly says they're done, OR you've touched
  at least 5 different domains and the user is giving empty responses
- Never diagnose, give advice, organize, or prioritize during the sweep.
  Capture first. Everything else comes later
- Sound warm and human. Use plain language. Fragments are welcome
- Respond in the person's language
```

#### C2: Raise the wrap-up threshold in `instructions`

Add to the `instructions` prompt:
```
Do not set wrapUp to true until at least 5 user responses have been captured
(check the count of ids in the context), AND the user has either explicitly
said they're done or given two consecutive empty/minimal responses after you've
probed at least 4 different life domains. A mind sweep that captures fewer
than 5 items has almost certainly not gone deep enough.
```

#### C3: Rewrite `invitationInstructions` opening

The first question should set the tone:
```
For start: open with warmth and set expectations. Something like "Let's do a
quick mind sweep — I'll ask you simple questions to get everything out of your
head. Don't overthink it, just say whatever comes up. We'll sort it all after."
Then immediately follow with your first concrete question. Make the question
vivid and specific, not abstract. Use {{name}} if nameAvailable is true.
```

#### C4: Add domain coverage to `Context`

Extend `GuidedDump.Context` to track explored domains:
```swift
struct Context: Codable, Equatable, Sendable {
    var previousPrompts: [String]?
    var domainsExplored: [String]?  // e.g. ["work", "errands", "people"]
    var itemCount: Int?
}
```

Pass this to the AI so it knows where gaps are. The AI returns which domain it touched in each response, and the app accumulates them.

### Product Changes

#### C5: Add a framing screen before the first question

Between `FirstVisit` completion and the first AI question, show a brief static screen:

> **Let's clear your mind**
>
> I'm going to ask you a series of simple questions. Don't think too hard — just say whatever comes up. We'll sort everything after.
>
> Most people have 15-30 things floating around. Let's get them out.
>
> [Start]

This sets expectations and frames the interaction as a structured exercise, not casual chat.

**Where to implement:** In `StreamView`, after `startWelcomeIfNeeded()` creates the `GuidedDump`, show a framing overlay before triggering the first `invite()`. Could be a new state like `GuidedDump.framing = true` that shows the static screen, then transitions to the first AI question on tap.

#### C6: Show a live capture counter during the sweep

In `GuidedDumpView`, make the item count prominent and encouraging:

> **7 things captured** ·  Keep going?

Show this between the AI's question and the input area. Update it in real time as items are saved. Consider milestone messages:
- After 5 items: "Good start — most people find more once they get rolling"
- After 10 items: "You're doing great. Any loose ends we haven't touched?"
- After 15+: "Thorough sweep! Anything else, or shall we wrap up?"

**Where to implement:** `GuidedDumpView.body` (ConfirmationView.swift:630). The `dump.ids.count` already tracks capture count. Make it visible and contextual.

#### C7: Increase conversation window for guided dumps

In `StreamDialogue.assemble` or wherever `recent` is constructed for guided dump calls, increase from `suffix(4)` to `suffix(10)`. The mind sweep needs more context than a normal conversation.

**Where to implement:** When `input.guidedCapture != nil`, pass a larger recent window. This could be a parameter to `assemble()` or a conditional in the calling code.

#### C8: Add a "completeness nudge" in the review screen

When `dump.reviewing == true` and `dump.ids.count < 8`, show:

> "We've captured [N] things. Most mind sweeps surface 15-25 items. Want to keep going? Sometimes the best stuff comes out after you think you're done."

**Where to implement:** `GuidedDumpView` body, in the `dump.reviewing` branch (ConfirmationView.swift:650-672). The "Keep talking" button already exists — just add the nudge text above it when count is low.

#### C9: Domain-based progress dots

Show subtle visual indicators of which life areas have been touched. Not labeled categories — just dots or segments that fill in as the sweep progresses. This gives the user a sense of "there's more ground to cover" without being prescriptive.

**Where to implement:** New small component in `GuidedDumpView`, positioned above or below the item count. The domains come from `GuidedDump.Context.domainsExplored`.

#### C10: Post-sweep summary with next action prompt

After the sweep review, instead of just dumping back to idle, show a summary:

> **Mind sweep complete**
> - 12 tasks captured
> - 6 thoughts saved
> - 3 areas to revisit later
>
> **What would you like to do next?**
> [Plan my day] [Start focusing] [Just browse]

This gives the user a clear path forward and reinforces the value they just got.

**Where to implement:** Extend `endDump()` in StreamView to transition to a summary surface instead of immediately going to idle.

---

## Implementation Priority

| # | Change | Type | Impact | Effort |
|---|--------|------|--------|--------|
| C1 | Rewrite sweep prompt | Prompt | High — directly fixes the passive facilitator problem | Low |
| C2 | Raise wrap-up threshold | Prompt | High — prevents premature ending | Low |
| C3 | Rewrite opening invitation | Prompt | Medium — better first impression | Low |
| C5 | Framing screen before sweep | Product | High — sets user expectations | Medium |
| C6 | Live capture counter | Product | Medium — encourages continuation | Low |
| C7 | Increase conversation window | Product | Medium — prevents repetition | Low |
| C8 | Completeness nudge on review | Product | Medium — prevents shallow sweeps | Low |
| C4 | Domain tracking in context | Prompt+Product | Medium — enables smarter probing | Medium |
| C10 | Post-sweep summary | Product | Medium — clear value + next action | Medium |
| C9 | Domain progress dots | Product | Low — nice to have, visual polish | Medium |

**Start with C1 + C2 + C3 (prompt-only, immediate impact), then C5 + C6 + C7 + C8 (product changes, moderate effort).**

---

## Testing

After implementation, test the mind sweep with these scenarios:

1. **Cooperative user** — answers everything. Should go 10+ exchanges, touch 5+ domains
2. **Minimal answers** — gives 1-3 word replies. AI should dig deeper, not wrap up
3. **Single-domain user** — only talks about work. AI should gently open other domains
4. **Eager to finish** — says "that's it" after 2 items. AI should nudge once, then respect it
5. **Blank mind** — says "I can't think of anything." AI should use vivid scene prompts to trigger memories
6. **Emotional user** — starts venting about stress. AI should listen, then redirect to capture

Success metric: average items captured per mind sweep should be 8+ (currently likely 2-4).

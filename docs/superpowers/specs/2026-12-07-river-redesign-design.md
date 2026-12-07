# River Redesign: Productivity for the Restless Mind

## Intent and Why

River is a Pomodoro focus timer and task manager for iOS, macOS, and watchOS. It works, but it's positioned as a task manager — you land on a task list, you plan tasks, you focus on tasks. The founder wants to reposition it as a **mind buffer**: a trusted place to offload everything in your head so your brain can stop carrying it. The core promise shifts from "get more done" to "stop carrying it." Getting things done is a consequence, not the pitch.

The target user has a restless mind — ADHD or ADHD-adjacent patterns: racing thoughts, difficulty holding a mental queue, intrusive thoughts during focus, brain fog, and the constant feeling of "I'm forgetting something." River should be the external system their brain can trust.

## Goals

1. **Calm first, then clarity.** Opening River should settle you before it orients you. No task list on launch.
2. **Dump anywhere, anytime.** Thought capture must be available from every surface in the iOS ecosystem — Siri, Lock Screen, Watch, Dynamic Island, Action Button — not just inside the app.
3. **AI that knows what to do.** The AI classifies every thought (task, idea, worry, reflection, reminder, decision, gratitude, venting) and routes it — tasks to the focus queue, everything else to the journal stream. The user never sorts.
4. **The journal is load-bearing.** Non-actionable thoughts need a home. Without one, they stay in cognitive limbo — captured but not resolved. The journal stream gives them a home so the brain can release them.
5. **No new anxiety.** No unread counts, no streaks, no guilt. The journal is a river you dip into, not an inbox you process.

## Non-Goals

- River is not a full journaling app (no rich text, photos, or media attachments in v1).
- River is not a calendar or scheduling tool (reminders are captured but not scheduled in v1 — the smart reminder system is a future feature).
- River is not trying to replace Notes, Notion, or a second brain. It captures and releases. Deep organization happens elsewhere.
- No Android, no web. iOS ecosystem only.

## Anti-Goals (What Would Make This a Failure)

- The app feels like another inbox to manage.
- The user has to categorize, organize, or process anything themselves.
- The design feels cluttered, noisy, or stressful.
- Quick capture takes more than 5 seconds from any surface.
- The journal shows counts, badges, or unread indicators.
- The AI classification is wrong often enough that the user stops trusting it.

## Constraints

- **Existing codebase.** River has a working iOS app, macOS menu bar app, and watchOS companion. The services layer (FocusTimerService, LiveActivityService, SessionHistoryService, WatchConnectivityService, PurchaseManager, CloudSettingsManager, AppBlockingService) is solid and stays. The views get reshaped.
- **XcodeGen.** Project configuration lives in `project.yml`. All target/scheme changes go there, then `xcodegen generate`.
- **Swift 6.0 strict concurrency.** Services are `@Observable @MainActor`. Cross-target shared code must compile for all platforms with `#if os()` guards.
- **SwiftData + CloudKit.** Existing models (FocusTask, DeletedTask, SessionRecord) sync via iCloud. New models must follow the same pattern (all properties optional or defaulted for CloudKit compatibility).
- **App Group** `group.com.george.evolve` for cross-process state (app ↔ widget ↔ extensions).
- **Pro tier gating.** Everyone sees the stream as the home screen. Free users can manually add tasks and use the focus timer. AI features (voice/text brain dump with classification, unblock mode, journal stream, task breakdown) are gated behind Pro. Free users who tap the mic hit a Pro gate — the stream doubles as the conversion funnel. Free users can still manually add tasks via a secondary "+" path.
- **AI backend.** The existing AIPlanningService uses a server proxy for Claude Haiku (planning) and OpenAI Whisper (transcription). The expanded classification prompt will use the same pipeline. No on-device AI in v1.
- **iOS 17.0+** minimum deployment target.

## Approaches Considered

### Approach A: Reshape from Inside (Selected)

Keep the existing codebase and reshape it. The Plan tab becomes the stream. The Today tab becomes the focus queue. The tab bar is removed in favor of a single-surface design that transforms between states. The journal stream is a new SwiftData-backed view. The AI prompt expands from "dump → tasks" to "dump → classify 8 types." Entry points (Siri, widget, Watch capture) are added as independent features.

**Why chosen:** The services layer is the hard part and it's solid. Views are cheap to reshape in SwiftUI. The tab → single surface is a navigation change, not an architecture change. Delivers the vision fastest.

### Approach B: Fresh UI Shell, Existing Services

Build a new UI layer from scratch, wire to existing services. Clean design from the ground up but more upfront work and risk of regressions in timer/Live Activity/Watch behavior. Rejected: marginal design benefit doesn't justify the rework and regression risk.

### Approach C: Incremental Feature-by-Feature

Add capabilities one at a time, do the navigation overhaul last. Lowest risk per step, but the product doesn't feel like River until the end. Rejected: the founder wants to use the app, and motivation matters. The vision should come alive early.

## The Product: Three Layers

### 1. The Stream (Input Layer)

The stream is the front door of River. When you open the app, you see "What's on your mind?" with a mic button and a text option. No task list. No navigation. Just a calm invitation to offload.

**Receive mode:** You speak or type. The AI classifies the dump into two streams:

*Tasks (→ focus queue):*
- Each task gets a time estimate and a concrete verb title
- All tasks are presented as-is — single actions and big projects alike. The AI does not break anything down automatically at dump time. The goal is release, not planning.
- The user sees a lightweight approval screen: a list of proposed tasks (title, estimated size), with approve/reject per task and an "approve all" shortcut. Inline title editing is available but not required.
- Journal items (below) are sorted automatically with no approval needed.

*Non-actionable thoughts (→ journal stream):*
- **Reminders** → stored with extracted date/time, surfaced later (v1: captured and tagged; v2: smart reminders)
- **Ideas** → journal stream, gold dot
- **Worries** → journal stream, soft red dot
- **Reflections** → journal stream, purple dot
- **Gratitude** → journal stream, green dot
- **Venting** → journal stream, grey dot (acknowledged, stored, no further action)
- **Decisions** → journal stream, blue dot

The confirmation shows the AI's sort: "3 tasks added, 2 thoughts captured." The feeling is "captured, sorted, you're free." Then you either start flowing (focus) or close the app knowing everything is held.

**On-demand task breakdown (at focus time, not dump time):**

When the user is ready to work on a big task, they tap it in the focus queue. If the AI estimated it as a multi-step project, River offers: "This is a big one. Want me to break it down?" The user chooses:
- **Yes** → the AI decomposes it into concrete single actions (each one Pomodoro or less, concrete first-action verbs, energy and context-aware sequencing). Only the first 2-3 steps are shown; the rest are held and surfaced when earlier steps are done. The user approves which steps to work on now and defers the rest with one tap.
- **No** → work on it as a single task. The user knows best.

This keeps the dump light (just release) and the planning optional (help when you want it, right before you need it). The planning is a property of the task, not a property of the dump.

**Unblock mode:** When your mind is foggy and you can't name what's stuck, tap "Help me think." The AI asks short, specific questions — one at a time — to draw thoughts out. Not "How are you feeling?" (too vague for a foggy brain). More like:
- "Is there anything you've been putting off?"
- "Who do you need to get back to?"
- "What's the first thing that pops into your head when you think about tomorrow?"
- "Is there something bothering you that you haven't said out loud?"

Each answer flows into the stream and gets sorted like any other dump. The AI follows your thread, not a fixed script. It adapts to time of day — morning questions lean toward intention and planning, evening questions lean toward reflection and release. It keeps going until you say you're done.

Unblock mode is the morning ritual. It's the evening wind-down. It's the mid-afternoon fog-lifter. It doesn't need to be three separate features — it's one mode that adapts.

**Entry points (all feed a single shared `DumpThoughtIntent`):**

| Priority | Surface | Interaction | Input |
|----------|---------|-------------|-------|
| P0 | Siri / App Intent | "Hey Siri, dump to River: [thought]" | Voice |
| P0 | Lock Screen widget | 1 tap → capture sheet | Text + voice |
| P0 | In-app | Open app → mic or text | Voice + text |
| P1 | Action Button (iPhone 15+) | 1 hardware press → recording | Voice |
| P1 | Apple Watch | Tap complication → speak | Voice |
| P1 | Dynamic Island | Tap during focus → quick dump | Voice + text |
| P1 | Notification nudge | Reply inline to morning check-in | Text |
| P2 | Mac global hotkey | Keyboard shortcut → floating popover | Text + voice |
| P2 | Share Sheet | Share from any app → "Dump to River" | Text (shared content) |
| P2 | Control Center (iOS 18+) | Swipe + tap | Voice + text |

P0 entry points ship with the redesign. P1 follows. P2 is later.

### 2. The Journal Stream (Memory Layer)

A calm, scrollable river of everything that wasn't a task. The default view is a single timeline, most recent first. Each entry has a small color-coded dot indicating its type. No buckets, no folders, no counts, no unread badges.

**Organization:**
- Default: single stream, all types, reverse chronological
- Filter: tap a color dot to see only that type (optional, not encouraged)
- Search: find that one idea from three weeks ago
- No counts. Show entries, not numbers.

**AI pattern surfacing (optional, not intrusive):**
- "You've mentioned the launch 3 times this week. Want to sit with that?"
- "On This Day" style resurfacing of past entries
- Triggered by patterns, not by schedule
- Never an obligation. A gentle gift.

**Design:**
- Color palette: gold (ideas), purple (reflections), soft red (worries), green (gratitude), grey (venting), blue (decisions)
- Entries are short — the original dump text, not an AI summary
- Tapping an entry expands it slightly (shows timestamp, type label, any context)
- No edit. The journal is a record, not a document.

### 3. The Focus Queue (Action Layer)

When you're ready to work, River surfaces one task at a time with the Pomodoro timer. This is the existing focus system — it stays largely as-is.

**What exists and stays:**
- FocusTimerService (Pomodoro lifecycle, phases, state persistence)
- LiveActivityService (Dynamic Island, Lock Screen timer)
- WatchConnectivityService (timer state on Watch)
- AppBlockingService (Screen Time blocking during focus, Pro)
- SessionHistoryService (completed session tracking)
- SoundService (transition sounds + haptics)

**What changes:**
- The task list (currently the Today tab) becomes a secondary view accessible from the focus surface, not the app's home screen
- Tasks are now primarily fed by the AI from brain dumps, not manually created (manual add still available)
- Mid-focus "Quick Dump" button in the focus view — tap to dump an intrusive thought without leaving focus. The thought goes to the stream; you stay in the timer.
- The focus view is a state of the single surface, not a separate tab
- **On-demand task breakdown:** tapping a large task in the queue triggers AI decomposition. The AI breaks it into concrete single actions (first 2-3 shown, rest held). The user approves steps for this session and defers the rest. This is the planning help — available when the user initiates it, never forced.
- Journal entries support one-tap reclassification (e.g., "this worry is actually a task" → moves to focus queue). The AI will occasionally misclassify; the user needs a simple correction path without a full edit system.

### 4. Design Direction

**Aesthetic:** Pure white. Extremely minimal. Fluid motion. Every interaction feels like exhaling.

**Principles:**
- White space is the primary design element
- Typography: Cormorant Garamond for display (already in app), Nunito for UI (already in app)
- Color is used sparingly — the journal stream dots, the focus timer accent, the sage green for interactive elements
- Transitions between states (idle → recording → sorting → reviewing → focus) should be fluid animations, not page switches
- No hard borders. Soft shadows, subtle dividers, generous padding.
- The mic button is the visual anchor of the idle state — large, centered, inviting.

**This needs a dedicated design pass.** The design is the founder's highest priority and must not be compromised. A separate design spec with detailed interaction mockups and animation definitions should follow this product spec. Every screen state and every transition needs to be designed individually.

## What's Left to the Builder

1. **New SwiftData models** for journal entries (type, text, timestamp, color, metadata). Must be CloudKit-compatible.
2. **Expanded AI prompt** — from "dump → tasks" to "dump → classify 8 types." The PlanningPromptBuilder structure is good; expand it.
3. **New `DumpThoughtIntent`** (AppIntent) that all entry points share.
4. **Single-surface navigation** — replace the TabView with a state-machine view that transitions between idle, recording, sorting, reviewing, focus, and journal states.
5. **Lock Screen / Home Screen widget** — WidgetKit, using the shared intent.
6. **Siri integration** — AppShortcutsProvider surfacing the DumpThoughtIntent.
7. **Watch capture** — new message type in WatchConnectivityService.
8. **Unblock mode** — conversational AI flow with context-aware questions.
9. **Journal stream view** — SwiftData-backed list with color dots, search, optional filtering.
10. **Quick Dump from focus** — a button in the focus view that opens a minimal capture sheet without stopping the timer.
11. **Design overhaul** — every view, every transition, every state. White, minimal, fluid.
12. **Mac app alignment** — the Mac menu bar app should reflect the same stream-first design, plus a global hotkey for quick capture.

## Builder's Calls (Decided During Review)

- **Reclassification:** Journal entries support one-tap reclassification when the AI misroutes a thought (e.g., move a worry to tasks). Simple action per entry, not a full edit system. The JournalEntry model includes a `userOverriddenType` field.
- **Mac scope:** Mac views are deferred. New SwiftData models are added to the Mac schema so it keeps compiling, but Mac view redesign is a separate pass after iOS ships.
- **API architecture:** Continue with direct API calls for now. A server proxy is a future infrastructure decision, not a blocker for the redesign.

## Open Questions for the Builder

- How should the single surface handle the transition back from focus to idle? Timer ends → what do you see?
- What's the minimum viable unblock mode? Fixed question bank vs. dynamic AI-generated questions?
- Should the journal stream be visible on the main surface (scroll down to see it) or accessed via a gesture (pull up)?
- How does the confirmation UX ("captured, sorted, you're free") actually look and animate?
- What is the interaction pattern for on-demand task breakdown? A bottom sheet? An inline expansion? A separate planning screen?

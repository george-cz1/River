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

**Aesthetic:** Pure white canvas. Extremely minimal chrome. Interactive elements carry all the visual weight. Every interaction feels like exhaling.

**Reference:** Sleep Cycle's voice-reactive waveform screen — the waveform IS the interface, everything else steps back. River adapts this for a light background with voice-responsive organic waveforms as the hero element.

#### 4.1 Visual Philosophy

- **White space is the primary design element.** The app should feel like mostly whitespace + the waveform. Every screen starts from a pure white (#FFFFFF) background.
- **Interactive elements are the highlight.** The magic comes from motion and interaction (waveform, transitions, micro-animations), not from decorative design tokens (gradients, shadows, borders).
- **No tab bar.** Navigation is gesture-based. The stream is home; other surfaces are reached through gestures and contextual transitions.
- **No hard borders.** No card outlines, no divider lines. Hierarchy comes from spacing, typography weight, and subtle opacity differences.
- **One accent element per screen.** Each screen has exactly one visual anchor — the waveform on stream, the timer ring on focus, the color dots on journal. Everything else is black, gray, or white.

#### 4.2 Color System

**Base:**
| Token | Value | Usage |
|-------|-------|-------|
| Background | `#FFFFFF` | Every screen's canvas |
| Text primary | `#1A1A1A` | Headings, body text |
| Text secondary | `#999999` | Subtitles, hints, labels |
| Text muted | `#CCCCCC` | Placeholders, disabled |
| Surface | `#F6F6F6` | Input fields, subtle containers |
| Divider | `#F0F0F0` | Rare; only where spacing alone isn't enough |

**Waveform palette** (the app's signature visual):
Seven layered strands blending cool-to-warm across the waveform:
| Strand | RGB | Character |
|--------|-----|-----------|
| 1 | `rgb(45, 190, 170)` | Teal — the lead strand, most visible |
| 2 | `rgb(70, 170, 200)` | Cyan — cool undertone |
| 3 | `rgb(90, 155, 215)` | Blue — center depth |
| 4 | `rgb(130, 140, 200)` | Blue-purple — transition |
| 5 | `rgb(170, 130, 180)` | Soft purple — warmth begins |
| 6 | `rgb(200, 150, 140)` | Warm coral — the warm accent strand |
| 7 | `rgb(55, 180, 185)` | Sky — a bright secondary teal |

The waveform uses fractal Brownian motion noise for organic, natural movement — not simple sine waves. Each strand has its own frequency, speed, seed, and vertical offset. A Gaussian envelope concentrates amplitude in the center, fading toward the edges.

**Journal thought-type dots:**
| Type | Color | Hex |
|------|-------|-----|
| Task | Black | `#1A1A1A` |
| Idea | Gold | `#D4A843` |
| Worry | Soft red | `#C97064` |
| Reflection | Purple | `#9080C0` |
| Gratitude | Green | `#5AAF7A` |
| Venting | Gray | `#AAAAAA` |
| Decision | Blue | `#5A8FCC` |
| Reminder | Teal | `#2DB5A0` |

These dots are small (8px) and understated — they add a subtle color trace to the journal timeline without making it feel busy.

**Interactive accent:** The mic button and primary actions use solid black (`#1A1A1A`). No colored buttons, no gradients on interactive chrome. The waveform carries all the color; buttons are neutral.

#### 4.3 The Waveform

The waveform is River's signature element — the equivalent of Sleep Cycle's voice visualization, adapted for a white background and brain dumping.

**Behavior by state:**

| State | Amplitude | Speed | Opacity | Feeling |
|-------|-----------|-------|---------|---------|
| Idle | 3–7px | 0.25x | 0.12–0.30 | Barely perceptible breathing. Alive but quiet. |
| Listening | 15–40px | 1.4x | 0.28–0.60 | Energetic, pulsing with voice input. The strands dance. |
| Processing | 8–15px | 0.5x | 0.18–0.35 | Steady rhythm, like sorting. Calm but active. |

**Physics:**
- Fractal noise (4-octave fBm) drives each strand independently
- Gaussian envelope: `exp(-x² * 2.2)` concentrates energy in the center
- Each strand has a unique seed, so they never move in lockstep
- State transitions use linear interpolation (lerp at 0.04/frame) for smooth morphing between idle/listening/processing — no snapping
- In listening state, an additional pulse modulation (`sin(t * 4.2)`) adds voice-reactive energy bursts
- Strand line widths vary from 0.7px (idle) to 1.8px (listening peak) with per-strand sinusoidal modulation

**Placement:** The waveform sits at vertical center of the screen, spanning full width with no margins. It's the visual equator of the stream screen — the prompt text above, the mic button below.

#### 4.4 Typography

Two fonts, used sparingly:

| Role | Font | Weight | Size | Usage |
|------|------|--------|------|-------|
| Display | System (SF Pro) | Light (300) | 26–28px | Screen prompts: "What's on your mind?" |
| Body | System (SF Pro) | Regular (400) | 15–17px | Task titles, journal entries, labels |
| Caption | System (SF Pro) | Regular (400) | 12–13px | Timestamps, metadata, secondary info |
| Timer | Cormorant Garamond | Light | 64px | Focus timer display (keep existing) |

**Key change from current:** Replace Nunito with the system font (SF Pro) for all UI text. Nunito is warm but adds visual weight; the system font disappears into iOS, letting the interactive elements be the personality. Keep Cormorant Garamond only for the timer display, where its elegance serves the focus ritual.

**Text color is always either `#1A1A1A` (primary) or `#999999` (secondary).** No intermediate grays. This two-level hierarchy keeps the type system dead simple.

#### 4.5 Screen-by-Screen Design

**Stream — Idle:**
```
┌──────────────────────────┐
│          9:41             │  ← status bar, nothing else
│                           │
│                           │
│   What's on your mind?    │  ← light weight, centered
│   tap to talk, or type    │  ← #999, small
│                           │
│ ~~~ organic waveform ~~~  │  ← full-width, breathing gently
│                           │
│         [ ● ]             │  ← black mic button, 56px
│                           │
│  ┌─────────────────────┐  │
│  │ or type here...   ↑ │  │  ← #F6F6F6 pill, subtle
│  └─────────────────────┘  │
│          ─────            │  ← home indicator
└──────────────────────────┘
```
- No header, no navigation icons, no settings gear visible
- The entire screen is one gesture surface: swipe down → journal, long press mic → unblock mode
- Settings: accessed via a subtle "..." or through iOS Settings bundle

**Stream — Listening:**
```
┌──────────────────────────┐
│          9:41             │
│                           │
│                           │
│      I'm listening        │  ← text changes smoothly
│  say whatever comes to    │
│          mind             │
│                           │
│ ≈≈≈ WAVEFORM ALIVE ≈≈≈   │  ← amplified, pulsing with voice
│                           │
│         [ ■ ]             │  ← stop icon, button pulses
│                           │
│        0:12               │  ← recording duration, #999
│                           │
│          ─────            │
└──────────────────────────┘
```
- The waveform is the feedback — no progress bar, no VU meter, just the organic strands responding to voice
- Recording duration is subtle, below the button

**Stream — Processing:**
```
┌──────────────────────────┐
│          9:41             │
│                           │
│                           │
│   Sorting your thoughts   │
│  finding where everything │
│          goes             │
│                           │
│ ~~~ waveform settling ~~~ │  ← moderate, rhythmic
│                           │
│         [ ⠿ ]             │  ← subtle loading state in button
│                           │
│                           │
│          ─────            │
└──────────────────────────┘
```

**Review:**
```
┌──────────────────────────┐
│          9:41             │
│                           │
│   Here's what I heard     │  ← Cormorant, large
│   ▸ Show transcript       │  ← collapsible, secondary
│                           │
│   "That sounds heavy."    │  ← acknowledged (if venting)
│                           │
│   Tasks                   │  ← section label, #999
│   ☑ Reply to Mike         │  ← approve/reject per task
│   ☑ Finish the report     │
│                           │
│   Captured                │
│   ● 2 reflections         │  ← collapsed by default
│   ● 1 worry               │
│                           │
│  ┌────────────────────┐   │
│  │   Add all to Today │   │  ← primary action, black bg
│  └────────────────────┘   │
│        Discard            │  ← secondary, #999
│          ─────            │
└──────────────────────────┘
```
- Review keeps the current structure but with the new color system
- Primary button is solid black with white text — consistent with the black mic button

**Journal Stream:**
```
┌──────────────────────────┐
│          9:41             │
│                           │
│   Your thoughts           │  ← light weight heading
│                           │
│   ● I keep thinking about │  ← purple dot = reflection
│     Sarah. She's been...  │
│     2 hours ago           │
│                           │
│   ● Had a great coffee    │  ← green dot = gratitude
│     with James today      │
│     Yesterday             │
│                           │
│   ● What if the launch    │  ← soft red dot = worry
│     doesn't go well?      │
│     Yesterday             │
│                           │
│   ● New app idea: a...    │  ← gold dot = idea
│     2 days ago            │
│                           │
│          ─────            │
└──────────────────────────┘
```
- Reached by swiping down from stream, or tapping a "thoughts" label
- Pure list, no cards, no borders — just text, dots, and timestamps
- Scroll is infinite; loads more as you go

**Focus (Timer Active):**
```
┌──────────────────────────┐
│          9:41             │
│                           │
│                           │
│                           │
│        18:42              │  ← Cormorant Garamond, large
│                           │
│   Reply to Mike about     │  ← current task, centered
│        dinner             │
│                           │
│        ~15 min            │  ← estimate, #999
│                           │
│                           │
│    ⏸     ⏭     💭        │  ← pause, skip, quick dump
│                           │
│          ─────            │
└──────────────────────────┘
```
- Timer display keeps Cormorant Garamond — this is the one place ornamental type earns its keep
- Three bottom actions: pause, skip, quick dump (brain icon)
- No progress ring — just the number, counting down

#### 4.6 Navigation Model

No tab bar. The app is a single surface that transforms:

| From | Gesture / Action | To |
|------|------------------|----|
| Stream (idle) | Tap mic | Stream (listening) |
| Stream (idle) | Type + send | Stream (processing) |
| Stream (idle) | Swipe down | Journal stream |
| Stream (idle) | Long press mic | Unblock mode |
| Stream (listening) | Tap stop | Stream (processing) |
| Stream (processing) | Auto | Review |
| Review | Approve | Focus queue / Stream (idle) |
| Journal | Swipe up | Stream (idle) |
| Focus queue | Tap task | Focus (timer) |
| Focus (timer) | Timer ends | Stream (idle) |
| Focus (timer) | Quick dump | Overlay sheet (timer keeps running) |
| Any screen | Subtle gear/... | Settings |

**Key principle:** You always return to stream (idle) — it's home. There's no "back" in the traditional sense; the surface flows between states.

#### 4.7 Animation Principles

- **State transitions use spring animations** (`response: 0.5, dampingFraction: 0.85`) — never linear, never instant
- **Text transitions use crossfade** (0.3s ease) — the prompt text morphs between "What's on your mind?" → "I'm listening" → "Sorting" without jumping
- **The waveform never stops.** Even in idle, it breathes. It's the heartbeat of the app.
- **Review slides up** from the bottom as a full-screen sheet, not a push navigation
- **Journal pulls down** like a drawer from above the stream — the waveform compresses upward as the journal entries appear below
- **No loading spinners.** The waveform's processing state IS the loading indicator.

#### 4.8 Component Tokens

| Component | Background | Text | Corner radius | Shadow |
|-----------|------------|------|---------------|--------|
| Screen | `#FFFFFF` | — | — | None |
| Input pill | `#F6F6F6` | `#CCCCCC` placeholder | 28px (pill) | None |
| Primary button | `#1A1A1A` | `#FFFFFF` | 14px | None |
| Ghost button | transparent | `#999999` | — | None |
| Mic button | `#1A1A1A` | white icon | 50% (circle) | None |
| Task card (review) | `#FFFFFF` | `#1A1A1A` | 12px | None, 1px `#F0F0F0` border |
| Journal entry | `#FFFFFF` | `#1A1A1A` | — | None |
| Color dot | thought-type color | — | 50% (circle) | None |

**Everything is flat.** No shadows, no gradients, no blur. The only visual depth comes from the waveform's layered strands and the animation system.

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

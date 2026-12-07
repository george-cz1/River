# River Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reshape River from a Pomodoro task manager into a mind buffer — a single-surface app where users brain-dump thoughts, AI classifies them (tasks → focus queue, everything else → journal stream), and the journal gives non-actionable thoughts a home so the brain can release them.

**Architecture:** Keep the existing services layer (FocusTimerService, LiveActivityService, SessionHistoryService, WatchConnectivityService, PurchaseManager, CloudSettingsManager, AppBlockingService) intact. Add a new `JournalEntry` SwiftData model for the journal stream. Expand the AI classification prompt from "dump → tasks" to "dump → 8 types." Replace the TabView with a single-surface state machine that transitions between idle, recording, sorting, reviewing, focus, and journal states. Add a shared `DumpThoughtIntent` (AppIntents) that all entry points reuse.

**Tech Stack:** SwiftUI, SwiftData + CloudKit, AppIntents, WidgetKit, ActivityKit, WatchConnectivity, Swift 6.0 strict concurrency

**Spec:** `docs/superpowers/specs/2026-12-07-river-redesign-design.md`

## Global Constraints

- iOS 17.0+ minimum deployment target
- Swift 6.0 strict concurrency: services are `@Observable @MainActor`, shared code uses `#if os()` guards
- SwiftData + CloudKit: all model properties must be optional or have defaults
- App Group: `group.com.george.evolve` for cross-process state
- XcodeGen: all project changes go in `project.yml`, then `xcodegen generate`
- No test targets exist — verification is `xcodebuild build` for each scheme (River, RiverMac, RiverWatch, RiverWidget)
- Pro tier gating: AI features behind Pro, free users see stream + manual task add + focus timer
- AI backend: direct API calls to Anthropic (Claude Haiku) and OpenAI (Whisper) — no on-device AI
- Custom fonts: Cormorant Garamond (timer display), Nunito (UI)
- Mac view redesign is deferred — new models are added to Mac schema so it keeps compiling
- `PurchaseManager.debugTier` must be `.none` before App Store submission

## Review Focus

1. **Empty brain dump** — user taps record, says nothing or types whitespace, then submits. AI classification should handle gracefully with a friendly "Nothing to capture" message, not crash or show empty results.
2. **AI returns unexpected classification types** — the prompt asks for 8 types but Claude may hallucinate a 9th or misspell one. The parser must map unknown types to a sensible default (e.g., `reflection`) rather than dropping the entry.
3. **CloudKit sync of JournalEntry** — a new device syncing for the first time could receive thousands of journal entries. The journal stream view must use lazy loading and not fetch all entries into memory at once.
4. **Concurrent DumpThoughtIntent from multiple surfaces** — user dumps via Siri while the app is mid-dump via the in-app mic. The intent must be safe to call concurrently without corrupting state or duplicating entries.
5. **Timer state during surface transitions** — switching from focus surface back to idle while a Pomodoro is running. The timer must keep running and the Live Activity must stay active; the surface transition is visual only.

---

## Sub-Plan Structure

This plan is organized into 4 sub-plans that can be implemented in order. Each sub-plan produces working, buildable software. Sub-plans 1-2 are the critical path; 3-4 build on them.

| Sub-Plan | Name | Dependencies |
|----------|------|-------------|
| 1 | Data Model + AI Classification | None |
| 2 | Single-Surface Navigation + Stream UI | Sub-Plan 1 |
| 3 | Journal Stream | Sub-Plan 1 |
| 4 | Entry Points (Siri, Widget) | Sub-Plan 1 |

---

# Sub-Plan 1: Data Model + AI Classification

## File Structure

| Action | File | Responsibility |
|--------|------|---------------|
| Create | `River/Models/JournalEntry.swift` | SwiftData model for non-task thoughts (ideas, worries, reflections, etc.) |
| Create | `River/Shared/ThoughtType.swift` | Enum defining the 8 thought types with display metadata (color, label, SF Symbol) |
| Create | `River/Services/ThoughtClassificationService.swift` | Parses AI classification response into typed results |
| Modify | `River/Services/PlanningPromptBuilder.swift` | Expand prompt from "dump → tasks" to "dump → classify 8 types" |
| Modify | `River/Services/AIPlanningService.swift` | Add `classifyDump()` method returning `ClassificationResult` |
| Modify | `River/RiverApp.swift` | Register `JournalEntry` in `ModelContainer` |
| Modify | `RiverMac/RiverMacApp.swift` | Register `JournalEntry` in Mac's `ModelContainer` |
| Modify | `project.yml` | Add new shared files to relevant targets |

---

### Task 1: ThoughtType Enum

**Files:**
- Create: `River/Shared/ThoughtType.swift`

**Interfaces:**
- Consumes: nothing
- Produces: `ThoughtType` enum (`.task`, `.reminder`, `.idea`, `.worry`, `.reflection`, `.gratitude`, `.venting`, `.decision`) with `displayName: String`, `color: Color`, `sfSymbol: String`, `rawValue: String`

- [ ] **Step 1: Create `ThoughtType` enum in `River/Shared/ThoughtType.swift`**

```swift
enum ThoughtType: String, Codable, CaseIterable, Sendable {
    case task, reminder, idea, worry, reflection, gratitude, venting, decision
}
```

Add computed properties:
- `displayName` — human-readable label ("Task", "Reminder", "Idea", "Worry", "Reflection", "Gratitude", "Venting", "Decision")
- `color` — returns a `Color` from the spec's palette: gold (ideas), purple (reflections), soft red (worries), green (gratitude), grey (venting), blue (decisions), orange (reminders), sage (tasks)
- `sfSymbol` — a matching SF Symbol for each type
- `init(fromAILabel:)` — failable initializer that maps AI response strings to cases, falling back to `.reflection` for unknown labels

The color values should be defined as static hex constants in this file (not in `Theme.swift`) since they are semantic to the journal, not the theme system.

- [ ] **Step 2: Add `ThoughtType.swift` to shared source targets in `project.yml`**

The file lives in `River/Shared/` which is already included by RiverWidget, RiverMac, and RiverWatch source globs. Verify this by checking `project.yml` source patterns. If `River/Shared/` is included via a glob (e.g., `River/Shared/**`), no change is needed. If files are listed explicitly, add the new file.

- [ ] **Step 3: Build all schemes to verify**

Run:
```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild -project River.xcodeproj -scheme RiverMac -destination 'platform=macOS' build
```
Expected: Both build successfully.

- [ ] **Step 4: Commit**

```bash
git add River/Shared/ThoughtType.swift project.yml
git commit -m "feat: add ThoughtType enum for 8-type thought classification"
```

---

### Task 2: JournalEntry SwiftData Model

**Files:**
- Create: `River/Models/JournalEntry.swift`
- Modify: `River/RiverApp.swift:16` (add `JournalEntry.self` to `ModelContainer`)
- Modify: `RiverMac/RiverMacApp.swift` (add `JournalEntry.self` to Mac's `ModelContainer`)

**Interfaces:**
- Consumes: `ThoughtType` from Task 1
- Produces: `JournalEntry` SwiftData `@Model` with properties: `id: UUID`, `text: String`, `thoughtType: String` (raw value of ThoughtType, stored as String for CloudKit), `createdAt: Date`, `userOverriddenType: String?` (for reclassification), `metadata: String?` (JSON blob for future use, e.g., extracted date for reminders). Computed property `resolvedType: ThoughtType` returns `userOverriddenType ?? thoughtType`.

- [ ] **Step 1: Create `JournalEntry` model in `River/Models/JournalEntry.swift`**

```swift
@Model
final class JournalEntry {
    var id: UUID = UUID()
    var text: String = ""
    var thoughtType: String = "reflection"
    var createdAt: Date = Date()
    var userOverriddenType: String?
    var metadata: String?
}
```

All properties have defaults (CloudKit requirement). Add a convenience initializer `init(text:, type: ThoughtType)` and a computed property `resolvedType: ThoughtType` that checks `userOverriddenType` first, then `thoughtType`, mapping via `ThoughtType(rawValue:)` with `.reflection` as fallback.

- [ ] **Step 2: Register `JournalEntry` in iOS `ModelContainer`**

In `River/RiverApp.swift:16`, add `JournalEntry.self` to the `ModelContainer(for:)` call alongside `FocusTask.self`, `DeletedTask.self`, `SessionRecord.self`.

- [ ] **Step 3: Register `JournalEntry` in Mac `ModelContainer`**

In `RiverMac/RiverMacApp.swift`, add `JournalEntry.self` to the Mac's `ModelContainer(for:)` call.

- [ ] **Step 4: Build iOS and Mac schemes**

Run:
```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild -project River.xcodeproj -scheme RiverMac -destination 'platform=macOS' build
```
Expected: Both build successfully.

- [ ] **Step 5: Commit**

```bash
git add River/Models/JournalEntry.swift River/RiverApp.swift RiverMac/RiverMacApp.swift
git commit -m "feat: add JournalEntry SwiftData model with CloudKit-compatible defaults"
```

---

### Task 3: Expanded AI Classification Prompt + Service

**Files:**
- Modify: `River/Services/PlanningPromptBuilder.swift` (rewrite `systemPrompt` for 8-type classification)
- Create: `River/Services/ThoughtClassificationService.swift` (parse AI response into typed results)
- Modify: `River/Services/AIPlanningService.swift` (add `classifyDump()` returning `ClassificationResult`)

**Interfaces:**
- Consumes: `ThoughtType` from Task 1, `PlanningContext` from `AIPlanningService.swift`
- Produces: `ClassificationResult` struct with `tasks: [ProposedTask]`, `journalEntries: [ClassifiedThought]`, `acknowledged: String?`. `ClassifiedThought` struct with `text: String`, `type: ThoughtType`, `metadata: String?`. `AIPlanningService.classifyDump(brainDump: String, context: PlanningContext) async throws -> ClassificationResult`.

- [ ] **Step 1: Create `ThoughtClassificationService.swift` with result types**

Define in `River/Services/ThoughtClassificationService.swift`:

```swift
struct ClassifiedThought: Identifiable, Sendable {
    let id: UUID
    let text: String
    let type: ThoughtType
    let metadata: String?
}

struct ClassificationResult: Sendable {
    let tasks: [ProposedTask]
    let journalEntries: [ClassifiedThought]
    let acknowledged: String?
}
```

Add `enum ThoughtClassificationService` with a static `parse(data: Data) throws -> ClassificationResult` method. The expected JSON shape from the AI:

```json
{
  "tasks": [{"title": "...", "estimatedMinutes": 25, "category": "deepWork", "rationale": "..."}],
  "thoughts": [{"text": "...", "type": "worry", "metadata": null}],
  "deferred": ["..."],
  "acknowledged": "string or null"
}
```

The parser must:
- Map `type` strings via `ThoughtType(fromAILabel:)` (falling back to `.reflection`)
- Accept both `thoughts` and `journal` as the key name (AI may use either)
- Strip markdown code fences from the response text before parsing

- [ ] **Step 2: Expand `PlanningPromptBuilder.systemPrompt` for 8-type classification**

Replace the existing prompt in `PlanningPromptBuilder.swift` with one that:
- Keeps all 11 existing task rules (task count, title shape, task size, time estimate, warmup first, concrete verbs, energy, ignore urgency, rationale, existing tasks)
- Adds classification instructions: every thought in the dump must be classified as one of the 8 types
- Tasks go to the `tasks` array (same format as before)
- All non-task thoughts go to the `thoughts` array with `text`, `type`, and optional `metadata`
- For reminders: extract date/time into `metadata` as JSON `{"date": "ISO8601"}` if present
- For venting: acknowledge in `acknowledged` field, don't create a task from it
- Emotional content is now classified (worry, reflection, gratitude, venting) instead of discarded — update rule 9

The new response format:
```json
{
  "tasks": [{"title": "...", "estimatedMinutes": 25, "category": "...", "rationale": "..."}],
  "thoughts": [{"text": "...", "type": "worry|idea|reflection|gratitude|venting|decision|reminder"}],
  "deferred": ["..."],
  "acknowledged": "string or null"
}
```

- [ ] **Step 3: Add `classifyDump()` method to `AIPlanningService`**

In `AIPlanningService.swift`, add:

```swift
func classifyDump(brainDump: String, context: PlanningContext) async throws -> ClassificationResult
```

This method calls `callClaude()` with the new expanded prompt and uses `ThoughtClassificationService.parse()` to decode the response. Keep the existing `plan()` method working for backward compatibility (it can internally call `classifyDump` and return only the tasks portion as a `PlanResult`).

- [ ] **Step 4: Build iOS scheme**

Run:
```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
```
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add River/Services/ThoughtClassificationService.swift River/Services/PlanningPromptBuilder.swift River/Services/AIPlanningService.swift
git commit -m "feat: expand AI classification from tasks-only to 8 thought types"
```

---

### Task 4: FocusTask Model Extension for AI Metadata

**Files:**
- Modify: `River/Models/FocusTask.swift`

**Interfaces:**
- Consumes: nothing new
- Produces: `FocusTask` gains optional properties: `estimatedMinutes: Int` (default 0), `aiCategory: String?`, `aiRationale: String?`, `isAIGenerated: Bool` (default false), `isMultiStep: Bool` (default false — flag for on-demand breakdown). These are additive; existing tasks continue to work with defaults.

- [ ] **Step 1: Add AI metadata properties to `FocusTask`**

In `River/Models/FocusTask.swift`, add after `sortOrder`:

```swift
var estimatedMinutes: Int = 0
var aiCategory: String?
var aiRationale: String?
var isAIGenerated: Bool = false
var isMultiStep: Bool = false
```

All have defaults (CloudKit-safe). Update the existing `init(title:sortOrder:)` — no change needed since new properties have defaults. Add a convenience initializer:

```swift
init(from proposed: ProposedTask, sortOrder: Int)
```

that maps `ProposedTask` fields to `FocusTask` properties.

- [ ] **Step 2: Build all schemes**

Run:
```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild -project River.xcodeproj -scheme RiverMac -destination 'platform=macOS' build
```
Expected: Both PASS. SwiftData handles schema migration automatically for additive changes.

- [ ] **Step 3: Commit**

```bash
git add River/Models/FocusTask.swift
git commit -m "feat: add AI metadata properties to FocusTask for classification pipeline"
```

---

# Sub-Plan 2: Single-Surface Navigation + Stream UI

## File Structure

| Action | File | Responsibility |
|--------|------|---------------|
| Create | `River/Views/StreamView.swift` | The single-surface state machine — idle, recording, reviewing, focus states |
| Create | `River/Views/Stream/IdleView.swift` | "What's on your mind?" + mic button + text option |
| Create | `River/Views/Stream/RecordingView.swift` | Waveform visualization during voice recording |
| Create | `River/Views/Stream/ReviewView.swift` | Classification results — tasks to approve, journal items auto-sorted |
| Create | `River/Views/Stream/ConfirmationView.swift` | "3 tasks added, 2 thoughts captured" success state |
| Modify | `River/ContentView.swift` | Replace TabView with StreamView as root |
| Modify | `River/Views/FocusView.swift` | Add Quick Dump button, remove NavigationStack wrapper (embedded in StreamView) |
| Modify | `River/Views/TaskListView.swift` | Remove as standalone tab; keep task list as a component accessible from focus surface |

---

### Task 5: StreamView State Machine Shell

**Files:**
- Create: `River/Views/StreamView.swift`
- Modify: `River/ContentView.swift`

**Interfaces:**
- Consumes: `FocusTimerService.shared`, `PurchaseManager` from environment
- Produces: `StreamView` with `SurfaceState` enum (`.idle`, `.recording`, `.transcribing`, `.classifying`, `.reviewing`, `.focus`, `.journal`, `.settings`) driving a `@State` property that controls which child view is rendered. `ContentView` becomes a thin wrapper that places `StreamView` as the root.

- [ ] **Step 1: Create `StreamView.swift` with state machine skeleton**

```swift
struct StreamView: View {
    @State private var surfaceState: SurfaceState = .idle
    
    enum SurfaceState {
        case idle
        case recording
        case transcribing
        case classifying
        case reviewing(ClassificationResult)
        case focus
        case journal
        case settings
    }
}
```

The body uses a `switch` on `surfaceState` to render child views. For now, each case renders a placeholder `Text("State: \(...)") ` — the real views come in Tasks 6-9. Add a `ZStack` with animated transitions between states using `.transition(.opacity.combined(with: .scale(scale: 0.98)))`.

Navigation to focus uses the existing `FocusTimerService.shared.isFocusing` to auto-switch. Navigation to journal and settings uses toolbar buttons or gestures (spec says single surface, not tabs).

- [ ] **Step 2: Replace TabView in `ContentView.swift`**

Replace the entire body of `ContentView` with `StreamView()`. Keep the `.onOpenURL` deep link handler — extend it to also handle `river://dump` for the new capture deep link. Keep the `.environment(purchaseManager)` modifier.

- [ ] **Step 3: Build iOS scheme**

Run:
```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
```
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add River/Views/StreamView.swift River/ContentView.swift
git commit -m "feat: replace TabView with single-surface StreamView state machine"
```

---

### Task 6: Idle View — The Front Door

**Files:**
- Create: `River/Views/Stream/IdleView.swift`
- Modify: `River/Views/StreamView.swift` (wire idle case)

**Interfaces:**
- Consumes: `PurchaseManager` from environment, binding to `SurfaceState`
- Produces: `IdleView` — centered mic button, "What's on your mind?" prompt, "Type instead" text option, navigation to journal/settings/focus queue via subtle gestures or small icons. Pro gate on mic button for free users. Manual "+" button for free-tier task addition.

- [ ] **Step 1: Create `IdleView.swift`**

Design per spec:
- Large centered mic button (the visual anchor) — tapping it transitions to `.recording` state
- "What's on your mind?" in Cormorant Garamond above the mic
- "Type instead" text link below — tapping shows a text field that expands
- "Help me think" link for unblock mode (Pro, deferred to later task)
- Small navigation affordances: journal icon (bottom-left or swipe-up), settings gear (top-right), focus queue count badge if tasks exist
- If `FocusTimerService.shared.isFocusing` is true, show a small "Return to focus" banner at top
- Pro gate: free users who tap mic see the Pro upgrade sheet; free users see a secondary "+" button for manual task addition

Match the spec's design direction: white space as primary element, Cormorant Garamond for display text, Nunito for UI, sage green for interactive elements, generous padding, soft shadows.

- [ ] **Step 2: Wire IdleView into StreamView**

In `StreamView.swift`, replace the `.idle` placeholder with `IdleView(surfaceState: $surfaceState)`.

- [ ] **Step 3: Build and visually verify in Simulator**

Run the app in Simulator. The idle state should be the first thing you see — no tabs, no task list. Verify the mic button is visible, "What's on your mind?" text renders in Cormorant Garamond, and tapping "Type instead" shows a text field.

- [ ] **Step 4: Commit**

```bash
git add River/Views/Stream/IdleView.swift River/Views/StreamView.swift
git commit -m "feat: add IdleView — calm front door with mic button and text capture"
```

---

### Task 7: Recording + Classification Flow

**Files:**
- Create: `River/Views/Stream/RecordingView.swift`
- Modify: `River/Views/StreamView.swift` (wire recording/transcribing/classifying states)

**Interfaces:**
- Consumes: `AudioRecordingService`, `AIPlanningService.classifyDump()`, binding to `SurfaceState`
- Produces: `RecordingView` — waveform visualization during recording, stop/cancel buttons. The recording → transcribing → classifying flow is orchestrated in StreamView: when recording stops, it calls `transcribe()` then `classifyDump()`, transitioning through states automatically.

- [ ] **Step 1: Create `RecordingView.swift`**

Extract the existing recording UI from `PlanView.swift` (the waveform visualization, stop button, cancel button, audio level monitoring). Adapt it to communicate state changes via a callback or binding to `SurfaceState` rather than modifying `PlanView.viewState`.

The existing `WaveformView` Canvas-based visualization in `PlanView.swift` should be extracted into its own file or kept inline — builder's call, but keep it with `RecordingView` since it's only used there.

- [ ] **Step 2: Wire recording/transcribing/classifying flow in StreamView**

When `surfaceState` becomes `.recording`:
1. Start `AudioRecordingService` recording
2. Show `RecordingView`
3. When user taps stop → transition to `.transcribing`
4. Call `AIPlanningService.shared.transcribe(audioFileURL:)` → get text
5. Transition to `.classifying`
6. Call `AIPlanningService.shared.classifyDump(brainDump:, context:)` → get `ClassificationResult`
7. Transition to `.reviewing(result)`

For text input (from IdleView's "Type instead"):
1. Skip steps 1-4
2. Go directly from idle → `.classifying` → `.reviewing(result)`

Show appropriate loading states for `.transcribing` ("Listening...") and `.classifying` ("Sorting your thoughts...").

- [ ] **Step 3: Build and test the recording flow**

Build and run in Simulator. Verify: tap mic → see waveform → tap stop → see transcribing state → see classifying state → see reviewing state (placeholder for now).

- [ ] **Step 4: Commit**

```bash
git add River/Views/Stream/RecordingView.swift River/Views/StreamView.swift
git commit -m "feat: add recording view and classification flow orchestration"
```

---

### Task 8: Review View — Classification Results

**Files:**
- Create: `River/Views/Stream/ReviewView.swift`
- Create: `River/Views/Stream/ConfirmationView.swift`
- Modify: `River/Views/StreamView.swift` (wire reviewing case)

**Interfaces:**
- Consumes: `ClassificationResult` from Task 3, `ModelContext` for saving, binding to `SurfaceState`
- Produces: `ReviewView` showing proposed tasks (approve/reject per task, inline title editing, "approve all" shortcut) and auto-sorted journal entries (shown as a summary: "2 ideas, 1 worry captured"). `ConfirmationView` showing "3 tasks added, 2 thoughts captured" with a "Done" button that returns to idle.

- [ ] **Step 1: Create `ReviewView.swift`**

Two sections:
1. **Tasks section** — list of `ProposedTask` items, each with:
   - Color dot matching `ThoughtType.task.color`
   - Editable title (inline `TextField`)
   - Estimated time badge
   - Swipe-to-remove or toggle checkbox to exclude
   - "Add all to Today" primary button at bottom
   - Individual approve/reject toggles
2. **Journal section** — summary of non-task thoughts: "2 ideas, 1 worry, 1 reflection captured" with color dots. These are auto-approved (no user action needed per spec). Tapping expands to show the actual text.

Extract and adapt the `ProposedTaskRow` pattern from the existing `PlanView.swift` (lines ~400-500 in the original).

When user taps "Add all" or "Done":
- Insert approved `ProposedTask` items as `FocusTask` records into `ModelContext`
- Insert all `ClassifiedThought` items as `JournalEntry` records into `ModelContext`
- Transition to `.reviewing` → confirmation overlay → `.idle`

- [ ] **Step 2: Create `ConfirmationView.swift`**

A brief success state: "Captured, sorted, you're free." with counts ("3 tasks added, 2 thoughts captured"). Auto-dismiss after 2 seconds or on tap. Uses a calm animation (fade + scale). Returns to `.idle`.

- [ ] **Step 3: Wire into StreamView**

Replace the `.reviewing` placeholder with `ReviewView`. Add the confirmation transition.

- [ ] **Step 4: Build and test the full dump → review → save flow**

Build and run. Brain dump via text → see classification results → approve tasks → see confirmation → return to idle. Verify tasks appear in SwiftData (they won't be visible in a list yet since we removed the tab, but they should be queryable).

- [ ] **Step 5: Commit**

```bash
git add River/Views/Stream/ReviewView.swift River/Views/Stream/ConfirmationView.swift River/Views/StreamView.swift
git commit -m "feat: add ReviewView for classification results and ConfirmationView"
```

---

### Task 9: Focus Surface Integration

**Files:**
- Modify: `River/Views/FocusView.swift` (add Quick Dump button, remove standalone NavigationStack)
- Modify: `River/Views/StreamView.swift` (wire focus state, add focus queue access)
- Modify: `River/Views/TaskListView.swift` (extract task list as a reusable component)

**Interfaces:**
- Consumes: `FocusTimerService`, `SurfaceState` binding
- Produces: `FocusView` embedded as the `.focus` state in StreamView. Task list accessible as a sheet or slide-over from the focus surface. Quick Dump button on focus view that opens a minimal capture sheet without stopping the timer.

- [ ] **Step 1: Adapt FocusView for embedding**

Remove the outer `NavigationStack` from `FocusView` (StreamView provides navigation context). Add a "Quick Dump" button — a small floating button that presents a mini capture sheet (text field + mic) as a `.sheet`. The dump goes through the same `classifyDump()` pipeline but the timer keeps running. Add a "Tasks" button that shows the task queue as a sheet.

- [ ] **Step 2: Extract task list as reusable component**

Refactor `TaskListView` to separate the task list content (the `ScrollView` with task rows) from its `NavigationStack` wrapper. The content becomes a reusable `TaskQueueContent` view that can be embedded in a sheet from the focus surface. Keep all existing functionality: add task, complete task, focus task, delete task, swipe actions.

- [ ] **Step 3: Wire focus surface into StreamView**

In StreamView, auto-transition to `.focus` when `FocusTimerService.shared.isFocusing` becomes true. Auto-transition back to `.idle` when focus ends. The user can also navigate to the task queue to pick a task and start focus manually.

Add an `onChange(of: FocusTimerService.shared.isFocusing)` modifier that handles this transition.

- [ ] **Step 4: Build and test focus flow**

Build and run. From idle → open task queue → add a task → start focus → see focus view with timer → tap Quick Dump → dump a thought → return to focus → timer still running → end focus → return to idle.

- [ ] **Step 5: Commit**

```bash
git add River/Views/FocusView.swift River/Views/StreamView.swift River/Views/TaskListView.swift
git commit -m "feat: integrate focus surface into StreamView with Quick Dump and task queue"
```

---

### Task 10: Settings Access + Deep Link Updates

**Files:**
- Modify: `River/Views/StreamView.swift` (add settings navigation)
- Modify: `River/ContentView.swift` (extend deep link handling)

**Interfaces:**
- Consumes: `SettingsView` (existing), `SurfaceState` binding
- Produces: Settings accessible as the `.settings` state in StreamView (or as a sheet — builder's call, but sheet is simpler since SettingsView uses NavigationStack internally). Deep links extended with `river://dump` for capture entry.

- [ ] **Step 1: Add settings access to StreamView**

Present `SettingsView` as a `.sheet` triggered from the idle view's settings gear icon. This avoids embedding SettingsView's NavigationStack inside StreamView's.

- [ ] **Step 2: Extend deep link handling**

In `ContentView.swift`, add handling for `river://dump` that sets `surfaceState = .idle` and immediately opens the text input (or starts recording). This deep link will be used by the Dynamic Island, widget, and other entry points.

- [ ] **Step 3: Build and verify**

Build and run. Verify settings sheet opens from idle view. Verify `river://dump` deep link works.

- [ ] **Step 4: Commit**

```bash
git add River/Views/StreamView.swift River/ContentView.swift
git commit -m "feat: add settings access and river://dump deep link to StreamView"
```

---

# Sub-Plan 3: Journal Stream

## File Structure

| Action | File | Responsibility |
|--------|------|---------------|
| Create | `River/Views/Journal/JournalStreamView.swift` | The journal stream — reverse-chronological timeline with color-coded dots |
| Create | `River/Views/Journal/JournalEntryRow.swift` | Single journal entry row with dot, text, expandable detail |
| Create | `River/Views/Journal/JournalFilterBar.swift` | Optional type filter (tap a color dot to filter) |
| Modify | `River/Views/StreamView.swift` | Wire `.journal` state |

---

### Task 11: Journal Stream View

**Files:**
- Create: `River/Views/Journal/JournalStreamView.swift`
- Create: `River/Views/Journal/JournalEntryRow.swift`
- Modify: `River/Views/StreamView.swift` (wire journal state)

**Interfaces:**
- Consumes: `JournalEntry` SwiftData model (Task 2), `ThoughtType` (Task 1), `SurfaceState` binding
- Produces: `JournalStreamView` — a `List` backed by `@Query` on `JournalEntry`, sorted by `createdAt` descending. Each row shows a small color dot, the entry text, and a timestamp. Tapping expands to show type label and timestamp. No counts, no badges, no unread indicators.

- [ ] **Step 1: Create `JournalEntryRow.swift`**

A compact row:
- Left: small circle filled with `entry.resolvedType.color` (10pt diameter)
- Center: entry text in `AppFonts.body`, max 2 lines
- Right: relative timestamp ("2h ago", "Yesterday")
- Expandable: tapping shows full text, type label, and exact timestamp
- Swipe action: "Move to Tasks" for reclassification (sets `userOverriddenType = "task"` and creates a corresponding `FocusTask`)

- [ ] **Step 2: Create `JournalStreamView.swift`**

```swift
struct JournalStreamView: View {
    @Query(sort: \JournalEntry.createdAt, order: .reverse) private var entries: [JournalEntry]
    @State private var typeFilter: ThoughtType?
}
```

If `typeFilter` is set, filter the query results client-side (or use a dynamic `#Predicate`). Show a horizontal row of filter dots at the top — one per `ThoughtType` that has entries. No counts on the dots. The spec says "tap a color dot to see only that type (optional, not encouraged)."

Add a search bar using `.searchable` modifier for finding past entries.

A "Back" button or swipe gesture returns to `.idle`.

The journal stream design: generous white space, no borders on rows, just the dot + text + time. Calm, unhurried, like a notebook.

- [ ] **Step 3: Wire into StreamView**

Replace the `.journal` placeholder. Add a navigation affordance from IdleView (a small journal icon or upward swipe gesture).

- [ ] **Step 4: Build and test**

Build and run. Create some journal entries via brain dump → verify they appear in the journal stream, sorted newest first, with correct color dots. Test the type filter. Test search.

- [ ] **Step 5: Commit**

```bash
git add River/Views/Journal/JournalStreamView.swift River/Views/Journal/JournalEntryRow.swift River/Views/StreamView.swift
git commit -m "feat: add journal stream view with color-coded entries and type filtering"
```

---

### Task 12: Journal Entry Reclassification

**Files:**
- Create: `River/Views/Journal/ReclassifySheet.swift`
- Modify: `River/Views/Journal/JournalEntryRow.swift` (add reclassify action)

**Interfaces:**
- Consumes: `JournalEntry`, `ThoughtType`, `ModelContext`
- Produces: `ReclassifySheet` — a small sheet with the type options as tappable chips. Selecting a type sets `entry.userOverriddenType`. Selecting "Task" additionally creates a `FocusTask` from the entry text and sets the override.

- [ ] **Step 1: Create `ReclassifySheet.swift`**

A compact sheet showing all `ThoughtType` cases as color-coded chips. The current type is highlighted. Tapping a different type:
- Sets `entry.userOverriddenType = newType.rawValue`
- If new type is `.task`: also creates a `FocusTask(title: entry.text)` in the model context
- Dismisses the sheet

- [ ] **Step 2: Add reclassify trigger to JournalEntryRow**

Add a context menu or long-press action on `JournalEntryRow` that presents `ReclassifySheet`. Also keep the swipe action "Move to Tasks" as a shortcut for the most common reclassification.

- [ ] **Step 3: Build and test**

Build and run. Long-press a journal entry → see reclassify sheet → change type → verify dot color updates. Move a worry to tasks → verify it appears in the focus queue.

- [ ] **Step 4: Commit**

```bash
git add River/Views/Journal/ReclassifySheet.swift River/Views/Journal/JournalEntryRow.swift
git commit -m "feat: add one-tap journal entry reclassification with type picker"
```

---

# Sub-Plan 4: Entry Points (Siri + Widget)

## File Structure

| Action | File | Responsibility |
|--------|------|---------------|
| Create | `River/Shared/DumpThoughtIntent.swift` | AppIntent for thought capture — shared across all entry points |
| Create | `River/Shared/AppShortcuts.swift` | `AppShortcutsProvider` surfacing `DumpThoughtIntent` to Siri |
| Create | `RiverWidget/CaptureWidget.swift` | Lock Screen / Home Screen widget for quick capture |
| Modify | `RiverWidget/RiverWidgetBundle.swift` | Register `CaptureWidget` |
| Modify | `project.yml` | Add new files to widget target sources |

---

### Task 13: DumpThoughtIntent (AppIntents)

**Files:**
- Create: `River/Shared/DumpThoughtIntent.swift`
- Create: `River/Shared/AppShortcuts.swift`

**Interfaces:**
- Consumes: App Group `UserDefaults` for staging captured thoughts
- Produces: `DumpThoughtIntent: AppIntent` with a `@Parameter` for thought text. When performed, writes the thought to App Group storage for async AI processing. `AppShortcutsProvider` with phrases like "Dump to River", "River thought". The intent works from Siri, Shortcuts, Action Button, and widget buttons.

- [ ] **Step 1: Create `DumpThoughtIntent`**

```swift
struct DumpThoughtIntent: AppIntent {
    static var title: LocalizedStringResource = "Dump Thought to River"
    static var description = IntentDescription("Capture a thought for River to sort")
    
    @Parameter(title: "Thought")
    var thought: String?
    
    func perform() async throws -> some IntentResult {
        // Store thought in App Group UserDefaults for async processing
        // Post Darwin notification to wake the app
    }
}
```

If `thought` is nil (Siri invoked without inline text), the intent should open the app to the capture view via a deep link. If `thought` has text, store it in App Group `UserDefaults` under a pending-thoughts queue key (array of JSON-encoded thoughts with timestamps). Post a Darwin notification so the app processes the queue on next foreground.

This file goes in `River/Shared/` so the widget target can also use it.

- [ ] **Step 2: Create `AppShortcutsProvider`**

```swift
struct RiverShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: DumpThoughtIntent(),
            phrases: ["Dump to \(.applicationName)", "\(.applicationName) thought"],
            shortTitle: "Dump Thought",
            systemImageName: "bubble.left.fill"
        )
    }
}
```

- [ ] **Step 3: Add pending thought processing to app launch**

In `RiverApp.swift` or `StreamView`, add logic to check for pending thoughts in App Group storage on `onAppear` / `scenePhase` change. For each pending thought, run `classifyDump()` and save results, then clear the queue.

- [ ] **Step 4: Build and verify Siri integration**

Build and run. Test: "Hey Siri, dump to River: I need to call the dentist" → verify thought is captured. Test: "Hey Siri, dump to River" (no text) → verify app opens to capture view.

- [ ] **Step 5: Commit**

```bash
git add River/Shared/DumpThoughtIntent.swift River/Shared/AppShortcuts.swift River/RiverApp.swift
git commit -m "feat: add DumpThoughtIntent for Siri, Shortcuts, and Action Button capture"
```

---

### Task 14: Lock Screen / Home Screen Capture Widget

**Files:**
- Create: `RiverWidget/CaptureWidget.swift`
- Modify: `RiverWidget/RiverWidgetBundle.swift` (register new widget)
- Modify: `project.yml` (verify widget sources include `DumpThoughtIntent`)

**Interfaces:**
- Consumes: `DumpThoughtIntent` from Task 13
- Produces: `CaptureWidget` — a small Lock Screen / Home Screen widget. Tapping it opens the app to the capture view (via `DumpThoughtIntent` with no text, which deep links to capture). Shows a simple "Dump" label with a mic icon. Optionally shows the count of today's captures as a subtle number.

- [ ] **Step 1: Create `CaptureWidget.swift`**

```swift
struct CaptureWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CaptureWidget", provider: CaptureTimelineProvider()) { entry in
            CaptureWidgetView(entry: entry)
        }
        .configurationDisplayName("Quick Capture")
        .description("Tap to dump a thought to River")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
    }
}
```

For Lock Screen (`.accessoryCircular`): a mic icon. Tapping opens the app via `DumpThoughtIntent`.
For Home Screen (`.systemSmall`): "What's on your mind?" with a mic icon, using `AppIntentTimelineProvider` with a button that triggers `DumpThoughtIntent`.

The timeline provider is static (no dynamic content needed — the widget is just a launch button).

- [ ] **Step 2: Register in widget bundle**

In `RiverWidgetBundle.swift`, add `CaptureWidget()` alongside the existing `FocusLiveActivity`.

- [ ] **Step 3: Verify `project.yml` sources**

Ensure `DumpThoughtIntent.swift` and `ThoughtType.swift` (from `River/Shared/`) are included in the RiverWidget target sources. The existing glob `River/Shared/**` should cover this — verify and adjust if needed.

- [ ] **Step 4: Build widget scheme and verify**

```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
```
Expected: PASS. Add the widget to Lock Screen in Simulator and verify it appears and tapping it opens the app.

- [ ] **Step 5: Commit**

```bash
git add RiverWidget/CaptureWidget.swift RiverWidget/RiverWidgetBundle.swift project.yml
git commit -m "feat: add Lock Screen and Home Screen capture widget"
```

---

### Task 15: On-Demand Task Breakdown

**Files:**
- Create: `River/Views/Stream/TaskBreakdownSheet.swift`
- Modify: `River/Services/PlanningPromptBuilder.swift` (add breakdown prompt)
- Modify: `River/Services/AIPlanningService.swift` (add `breakdownTask()` method)

**Interfaces:**
- Consumes: `FocusTask` (the large task to decompose), `AIPlanningService`, `ModelContext`
- Produces: `TaskBreakdownSheet` presented when user taps a multi-step task in the focus queue. `AIPlanningService.breakdownTask(title: String, context: PlanningContext) async throws -> [ProposedTask]` — returns concrete single-action subtasks (each Pomodoro-sized). The sheet shows the first 2-3 steps with approve/defer controls.

- [ ] **Step 1: Add breakdown prompt to `PlanningPromptBuilder`**

Add a new static method `breakdownPrompt(taskTitle: String, context: PlanningContext) -> String`. The prompt instructs the AI to decompose a large task into concrete first-action steps: each one Pomodoro or less, imperative verb, energy-aware sequencing. Only the first 2-3 steps should be fully detailed; the rest are listed as a deferred queue. Same JSON format as the task portion of the classification response.

- [ ] **Step 2: Add `breakdownTask()` to `AIPlanningService`**

```swift
func breakdownTask(title: String, context: PlanningContext) async throws -> [ProposedTask]
```

Calls Claude with the breakdown prompt and parses the response into `[ProposedTask]`.

- [ ] **Step 3: Create `TaskBreakdownSheet.swift`**

A sheet that shows:
- The original task title at top
- "This is a big one. Want me to break it down?" prompt
- "Yes, break it down" / "No, I'll work on it as-is" buttons
- On "Yes": shows loading state, then the first 2-3 subtasks with approve/defer controls
- Approving subtasks inserts them as `FocusTask` records (with `sortOrder` sequenced after the parent) and optionally marks the parent task as completed or deferred

Wire this sheet to appear when the user taps a task in the focus queue where `task.isMultiStep == true`. The AI sets `isMultiStep` during classification (Task 3) for tasks it estimates as multi-step projects.

- [ ] **Step 4: Build and test**

Build and run. Create a large task via brain dump (e.g., "Plan the product launch") → AI marks it as multi-step → tap it in focus queue → see breakdown sheet → approve subtasks → verify they appear in queue.

- [ ] **Step 5: Commit**

```bash
git add River/Views/Stream/TaskBreakdownSheet.swift River/Services/PlanningPromptBuilder.swift River/Services/AIPlanningService.swift
git commit -m "feat: add on-demand AI task breakdown for multi-step projects"
```

---

### Task 16: Unblock Mode (Help Me Think)

**Files:**
- Create: `River/Views/Stream/UnblockView.swift`
- Modify: `River/Services/PlanningPromptBuilder.swift` (add unblock prompt)
- Modify: `River/Services/AIPlanningService.swift` (add `unblockQuestion()` method)
- Modify: `River/Views/Stream/IdleView.swift` (wire "Help me think" button)
- Modify: `River/Views/StreamView.swift` (add `.unblocking` state)

**Interfaces:**
- Consumes: `AIPlanningService`, `SurfaceState` binding, time of day context
- Produces: `UnblockView` — a conversational view where the AI asks one question at a time, the user answers (voice or text), each answer flows into the stream as a classified thought, and the AI asks the next question based on the thread. `AIPlanningService.unblockQuestion(thread: [String], context: PlanningContext) async throws -> String` returns the next question. Add `.unblocking` case to `SurfaceState`.

- [ ] **Step 1: Add unblock prompt to `PlanningPromptBuilder`**

Add `unblockPrompt(thread: [String], context: PlanningContext) -> String`. The prompt:
- Instructs the AI to ask one short, specific question to draw out thoughts
- Not "How are you feeling?" (too vague) — more like "Is there anything you've been putting off?"
- Adapts to time of day: morning leans toward intention/planning, evening toward reflection/release
- Uses the conversation thread to follow the user's train of thought, not a fixed script
- Each question should be under 15 words
- After 3-5 exchanges or when the user says "done", the AI returns a signal to end

- [ ] **Step 2: Add `unblockQuestion()` to `AIPlanningService`**

```swift
func unblockQuestion(thread: [String], context: PlanningContext) async throws -> String
```

Sends the thread history and gets back the next question. Returns a special marker string (e.g., `"[DONE]"`) when the AI decides the session is complete.

- [ ] **Step 3: Create `UnblockView.swift`**

A calm conversational view:
- Shows the AI's question in large Cormorant Garamond text, centered
- Text input field below, or mic button for voice
- Each user answer is sent through `classifyDump()` to sort into the stream
- Then the next question is fetched via `unblockQuestion()`
- A "Done" button is always available to end early
- The view scrolls to show the conversation history subtly (small text above the current question)
- When done, shows the same confirmation as a regular dump ("5 thoughts captured, 2 tasks added")

Pro-gated (same gate as the brain dump mic).

- [ ] **Step 4: Wire into StreamView and IdleView**

Add `.unblocking` to `SurfaceState`. In IdleView, the "Help me think" link transitions to `.unblocking`. In StreamView, render `UnblockView` for that state.

- [ ] **Step 5: Build and test**

Build and run. From idle → tap "Help me think" → see first question → answer → see next question → answer → tap "Done" → see confirmation with captured thoughts → return to idle.

- [ ] **Step 6: Commit**

```bash
git add River/Views/Stream/UnblockView.swift River/Services/PlanningPromptBuilder.swift River/Services/AIPlanningService.swift River/Views/Stream/IdleView.swift River/Views/StreamView.swift
git commit -m "feat: add Unblock Mode — conversational AI for foggy-brain moments"
```

---

### Task 17: Final Integration + Cleanup

**Files:**
- Modify: `River/Views/PlanView.swift` (remove or redirect to StreamView)
- Modify: `project.yml` (if any source changes needed)
- Verify: all schemes build

**Interfaces:**
- Consumes: everything from Tasks 1-16
- Produces: a clean, buildable project where the old `PlanView` is no longer the entry point and the tab-based navigation is fully replaced.

- [ ] **Step 1: Remove old PlanView tab references**

`PlanView.swift` can be kept as a file for reference but should no longer be referenced from `ContentView`. Since `ContentView` was already updated in Task 5 to use `StreamView`, verify there are no remaining references to `PlanView` in the navigation flow. If `PlanView` is completely superseded by the new StreamView + RecordingView + ReviewView flow, mark it for deletion or leave it disconnected.

- [ ] **Step 2: Verify all schemes build**

```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' build
xcodebuild -project River.xcodeproj -scheme RiverMac -destination 'platform=macOS' build
xcodebuild -project River.xcodeproj -scheme RiverWatch -destination 'platform=watchOS Simulator,name=Apple Watch Series 11 (46mm)' build
```
Expected: All PASS.

- [ ] **Step 3: Run the app end-to-end in Simulator**

Full flow test:
1. Launch → see idle view (no tabs, mic button centered)
2. Tap mic → record → stop → see classification results
3. Approve tasks → see confirmation → return to idle
4. Open task queue → tap a task → start focus → see focus view
5. Tap Quick Dump during focus → dump a thought → return to focus
6. End focus → return to idle
7. Navigate to journal → see entries with color dots
8. Navigate to settings → verify all settings work
9. Test deep link: `river://dump` → opens capture
10. Test deep link: `river://pomodoro/start` → starts timer

- [ ] **Step 4: Final commit**

```bash
git add -A
git commit -m "feat: complete River redesign — single-surface navigation, AI classification, journal stream"
```

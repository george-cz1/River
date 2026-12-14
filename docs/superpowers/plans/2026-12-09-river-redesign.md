# River Visual Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reshape every iOS view to match the white-canvas, waveform-first design in spec Section 4 — new color system, SF Pro typography, organic waveform component, gesture navigation, and flat component tokens.

**Architecture:** Reshape in-place. No model or service changes. Task 1 replaces the design tokens (colors, fonts, styles). Task 2 adds one new Canvas component (WaveformView). Tasks 3–7 restyle every view using those tokens. The existing single-surface state machine (StreamView → SurfaceState enum) stays; we add swipe gestures for navigation and remove the bottom bar.

**Tech Stack:** SwiftUI, Canvas (TimelineView), Swift 6.0 strict concurrency, iOS 17.0+

**Spec:** `docs/superpowers/specs/2026-12-07-river-redesign-design.md` (Section 4: Design Direction)

## Global Constraints

- iOS 17.0+, macOS 14.0+, watchOS 10.0+ — all three schemes must build after every task
- Swift 6.0 strict concurrency — services are `@Observable @MainActor`, views on MainActor
- `Theme.swift` and `River/Shared/` are compiled into River, RiverMac, RiverWidget, and RiverWatch — all color/font changes must be platform-safe
- Keep Cormorant Garamond (`CormorantGaramond-Light`) for the timer display only. All other text uses the system font (SF Pro)
- No model changes, no service changes, no API changes in this plan
- Dark mode: provide reasonable inversions of the spec's light palette (the spec defines light mode only)
- Pro gating: the mic button's Pro gate must survive the IdleView redesign (free users see upgrade prompt, not recording)
- After any `project.yml` edit, run `xcodegen generate` before building
- Verification for every task: `xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 15' build` (and spot-check RiverMac and RiverWatch)

## Review Focus

1. **Mac/Watch build breaks** — Theme.swift and ThoughtType.swift are shared across all targets. Every color/font token change must compile on macOS and watchOS. `#if os(iOS)` for any iOS-only API.
2. **Waveform frame rate on older devices** — Canvas drawing 7 strands with 4-octave fbm at 60fps could lag on iPhone 12/SE. The implementer should profile and consider reducing octaves or strands if needed.
3. **Swipe gesture vs. scroll conflict** — The swipe-down gesture to open journal must not fight with ScrollView's scroll on screens that have scrollable content. Only attach the drag gesture on the idle state.
4. **Pro gating preserved after IdleView redesign** — The mic button tap must still check `purchaseManager.isPro` and show `ProUpgradeView` for free users. The text-submit path must still create a plain `FocusTask` for free users (no AI classification).
5. **Accessibility after navigation removal** — Removing the bottom bar and settings gear removes VoiceOver landmarks. Each removed button's action must have an accessibility-reachable alternative (settings via "..." or accessibility action on the view).

---

### Task 1: Theme Foundation

Replace the color system, typography, and component styles across the shared theme layer.

**Files:**
- Modify: `River/Theme.swift` (entire file)
- Modify: `River/Shared/ThoughtType.swift:9-16` (hex constants)
- Modify: `project.yml` (remove Nunito font file references)

**Interfaces:**
- Consumes: nothing (foundation task)
- Produces: `AppColors.background`, `.textPrimary`, `.textSecondary`, `.textMuted`, `.surface`, `.divider`, `.accent`, `.sage` (alias for accent); `AppFonts.display(size:)`, `.body`, `.caption`, `.caption2`, `.timerDisplay(size:)`; `PrimaryButtonStyle`, `GhostButtonStyle`, `CardStyle`; `ThoughtType.color` for all 8 types

- [ ] **Step 1: Replace `AppColors` in `Theme.swift`**

Remove theme-driven computed properties. Replace with fixed adaptive colors from the spec:

| Token | Light | Dark |
|-------|-------|------|
| `background` | `#FFFFFF` | `#111111` |
| `textPrimary` | `#1A1A1A` | `#F0F0F0` |
| `textSecondary` | `#999999` | `#666666` |
| `textMuted` | `#CCCCCC` | `#333333` |
| `surface` | `#F6F6F6` | `#1A1A1A` |
| `divider` | `#F0F0F0` | `#222222` |
| `accent` | `#1A1A1A` | `#F0F0F0` |

Keep `destructive` (`#C97064`), `completed` (`#8E8E93`), `success` → rename to `breakPhase` and use `#4A8B9C`. Legacy aliases (`sage`, `sageSoft`, `river`, `riverSoft`, `focusBlue`, etc.) all point to `accent` or `surface` respectively so no call sites break. Keep the `adaptiveColor(light:dark:)` helper and the `Color(hex:)` extension. Keep `ThemeManager` and `AppTheme` infrastructure intact but unused — do not delete them.

- [ ] **Step 2: Replace `AppFonts` in `Theme.swift`**

Replace Nunito references with system font:

| Property | Before | After |
|----------|--------|-------|
| `timerDisplay(size:)` | `CormorantGaramond-Light` | No change (keep) |
| `display(size:)` | (new) | `.system(size: size, weight: .light)` — default 28 |
| `title` | `Nunito-SemiBold` 22 | `.system(size: 22, weight: .semibold)` |
| `headline` | `Nunito-Medium` 17 | `.system(size: 17, weight: .medium)` |
| `body` | `Nunito-Regular` 17 | `.system(size: 17, weight: .regular)` |
| `caption` | `Nunito-Regular` 12 | `.system(size: 12, weight: .regular)` |
| `caption2` | `Nunito-Regular` 11 | `.system(size: 11, weight: .regular)` |

Add `display(size:)` as a new static method for screen prompts ("What's on your mind?"). The spec uses it at 26–28px, Light weight.

- [ ] **Step 3: Update component styles in `Theme.swift`**

`PrimaryButtonStyle`: background color → `AppColors.accent` (black), foreground → `.white`, corner radius → 14px (from 16). Remove the `color` parameter — primary buttons are always black.

`GhostButtonStyle`: foreground → `AppColors.textSecondary` (#999). Remove the `color` parameter.

`CardStyle`: remove the border overlay stroke. Keep surface background and 16px corner radius. The spec says "No hard borders" — hierarchy from spacing only. But keep the modifier available for review task cards, which the spec allows a 1px `#F0F0F0` border (spec Section 4.8).

- [ ] **Step 4: Update `ThoughtType` colors in `ThoughtType.swift`**

Replace the hex constants at lines 9–16:

| Type | Before | After |
|------|--------|-------|
| task | `#7FA88C` | `#1A1A1A` |
| reminder | `#E8954A` | `#2DB5A0` |
| idea | `#D4A843` | `#D4A843` (unchanged) |
| worry | `#D86F6F` | `#C97064` |
| reflection | `#9B7FC9` | `#9080C0` |
| gratitude | `#5DAA6E` | `#5AAF7A` |
| venting | `#8E8E93` | `#AAAAAA` |
| decision | `#5B8FD9` | `#5A8FCC` |

- [ ] **Step 5: Remove Nunito font files from `project.yml` and regenerate**

In `project.yml`, remove the three Nunito font file entries (`Nunito-Regular.ttf`, `Nunito-Medium.ttf`, `Nunito-SemiBold.ttf`) from the resources and from `UIAppFonts` / font info plist entries. Keep `CormorantGaramond-Light.ttf`. Run `xcodegen generate`.

- [ ] **Step 6: Build all three schemes**

```bash
xcodegen generate
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 15' build
xcodebuild -project River.xcodeproj -scheme RiverMac -destination 'platform=macOS' build
xcodebuild -project River.xcodeproj -scheme RiverWatch -destination 'platform=watchOS Simulator,name=Apple Watch Series 9 (45mm)' build
```

All three must succeed. Fix any compilation errors from the font/color changes.

- [ ] **Step 7: Commit**

```bash
git add River/Theme.swift River/Shared/ThoughtType.swift project.yml River.xcodeproj
git commit -m "feat(theme): replace color system and typography for redesign

White canvas (#FFFFFF), black accents (#1A1A1A), system font replacing
Nunito, flat component tokens. Spec Section 4.2/4.4/4.8."
```

---

### Task 2: WaveformView Component

Create the organic multi-strand waveform — River's signature visual element.

**Files:**
- Create: `River/Views/Stream/WaveformView.swift`

**Interfaces:**
- Consumes: nothing (self-contained Canvas view)
- Produces: `WaveformState` enum (`idle`, `listening`, `processing`); `WaveformView(state: WaveformState, audioLevel: CGFloat)` where `audioLevel` is 0.0–1.0, used only in `.listening` state

- [ ] **Step 1: Create `WaveformView.swift` with the state enum and Canvas**

`WaveformState` enum: `idle`, `listening`, `processing`.

`WaveformView` is a `TimelineView(.animation)` wrapping a `Canvas`. It draws 7 strands, each defined by:

| Strand | Color (from spec) | Seed offset |
|--------|-------------------|-------------|
| 1 | `rgb(45, 190, 170)` teal | 0.0 |
| 2 | `rgb(70, 170, 200)` cyan | 17.3 |
| 3 | `rgb(90, 155, 215)` blue | 31.7 |
| 4 | `rgb(130, 140, 200)` blue-purple | 42.1 |
| 5 | `rgb(170, 130, 180)` purple | 56.9 |
| 6 | `rgb(200, 150, 140)` coral | 73.4 |
| 7 | `rgb(55, 180, 185)` sky | 89.2 |

**Physics per the spec:**
- Fractal noise: 4-octave fBm. Use a simple hash-based noise function (no external library). Each strand samples `noise(x * frequency + seed + time * speed)` at ~40 points across the width.
- Gaussian envelope: `exp(-x² * 2.2)` where x is normalized to [-1, 1] from edge to edge. Concentrates amplitude in the center.
- State-dependent parameters via lerp (0.04/frame):

| Parameter | Idle | Listening | Processing |
|-----------|------|-----------|------------|
| Amplitude | 3–7px | 15–40px | 8–15px |
| Speed multiplier | 0.25 | 1.4 | 0.5 |
| Opacity | 0.12–0.30 | 0.28–0.60 | 0.18–0.35 |
| Line width | 0.7px | 1.2–1.8px | 0.9px |

Each strand gets a per-strand opacity and line-width variation using `sin(time * uniqueRate)`.

In `.listening` state, add pulse modulation: `sin(time * 4.2)` multiplied by `audioLevel` adds energy bursts.

Draw each strand as a `Path` with `addLines` through the sampled points, stroked with the strand's color at the computed opacity and width.

The view's preferred height: 120pt. Width: fill parent (no horizontal margins, per spec).

- [ ] **Step 2: Build to verify**

```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 15' build
```

- [ ] **Step 3: Commit**

```bash
git add River/Views/Stream/WaveformView.swift
git commit -m "feat: add organic multi-strand WaveformView component

7-strand Canvas with 4-octave fBm noise, Gaussian envelope, three
states (idle/listening/processing) with lerp transitions. Spec 4.3."
```

---

### Task 3: Stream Surface (Idle + Recording + Processing)

Reshape the three stream states to match the spec wireframes — waveform-centered, gesture navigation, no chrome.

**Files:**
- Modify: `River/Views/Stream/IdleView.swift` (full redesign)
- Modify: `River/Views/Stream/RecordingView.swift` (full redesign)
- Modify: `River/Views/StreamView.swift:~45-70` (processing state views, add gesture navigation)

**Interfaces:**
- Consumes: `AppColors.*`, `AppFonts.display(size:)` (Task 1); `WaveformView(state:audioLevel:)` (Task 2)
- Produces: redesigned idle, recording, and processing screens. IdleView's public interface (`surfaceState` binding, `onSubmitText`, `onOpenSettings` callbacks) is preserved.

- [ ] **Step 1: Redesign `IdleView.swift`**

Replace the entire body layout to match spec Section 4.5 "Stream — Idle":

Layout (VStack, centered):
1. "What's on your mind?" — `AppFonts.display(size: 28)`, `AppColors.textPrimary`, centered
2. "tap to talk, or type" — `AppFonts.caption`, `AppColors.textSecondary`
3. `WaveformView(state: .idle, audioLevel: 0)` — full width, no horizontal padding
4. Mic button — 56px black circle (`AppColors.accent`), white `mic.fill` icon (20pt). Keep the existing Pro gate: non-Pro tap → `showUpgrade = true`
5. Text input pill — `#F6F6F6` background, 28px corner radius (pill shape), no shadow. Keep the existing `typedText` state and submit logic
6. For the "Help me think" (unblock mode) link: replace the text button with a long-press gesture on the mic button (`.onLongPressGesture(minimumDuration: 0.5)` → `surfaceState = .unblocking`). Pro-gated.

Remove: `topBar` (settings gear), `bottomBar` (journal/focus buttons). Replace with:
- Swipe-down gesture → `surfaceState = .journal` (a `DragGesture` that triggers when vertical translation exceeds 100pt downward, only in idle state). In StreamView, the `.journal` case's transition should use `.move(edge: .bottom)` so the journal appears to pull down from above (spec 4.7: "Journal pulls down like a drawer").
- Settings access: add a small "..." button (12pt, `AppColors.textMuted`) at the top-right corner, calls `onOpenSettings()`

The "Return to focus" banner stays but restyled: use `AppColors.accent` text on `AppColors.surface` capsule background.

Background: `Color.white.ignoresSafeArea()` (not `AppColors.background` — the spec says every screen starts from `#FFFFFF`). Actually, use `AppColors.background` since it resolves to `#FFFFFF` in light mode and `#111111` in dark, which respects dark mode.

- [ ] **Step 2: Redesign `RecordingView.swift`**

Replace layout to match spec Section 4.5 "Stream — Listening":

Layout (VStack, centered):
1. "I'm listening" — `AppFonts.display(size: 28)`, `AppColors.textPrimary`
2. "say whatever comes to mind" — `AppFonts.caption`, `AppColors.textSecondary`
3. `WaveformView(state: .listening, audioLevel: recordingService.normalizedLevel)` — full width
4. Stop button — 56px black circle, white square icon (12px rounded rect). The existing `onFinished`, `onCancel`, `onError` callbacks stay.
5. Recording duration — `AppFonts.caption`, `AppColors.textSecondary`, below button

Remove: the existing `RecordingWaveformView` (bar visualization). The new `WaveformView` replaces it.

Keep: auto-start recording on `.task`, recording service state monitoring via `onChange`.

Wire up `recordingService.normalizedLevel` → `WaveformView.audioLevel`. If `AudioRecordingService` doesn't expose a normalized 0–1 audio level, the implementer adds a computed property that normalizes the existing `audioLevels` array's last value.

- [ ] **Step 3: Restyle processing states in `StreamView.swift`**

In StreamView's `content` ViewBuilder, the `.transcribing` and `.classifying` cases currently show a VStack with a pulsing icon and text. Replace with:

`.transcribing`: VStack with "Listening..." text (`AppFonts.display(size: 28)`) + WaveformView(state: .processing)

`.classifying`: VStack with "Sorting your thoughts" / "finding where everything goes" text + WaveformView(state: .processing)

No icon, no pulsing circle. The waveform IS the loading indicator (spec Section 4.7).

- [ ] **Step 4: Build and verify**

```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 15' build
```

- [ ] **Step 5: Commit**

```bash
git add River/Views/Stream/IdleView.swift River/Views/Stream/RecordingView.swift River/Views/StreamView.swift
git commit -m "feat: redesign stream surface — waveform idle, listening, processing

White canvas, 56px black mic, full-width waveform, gesture nav (swipe
down → journal, long press → unblock). Spec 4.5/4.6."
```

---

### Task 4: Review + Confirmation Views

Apply the new color system to the post-dump review flow.

**Files:**
- Modify: `River/Views/Stream/ReviewView.swift`
- Modify: `River/Views/Stream/ConfirmationView.swift`

**Interfaces:**
- Consumes: `AppColors.*`, `AppFonts.*` (Task 1)
- Produces: restyled ReviewView and ConfirmationView. Public interfaces unchanged.

- [ ] **Step 1: Restyle `ReviewView.swift`**

Per spec Section 4.5 "Review":

- Background: `AppColors.background`
- "Here's what I heard" heading: change from `AppFonts.timerDisplay(size: 34)` → `AppFonts.display(size: 28)` (system Light, not Cormorant — Cormorant is timer only)
- Section labels ("Tasks", "Captured"): `AppFonts.caption`, `AppColors.textSecondary`
- Primary action button ("Add all to Today"): change from sage background to `AppColors.accent` (#1A1A1A) with `.white` foreground, corner radius 14px. Use `PrimaryButtonStyle()`.
- "Discard" button: `AppColors.textSecondary` (#999), no destructive color
- `ReviewTaskRow` card: remove `CardStyle` border overlay. Use `AppColors.background` with 1px `AppColors.divider` border and 12px corner radius (per spec Section 4.8 task card token)
- Toggle circle colors: use `AppColors.accent` for checked state (was sage)
- Transcript disclosure: use `AppColors.textSecondary` for chevron

- [ ] **Step 2: Restyle `ConfirmationView.swift`**

- Checkmark icon: change from `AppColors.sage` → `AppColors.accent`
- "Captured, sorted, you're free." text: change from `AppFonts.timerDisplay(size: 28)` → `AppFonts.display(size: 28)` (system Light, not Cormorant)
- Summary text: `AppFonts.body`, `AppColors.textSecondary`
- Keep: 2-second auto-dismiss, tap to dismiss, fade-in animation

- [ ] **Step 3: Build and verify**

```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 15' build
```

- [ ] **Step 4: Commit**

```bash
git add River/Views/Stream/ReviewView.swift River/Views/Stream/ConfirmationView.swift
git commit -m "feat: restyle review and confirmation views

Black primary button, system font for headings, flat task cards with
subtle divider border. Spec 4.5/4.8."
```

---

### Task 5: Focus + Task Views

Simplify the focus timer view per the spec and restyle the task list.

**Files:**
- Modify: `River/Views/FocusView.swift` (significant simplification)
- Modify: `River/Views/TaskListView.swift`
- Modify: `River/Views/Stream/QuickDumpSheet.swift`

**Interfaces:**
- Consumes: `AppColors.*`, `AppFonts.*` (Task 1)
- Produces: simplified FocusView, restyled TaskListView and QuickDumpSheet. Public interfaces unchanged.

- [ ] **Step 1: Simplify `FocusView.swift`**

Per spec Section 4.5 "Focus (Timer Active)":

Replace `activeTimerView` layout. Remove:
- Phase label capsule (WORK/SHORT BREAK/LONG BREAK badge)
- Circular timer ring (220x220 circle with progress arc) — the entire `CircularTimerView` usage
- Pomodoro progress dots (`CycleDot` HStack)
- Reset button
- Secondary capsule buttons ("Quick Dump" text, "Tasks" text)

New layout (VStack, centered, generous spacing):
1. Timer display: `AppFonts.timerDisplay(size: 64)` (Cormorant Garamond), `AppColors.textPrimary`, centered. Use `timerService.formattedTime`.
2. Task title: `AppFonts.body`, `AppColors.textPrimary`, centered, 2-line max. Show `timerService.focusedTaskTitle`.
3. Estimate: `AppFonts.caption`, `AppColors.textSecondary`. Show "~N min" from the task's `estimatedMinutes` if available.
4. Three bottom action buttons in an HStack:
   - Pause/Play: 48px circle, `AppColors.accent` fill, white icon (`pause.fill` / `play.fill`)
   - Skip: 48px circle, `AppColors.surface` fill, `AppColors.textSecondary` icon (`forward.fill`)
   - Quick Dump: 48px circle, `AppColors.surface` fill, `AppColors.textSecondary` icon (`brain.head.profile`)
5. "End Focus" text button at bottom: `AppFonts.caption`, `AppColors.textSecondary`

Keep: phase completion haptic feedback, app foreground/background handlers, sheet presentations for QuickDumpSheet and TaskQueueContent. Keep `noFocusState` (EmptyStateView) but restyle it.

- [ ] **Step 2: Restyle `TaskListView.swift`**

Apply new color tokens:
- Background: `AppColors.background`
- Task row text: `AppFonts.body`, `AppColors.textPrimary`
- Completed tasks: `AppColors.completed` with strikethrough
- Swipe actions: keep existing functionality, use `AppColors.accent` and `AppColors.destructive`
- Remove any `CardStyle` borders on individual task rows — use spacing for hierarchy
- Focus card at top: use `AppColors.accent` for the focus indicator

- [ ] **Step 3: Restyle `QuickDumpSheet.swift`**

Apply new color tokens and fonts:
- Use `AppFonts.display(size:)` for the sheet heading
- Use `AppFonts.body` for text input
- Mic button: 44px black circle (smaller than the main mic, since this is a sheet)
- Primary action button: `PrimaryButtonStyle()` (black)
- Background: `AppColors.background`

- [ ] **Step 4: Build and verify**

```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 15' build
```

- [ ] **Step 5: Commit**

```bash
git add River/Views/FocusView.swift River/Views/TaskListView.swift River/Views/Stream/QuickDumpSheet.swift
git commit -m "feat: simplify focus view, restyle task list and quick dump

Remove progress ring and phase badges, center on timer number.
Three bottom actions: pause, skip, quick dump. Spec 4.5."
```

---

### Task 6: Journal Views

Apply the minimal journal stream styling — dots, text, timestamps, no decoration.

**Files:**
- Modify: `River/Views/Journal/JournalStreamView.swift`
- Modify: `River/Views/Journal/JournalEntryRow.swift`
- Modify: `River/Views/Journal/ReclassifySheet.swift`

**Interfaces:**
- Consumes: `AppColors.*`, `AppFonts.*` (Task 1); `ThoughtType.color` (Task 1 updated values)
- Produces: restyled journal stream. Public interfaces unchanged.

- [ ] **Step 1: Restyle `JournalStreamView.swift`**

Per spec Section 4.5 "Journal Stream":

- Heading: "Your thoughts" — `AppFonts.display(size: 28)`, `AppColors.textPrimary`
- Background: `AppColors.background`
- Filter dots: 8px circles using `ThoughtType.color` (the updated hex values from Task 1)
- Remove any card styling, borders, or shadows on the list
- Ensure entries are a pure list: dot, text, timestamp — separated by spacing only
- Search bar: `AppColors.surface` background, 28px pill corner radius

- [ ] **Step 2: Restyle `JournalEntryRow.swift`**

Per spec Section 4.5:

- Color dot: 8px circle, `entry.resolvedType.color`
- Entry text: `AppFonts.body`, `AppColors.textPrimary`
- Timestamp: `AppFonts.caption`, `AppColors.textSecondary`
- No card background, no border, no shadow — just content on the white canvas
- Expanded state: show timestamp, type label, any context — all in `AppColors.textSecondary`

- [ ] **Step 3: Restyle `ReclassifySheet.swift`**

Apply new color tokens:
- Chip grid: use `ThoughtType.color` for dot indicators
- Selected state: `AppColors.accent` border
- Background: `AppColors.background`
- Text: system font

- [ ] **Step 4: Build and verify**

```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 15' build
```

- [ ] **Step 5: Commit**

```bash
git add River/Views/Journal/
git commit -m "feat: restyle journal stream — minimal dots, no decoration

8px color dots, pure text list, no cards or borders. Spec 4.5."
```

---

### Task 7: Settings + Shared Components + Remaining Views

Apply the new theme to every remaining view and shared component. Final build verification across all schemes.

**Files:**
- Modify: `River/Views/SettingsView.swift`
- Modify: `River/Views/ProUpgradeView.swift`
- Modify: `River/Views/HistoryView.swift`
- Modify: `River/Views/ThemePickerView.swift`
- Modify: `River/Views/SoundSettingsView.swift`
- Modify: `River/Views/AppBlockingSettingsView.swift`
- Modify: `River/Views/DeletedTasksView.swift`
- Modify: `River/Views/DurationPickerSheet.swift`
- Modify: `River/Views/Stream/ConfirmationView.swift` (if not fully covered in Task 4)
- Modify: `River/Views/Stream/UnblockView.swift`
- Modify: `River/Views/Stream/TaskBreakdownSheet.swift`
- Modify: `River/Shared/Components/CircleButton.swift`
- Modify: `River/Shared/Components/EmptyStateView.swift`
- Modify: `River/Shared/Components/StatCard.swift`
- Modify: `River/Shared/Components/CycleDot.swift` (may be unused after Task 5 — verify)

**Interfaces:**
- Consumes: `AppColors.*`, `AppFonts.*` (Task 1)
- Produces: fully themed app across all views and components

- [ ] **Step 1: Restyle `SettingsView.swift`**

- Background: `AppColors.background`
- Section headers: `AppFonts.caption`, `AppColors.textSecondary`
- Row labels: `AppFonts.body`, `AppColors.textPrimary`
- Row values/chevrons: `AppColors.textSecondary`
- Pro lock icons: `AppColors.textMuted`
- Navigation titles: system font (SwiftUI default handles this)
- `DurationRow` tappable rows: use `AppColors.surface` for subtle row background, no border

- [ ] **Step 2: Restyle remaining views**

Apply the same pattern to each file — replace `AppColors.sage`/`sageSoft` references with `AppColors.accent`/`AppColors.surface`, replace `AppFonts.timerDisplay` usage on non-timer text with `AppFonts.display`, ensure background is `AppColors.background`:

- `ProUpgradeView`: primary CTA → `PrimaryButtonStyle()` (black), feature list text → system font
- `HistoryView`: stat cards → `AppColors.surface` background, no border; dates/labels → `AppColors.textSecondary`
- `ThemePickerView`: keep functional but note themes now primarily affect future waveform palette — no visible accent color change. Use `AppColors.surface` for card backgrounds.
- `SoundSettingsView`, `AppBlockingSettingsView`, `DeletedTasksView`: standard settings restyle (surface backgrounds, system font, secondary text color)
- `UnblockView`: AI question text → `AppFonts.display(size: 22)`, input field → `AppColors.surface` pill, action buttons → `AppColors.accent`
- `TaskBreakdownSheet`: step text → `AppFonts.body`, action buttons → `PrimaryButtonStyle()`

- [ ] **Step 3: Restyle shared components**

- `CircleButton`: accept `fill` and `iconColor` as parameters. Default fill → `AppColors.surface`, default icon → `AppColors.textSecondary`. FocusView's play/pause button passes `AppColors.accent` fill with `.white` icon.
- `EmptyStateView`: icon → `AppColors.textMuted`, title → `AppFonts.headline`, message → `AppColors.textSecondary`
- `StatCard`: background → `AppColors.surface`, value → `AppColors.textPrimary`, label → `AppColors.textSecondary`, no border
- `CycleDot`: check if still used anywhere after Task 5's FocusView simplification. If unused, leave it — no deletion needed.

- [ ] **Step 4: Build all three schemes and verify**

```bash
xcodebuild -project River.xcodeproj -scheme River -destination 'platform=iOS Simulator,name=iPhone 15' build
xcodebuild -project River.xcodeproj -scheme RiverMac -destination 'platform=macOS' build
xcodebuild -project River.xcodeproj -scheme RiverWatch -destination 'platform=watchOS Simulator,name=Apple Watch Series 9 (45mm)' build
```

All three must succeed. This is the final build gate for the redesign.

- [ ] **Step 5: Commit**

```bash
git add River/Views/ River/Shared/Components/
git commit -m "feat: apply redesign theme to settings, components, and remaining views

Complete visual overhaul — every view uses the new white canvas, black
accent, system font design system. All schemes build clean."
```

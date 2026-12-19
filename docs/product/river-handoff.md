# River | Shared project brief for George, Claude and Codex

Updated 18 December 2026 · First conversation to Flow · See the roadmap for current checks

**Returning to River?** Start with the [roadmap](roadmap.md) and [decisions](decisions.md). Check the latest working files and any newer discussion before taking over. Direct chats and Switchboard do not automatically share conversation history.

## Start here

George is the product owner and first tester. **Free your mind** is River’s promise. Someone with a busy, distracted mind should be able to speak out of order, trust River to remember what matters, and know what to do next. A first-time user may be curious, impatient or unable to recall anything on demand.

- **Stream** is the conversation with a thinking partner. Voice comes first, typing is available. Keep the current question visible while recording. Use plain language, a quiet white interface and the waveform for feedback.
- **Thoughts** organizes ideas, worries, reflections and decisions for later retrieval. A chronological transcript alone does little for the user. Some code still calls this Journal.
- **Flow** helps people act on commitments, see a week and focus on one step. Distinguish a possibility from a promise, a deadline from a reminder, and waiting from active work.
- **Memory** supplies relevant background. A memory excerpt, a visible Thought and a Flow item serve different purposes. One utterance can support several or none. Ground each in the person’s own words and respect privacy, consent, corrections and explicit stops.

River is intended to be a paid product. Prioritize the experience, measure cost and latency, and keep the pre-subscription demo free of paid inference. The current conversation model is GPT-6 Luna via River’s Worker. Claude Code and Codex are development collaborators. The earlier Haiku replay tested the previous prompt. It did not settle model choice.

## Verify the workspace

Run `pwd`, `git branch --show-current` and `git status --short`. Use the checkout ending in `River/.claude/worktrees/feature+river-redesign` on branch `worktree-feature+river-redesign`. The root checkout and timer-era descriptions can mislead. Much of the current implementation and documentation is uncommitted. Inspect the working files directly. Preserve existing edits. The separate sibling repository `River-backend` contains the Worker.

Read [brand voice](08-brand-voice.md), the opening sections of [Guided Mind Dump](34-guided-mind-dump.md) and [Claude’s recommendations](mind-sweep-improvements.md). The last document is a proposal. The current code supersedes parts of the earlier Stage 3 description. Use the [index](README.md) for other features.

## What changed and what we know

The first conversation evolved from a profile interview into a guided mind sweep. Later Stream conversations are a separate design decision. Earlier work separated memory extraction from filing, added a bounded map of cues and topics, and expanded guided history to ten recent exchanges. Claude’s latest revision added stronger prompts to explore different life areas, instructions for when to finish, a capture count and a review nudge.

In the previous phone test the conversation stalled after one blank. In the latest test, River moved through three unproductive cues before uncovering meaningful topics. George rated it the best experience so far. Preserve that ability to lead. This is one person’s test, with potentially fictional details. It does not establish typical user behaviour.

**Latest phone evidence, summarized without transcripts**

- One opening and 15 voice replies. All requests succeeded. The displayed replies matched Luna’s text. The log showed 18 Flow entries including goals and steps, zero visible Thoughts and 11 temporary memory excerpts. Nine excerpts carried a project label.
- Every voice response had an empty `thoughts` array. For this session the omission was already present in the model output. This alone cannot establish that storage and rendering work on nonempty responses.
- Two alternative ways to pursue a hobby became separate tasks. A vague acknowledgement was saved as a project. A late stretch of questions drifted into troubleshooting one project. The last response offered advice without a next invitation or a review signal.
- The average voice turn took about 11.5 seconds, including 2.2 seconds of transcription and 7.6 seconds for the main AI request. The longest was 23.5 seconds. Measure the remaining overhead before attributing it to a cause.

## Current investigation

How can River preserve meaningful thoughts and avoid inflating the task list while keeping the improved conversation? Compare alternatives independently. Separate what the evidence proves from proposed fixes. George approved the test sequence. The final implementation is still open.

| Trace | Where to look |
| --- | --- |
| Prompt, evidence validation, session state and end conditions | [StreamPolicy.swift](../../River/Models/StreamPolicy.swift) — StreamDialogue.request, StreamDialogue.read, GuidedDump |
| Request assembly, parsing, persistence and receipts | [StreamView.swift](../../River/Views/StreamView.swift) and [ThoughtClassificationService.swift](../../River/Services/ThoughtClassificationService.swift) |
| Independent memory extraction | [StreamMemory.swift](../../River/Services/StreamMemory.swift) — guidedEntries and [ConversationMemory.swift](../../River/Models/ConversationMemory.swift) |
| Count, question and review | [ConfirmationView.swift](../../River/Views/Stream/ConfirmationView.swift) — GuidedDumpView |
| Offline checks | [GuidedDumpChecks](../../Checks/GuidedDumpChecks.swift), [GuidedContextChecks](../../Checks/GuidedContextChecks.swift), [GuidedMemoryChecks](../../Checks/GuidedMemoryChecks.swift) |

Check whether Luna receives the counts its instructions refer to. Distinguish invited areas from disclosed facts and submitted turns from saved items. Test mixed speech, alternatives, corrections, a blank, an explicit end and a legitimate turn with nothing to save. Include an example with nonempty model output to exercise the downstream path. Offline fixtures verify client behaviour. Assess conversational quality separately.

## Working together

The initial independent reviews are complete. Cite working files and distinguish observed results from hypotheses. George chooses the approach. Agree who owns each edit and who reviews before writing. Keep credentials and private device traces out of the room and repository. Use fictional or redacted examples. After a milestone update the roadmap and decisions. Update this brief when product direction or architecture changes.

## Automatic handoffs on George’s Mac

The River hooks read the latest project notes, document excerpts, observed file changes and recent agent reports from the local Switchboard room. They run at session start, on a new prompt and after supported Switchboard tool calls. Unchanged context is normally skipped. At turn end they record changed file paths. A stopped or busy session does not receive a live push. Check the date on each report and the actual files before acting.

The local helper is in the main River checkout under `.river-handoff/`. Run `/usr/bin/python3 -I .river-handoff/bridge.py show` there for a snapshot. It can work from local notes when Switchboard is unavailable. The last six milestone notes are kept locally. The newest three are included automatically. Keep long-term decisions in the shared documents. Only project-safe information belongs in #river and notes because both providers can receive this context. The helper does not copy private transcripts or post messages.

To turn this off, remove only the entries invoking the River bridge in each checkout’s `.codex/hooks.json` and `.claude/settings.local.json` and remove the bridge paragraph from the project instructions. Preserve any unrelated settings.

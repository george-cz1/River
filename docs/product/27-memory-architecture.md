# River memory and conversation continuity

Research and code audit · 17 December 2026 · iOS redesign worktree

**Decision. Keep the on-device store, the current model and hybrid recall. Give Stream a durable record of what the conversation is doing.** Fix that path first, then improve how personal facts change over time. Evaluate a different memory engine only if the remaining errors point to retrieval.

## What broke

The interrupted session and a possible cold-start bug are different cases. In the inspected run the fourth answer reached review, the introduction was marked finished, and the approved profile reached both later requests. A fresh project opening was offered. Its question was absent from the request containing the user's reply. There is no evidence that the interruption erased an approved profile or that this particular interview needed restoring. River also has no general checkpoint for an unfinished introduction after process death. Test that independently.

### Reproduction

The [offline Swift probe](27-opening-probe.swift) uses a disposable suite and one fictional approved project. It calls the existing local matcher, selector and request builder, mirroring the opening handoff in StreamView. The prompt is “What part of your project could use a second pair of eyes?” Each row is an independent first response. The optional selector has a simulated skip response. It was never called in these runs. No live AI, private profile, phone state or network was used for this fixture.

| Spoken reply | Question in final input | Intended behavior |
|---|---|---|
| Atlas | Yes | Keep context |
| Yes. | Yes | Keep context, clarify if needed |
| All of it. | Yes | Keep context |
| All of it. I'm handling the whole thing on my own. | No | Keep context |
| Mostly the illustrations. | No | Keep context |
| I do everything myself. | No | Keep context |
| New topic. Buy milk. | No | Switch cleanly |
| Actually I need to call the plumber. | No | Switch cleanly |

The full approved profile went into **all eight** inputs, even the unrelated ones. The visible question survived only three of the six intended continuations. This small, constructed set isolates a mechanism. It does not estimate failure rates in the population. The old phone trace cannot establish whether the private selector ran on that device. The probe proves the failure can occur before any inference.

Run from the redesign worktree on macOS with Xcode installed.

```sh
swiftc -swift-version 6 River/Models/{DailyRhythm,StreamPolicy}.swift \
  River/Services/{StreamMemory,SemanticRecall,SubjectRecall,MemoryDigest,RecallReview}.swift \
  docs/product/27-opening-probe.swift -o /tmp/river-opening-probe
/tmp/river-opening-probe
```

### Why this happens

1. The app knows the question it displayed. The [capture stamp](../../River/Views/StreamView.swift#L1176) carries an opening. [Local matching](../../River/Services/StreamMemory.swift#L483) tries to infer continuity from overlap, pronouns and a few short-answer forms.
2. The [pinning decision](../../River/Views/StreamView.swift#L1447) depends on that initial match. The [final question](../../River/Views/StreamView.swift#L1559) depends on whether the linked memory survived selection. An additional natural sentence can break the match. The model still gets the [whole approved profile](../../River/Models/StreamPolicy.swift#L344), so it can sound informed while answering a different question.
3. [Stream history](../../River/Views/StreamView.swift#L1313) follows at most four exchanges within 15 minutes. [Opening selection](../../River/Services/StreamMemory.swift#L622) uses a separate 30-minute window. Neither determines whether the user finished a goal. [Daily planning](../../River/Views/Stream/PlanningView.swift#L102) already has a useful restore pattern.
4. [Introduction validation](../../River/Models/StreamPolicy.swift#L267) requires a standalone, parseable statement for a routine. That protects schedules, but conversational descriptions can lose their routine label. The [weekly scheduler](../../River/Services/StreamMemory.swift#L130) independently requires a supported time. These can be separate decisions.
5. The [profile index](../../River/Services/StreamMemory.swift#L101) ties metadata to exact approved wording. This gives edits and deletion a useful safety property. Different descriptions can still represent one project or routine. Editing a sentence can drop its tag even when the meaning stays the same.

## What external evidence supports

| Finding | Implication for River |
|---|---|
| [LangGraph persistence](https://docs.langchain.com/oss/python/langgraph/persistence) separates thread checkpoints from cross-thread stores. [AWS AgentCore](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/memory-types.html) describes session events and separate extraction and consolidation. | Persist just enough to resume a conversation. Approving, editing or removing a life fact is a different operation. These are design patterns, not a reason to adopt either runtime. |
| [LongMemEval, ICLR 2025, sections 5.2–5.4](https://arxiv.org/html/2410.10813v2) found that reducing history to individual facts lost information overall, even though it helped some multi-session questions. Augmenting an index with facts and time-aware search helped. | Keep the question and answer together for live work. Use extracted facts to find evidence. Retain only short, consented evidence where necessary. |
| [LoCoMo-Conv, Table 4](https://arxiv.org/html/2609.03467v2) compares direct and implicit conversational queries. One evaluated system, AnchorMem, fell from 0.659 to 0.368 recall@10. Memory selection and final answer quality ranked systems differently. | Evaluate spontaneous continuations, corrections and interruptions, including vague replies. Checking whether the right memory was found is only half the test. The figures measure that benchmark, not River. |
| [PrefEval, ICLR 2025](https://arxiv.org/abs/2502.09597) separates recognizing and retaining preferences from following them. [UtilMem](https://arxiv.org/abs/2608.30508) examines use of distributed evidence in practical outputs. | Verify that the plan respects a preference and its exceptions. A correct profile string is insufficient evidence of success. |
| [MemOps](https://arxiv.org/abs/2607.12893) evaluates operations, targets and state transitions. [Zep/Graphiti](https://arxiv.org/abs/2501.13956) models changes to relationships over time. | Track the identity, source, scope and validity of each fact. Test what actually changed, including what must not change. |
| [Before Bringing It Up](https://arxiv.org/abs/2610.09470) explores whether and how remembered details should be used. The small study concerns companions and results vary by evaluator and model. | Treat appropriateness as a separate judgment. A preference may shape a plan quietly. Avoid mentioning private details to demonstrate recall. |

The benchmark studies give testable hypotheses. Several recent papers are preprints. None establishes an ideal timeout, model, database or retention period for River's users.

## Recommended design

**One Stream, four different responsibilities.** Keep the interface calm. The components below can live inside the existing Swift app.

| Responsibility | Store and lifecycle | How it enters the next response |
|---|---|---|
| Active conversation | A protected local checkpoint with a thread ID, purpose, phase, last visible question, referenced object IDs and versions, pending answer or decision, draft, timestamps and capture ID. Avoid raw audio and full archives. | Always resolve the question actually shown for that capture. Include only still-authorized details. Expire or clear on completion, dismissal, account reset or revocation as appropriate. |
| Personal knowledge | Approved profile and individually addressable facts with a stable identity, source, status, date learned, applicable dates and scope. Keep confirmed, inferred and temporary facts distinct. | Select only the few facts that affect this request. Prefer the person's latest explicit correction. |
| Work and commitments | Existing task, reminder, schedule and thought records remain authoritative. Track project identity and aliases separately from generated summaries. | Resolve current status and times from app data. Never infer that a reminder fired or a task was completed from prose. |
| Past conversations | Existing bounded excerpts plus a short, optional account of an unresolved decision or explicitly paused topic. | Use hybrid search only if the active thread and current records are insufficient. Bring back evidence or ask one specific question if ambiguity matters. |

### First change — separate the question from its supporting memory

Record the exact visible prompt when recording begins or a typed reply is submitted. Use the same snapshot for transcription, retries and processing after a background transition. Keep the prompt ID, thread revision and capture ID. Do not regenerate yesterday's wording from today's app version. Validate source permissions again at use time. If a forgotten detail appears in the question itself, redact or drop the affected context.

Send the pending question as dialogue context with the new message. State that it may be ignored when the person changes subjects. The question alone cannot create a task, reminder or project link. A different-topic cue should suppress the old topic. For ambiguous pronouns, continue tentatively when the consequence is a conversational reply. Ask before changing the wrong commitment. Do not blindly pin every prior memory.

River also needs a reason to keep leading. A planning session continues until a plan is reviewed, deferred or abandoned. A first meeting goes to review. A casual discussion can end after a useful response. A person saying “yes” to an observation has not authorized an action. When River offers help and the person says everything feels difficult, it can make a small proposal and ask one answerable question.

> You’re covering the whole project yourself. Is there something due soon, or are you trying to decide where to start?

If the person says “Actually, remind me to call the plumber,” switch to the reminder. Preserve an unfinished plan as resumable without blocking capture.

### Second change — interruption recovery

Save a checkpoint after each meaningful transition, including showing a question, receiving an answer, awaiting processing and entering review. Save locally before depending on a network response. Reuse the planning checkpoint approach. Ensure a retry has at most one user-visible effect. Reject stale responses after an edit, account change or newer turn.

- Brief return to the same screen — restore the actual question and draft without a greeting or another model call.
- Longer absence with an unfinished goal — briefly show where the person left off and allow a fresh thought immediately. A suggestion is enough. Revalidate dates and deadlines against the original capture time and current local time.
- Completed introduction — start an ordinary Stream conversation. Never replay onboarding just because the person was away.
- Process death or interrupted recording — recover pending work once. Never restart the microphone automatically. Keep raw debug logs out of recovery.
- Explicit discard — delete the draft. Clearing memory or switching users must invalidate affected checkpoints, derived indexes and pending writes.

### Third change — consolidate and update facts

For each proposed change, identify what it refers to, then choose add, merge, supersede, temporary exception, forget or no change. Preserve the existing approval boundary. Match definite references by stable ID first. Similarity can suggest a match but cannot merge two plausible projects on its own. Keep the user's wording available in the review. Derived summaries must not resurrect deleted information.

| Example | State change | Effect |
|---|---|---|
| “I like long walks. I walk every day.” | One activity with enjoyment and frequency attached | Can inform planning. No time inferred. |
| “I usually go to the gym in the morning, then I start work.” | Routine with a broad time period and sequence | Avoid assuming an exact slot or duration. |
| “I’d like to start swimming.” | Goal | No recurring event or reserved time. |
| “Only this week I’m working evenings.” | Scoped exception with expiry | Preserve the normal pattern underneath. |
| “I run the whole thing myself.” | Tentative responsibility linked to the active project if clear | Can guide the current reply. Avoid making a permanent claim about every project. |
| “I no longer work on that.” | Retire the identified association. Clarify if two projects fit. | Stop proposing it as current work. Do not delete completed work. |

### Fourth change — improve retrieval selectively

Keep the [existing candidate generator](../../River/Services/RecallReview.swift#L74), which combines lexical, semantic, subject and digest signals. It can send up to six candidates to a selector and return up to two. The [selector](../../River/Services/AIPlanningService.swift#L210) is an additional network step with a seven-second request timeout. A selector error should never remove the live question.

Compare the current full-profile approach with a small, explicitly approved core plus selected facts. Rank candidates using the current message, unanswered question, active entities and time scope. Prefer a deterministic lookup for an explicit reference. When the subject is unclear, use the existing selector only if its answer matters. Measure language coverage separately. The existing 0.45 semantic threshold is a hypothesis.

## Build, buy or change models?

- **Keep the current Swift stack for the next release cycle.** Checkpointing and attaching a question need no new inference request. They add small local writes and some input tokens. The current defect can happen with no model call, so upgrading the model cannot reliably repair it.
- **Use [Mem0](https://arxiv.org/abs/2504.19413) as a consolidation comparator** if correction and duplication remain weak. Run the same privacy, deletion and latency tests before moving private information off-device.
- **Study [Graphiti](https://arxiv.org/abs/2501.13956) for changing relationships** if many projects, people and events create persistent multi-step errors. Start with stable IDs and dated relationships in the current store.
- **Use [MemX](https://arxiv.org/abs/2603.16171) as a local retrieval reference** if the candidate pool misses relevant evidence. It illustrates hybrid ranking and rejection of low-confidence matches. Its local storage design still uses an embedding API. It is not proof of offline iPhone performance.
- **Benchmark a stronger model only on residual failures** where the intended evidence reached the model and the response was still wrong. Compare the same inputs, latency and cost. A larger window alone adds no missing question.

## Release evidence

Replay the same cases through A (current), B (preserve pending question), C (B plus checkpointing), then D (C plus consolidation and selective profile retrieval). Hold the model constant. Use scripted tests for state invariants, consented and de-identified natural speech for usefulness, and held-out participants with different daily lives for generalization. Split by person, not by turn. Keep evaluation examples separate from prompt examples.

1. **Continuity.** Check the captured question and resumed phase after 5 minutes, 20 minutes, 65 minutes, overnight, force-quit, a timezone change, offline retry and a second interruption during review. Include deliberate topic switches and mixed messages.
2. **Memory correctness.** Check the actual stored state after approval, edit, deletion, ambiguity, duplicate descriptions and time-limited exceptions. Test whether the right evidence reaches planning, including contradictory and irrelevant evidence.
3. **User experience.** Blindly compare which response helped the person move forward. Track repeated explanations, unwanted follow-ups, inappropriate personal references and successful new captures while a plan is paused.
4. **Operational cost.** Record time from stopping speech to first useful response at median and p95, transcription duration, selector invocation and timeout rates, tokens and cost per completed outcome. No cost forecast without measured traffic.
5. **Safety gates.** Block rollout for lost accepted captures, duplicate reminders, wrong-target writes, cross-user recall or reappearance of deleted data in the regression suite. Check false continuations alongside missed ones.

Default diagnostics should capture reason codes, timings and counts. Use short-lived random identifiers if needed. Keep raw conversation logging opt-in and local. No permanent transcript archive is required.


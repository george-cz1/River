# How River gets to know someone

**Memory architecture · 14 December 2026 · Design proposal**

[Product direction](README.md) · [Customer journey](02-journey.md) · [Current memory controls](03-intelligence.md#current-planning-memory) · [Shared architecture](04-architecture.md#record-map)

**The day 30 test.** Can River ask a better question than it could on day one, without the person ever opening Settings? Can the person see why River asked, correct it in a sentence and trust that the correction will stick?

A preferred name can last for years. A founder role can end. A launch can finish. A rough night can matter for one morning. Store each separately so changing one leaves the others intact.

## A month with Arjun

This fictional extension of [Arjun's week](01-customer.md#five-lives-river-should-fit-into) assumes he opts into conversational learning, activates a trial and continues as a subscriber. He never fills in a profile form.

| Day | Arjun's words or action | What River does | What survives |
| --- | --- | --- | --- |
| 1 · Onboarding | “Arjun.” He chooses “Building a business” and “Things I keep putting off.” | Show a bundled example about starting a proposal. Give him the same demo if he skips his name. | Keep his chosen name locally. The example and struggle are temporary. A business selection alone cannot establish a job title. |
| 1 · Stream | “I'm a founder at Juniper. I promised Mira a proposal by Friday. A podcast could be fun.” | Save one Flow task and the idea in Journal. Offer a preparation time under the task. Retain the stated work context with its source. | Founder at Juniper is current context. The promise belongs to Flow. No podcast project. |
| 2 · Planning | “I usually go to the gym from seven to eight on weekday mornings.” | “Should I keep that hour free on weekdays?” He agrees. | A confirmed protected window. No five recurring tasks or alerts. |
| 3 · Stream | “Sent Mira the proposal. I'd love to start running again.” | Resolve completion against the unique proposal, following the [change rules](04-architecture.md#one-change-path-across-the-app). Save the running idea quietly. | Close the commitment and reconcile its alert. The wish stays in Journal. |
| 7 · Planning | “Could you help me fit in a run?” | “Would you swap one gym morning for a run this week?” He chooses Wednesday. | One accepted change. Next week's routine stays intact. |
| 10 · Planning | “I'm exhausted today.” | Offer a smaller next step for today. | The energy cue expires at local midnight. No personality or health label. |
| 14 · Review | He has moved three evening writing sessions to mornings on different days. | When he next plans writing, ask “Would you prefer morning writing time?” He replies “Only for the launch.” | A preference scoped to the launch. No global rule about mornings. |
| 21 · Stream | “The launch is over. I'm advising Juniper now. I'm no longer a founder there.” | Retire the launch preference and old role. Show the change with Undo. Keep other projects and gym time. | Current role is adviser. Historical entries keep their original wording. |
| 30 · Planning | “I have an hour tomorrow morning. I need to review the Juniper roadmap.” | “Would you like to review the roadmap after the gym?” | A suggestion. No calendar booking, alert, resurrected proposal or assumption that he is still a founder. |

**Why this question?** “You asked me to keep weekday mornings from 7 to 8 free for the gym.” Offer **Change**, **Just this week** and **Forget for planning** inline. If tomorrow is a weekend, the gym routine gives River no reason to ask this question. If the protected hour was forgotten, ask which hour is free.

## Onboarding earns each question

Replace overlapping questions in the [first opening](02-journey.md#first-opening--zero-paid-ai-calls) with this variant for testing. Keep one question per screen and a visible **Show me an example** shortcut. Skip any question without losing access. Aim to reach a useful demonstration within the existing 60–90 second target.

| Prompt | Input and immediate use | Retention |
| --- | --- | --- |
| “What should I call you?” | Optional preferred name. Use it sparingly in local greetings. | Editable until cleared. Keep it out of model requests by default. |
| “What does life look like for you right now?” | Multiple choices such as running a business, employment, study, household responsibilities, independent work or figuring things out. Choose a relevant example. | Retain selected roles only with visible permission to use them for planning. Never infer employer, seniority, family structure or available hours. |
| “What tends to take up the most space in your head?” | Choose a concrete cue about commitments, ideas, worries, unfinished work or a mix. | Use for the demo and first capture cue. Discard after that unless the person asks to keep a preference. |

Show the chosen example immediately. Do not add questions about projects, relationships, diagnoses or daily schedules. Keep real profile input separate from sample data. Clear abandoned drafts on reset. Restore returning users without overwriting their existing profile. A skipped answer stays unknown.

**Before the first real capture**, offer a plain choice. “Can River use details you share to personalise future plans? You can see or forget them anytime.” Offer **Allow** and **Keep learning off**. Explain separately that sorting and planning use AI. Learning off still permits ordinary capture and explicitly chosen memories. Show existing recent-context settings separately and offer a current-session-only planning mode. Keep these controls available without payment.

## What lasts and who decides

| Layer | Source of truth | Proposed lifetime and use |
| --- | --- | --- |
| Identity | Directly supplied name, address preference or explicitly confirmed stable fact | Until changed or cleared. Render name locally. Never derive a preferred name from contact names in an audio dump. |
| Life context | Stated roles, active projects, responsibilities, routines, goals and preferences, each scoped to a person or project | Review unconfirmed roles and projects after 90 days of inactivity. Stop applying stale facts until relevant evidence returns. Explicitly kept preferences follow the chosen lifetime. Archive project rules when the project ends. |
| Working memory | Current conversation, open Flow tasks, recent completions and eligible Journal excerpts | Use the more restrictive of the source rule and the item's expiry. “Today” ends at midnight in the capture zone. Current recent context lasts seven days. Open commitments follow their own lifecycle. |
| Device context | Current time and time zone, permission and delivery state | Read when needed. Store the original zone for dated facts. Travel never updates home location or silently moves a confirmed alert. |

The review intervals are starting hypotheses. “Review” means reconsider locally at the next relevant interaction. It never means scheduling a check-in. A user-selected expiry always wins. An explicit “until I change it” survives inactivity, subject to corrections and source permissions.

### Evidence and authority

- **Stated.** “I work at Juniper.” With learning enabled, use this as revisable context for relevant plans. Keep a source link. Do not infer that the person runs Juniper.
- **Inferred.** Three distinct accepted moves over at least two days in 30 days can support one question about writing time. Count independent user actions only. Never count assistant suggestions, retries, silence or missed alerts. Expire an unanswered candidate after 14 days. A rejection blocks the same inference from the same evidence.
- **Confirmed.** “Yes, keep seven to eight free on weekdays.” Persist the specific rule and scope after an unambiguous answer to one question. Ask separately about alerts or accountability. An unrelated “yes” grants nothing.

Confidence describes evidence quality. A model score never grants greater authority. A single stated preference can be useful immediately. Require explicit agreement before applying a recurring constraint, changing an existing confirmed rule based on ambiguous evidence, or turning a wish into a plan.

## How a thought becomes usable context

### What exists today

[JournalEntry](../../River/Models/JournalEntry.swift) holds user-selected memory types, corrections, confirmation dates, expiry and exclusions. [What River remembers](../../River/Views/PlanningMemoryView.swift) exposes these and Flow switches. [PlanningRitualService](../../River/Services/PlanningRitualService.swift) selects eligible excerpts and ranks confirmed entries using shared words. The current [planning prompt](../../River/Services/PlanningPromptBuilder.swift) distinguishes intentions from commitments. [RiverStore](../../River/Models/RiverStore.swift) tries private CloudKit and falls back to local storage.

**First implementation, 14 December 2026.** [Learning controls](../../River/Views/LearningControls.swift) on the receipt let a person opt in for future Stream captures and planning answers. The optional name is a device preference used in the local planning greeting. It is never appended to a model prompt. Speech and text are still processed as provided. The [validator](../../River/Models/ConversationMemory.swift) checks up to three model candidates in the existing response. It requires first-person evidence in the source and saved note. It accepts one match per entry. It skips captures queued before consent and background imports from Shortcuts.

Only a narrow set of English statements about roles (90 days), work preferences and routines (30 days) qualify for temporary learning. Other validated suggestions, including projects and intentions, need a tap to become durable memories. A statement that fails validation gets no special treatment. Ordinary planning answers, decisions and reminders retain their existing seven-day eligibility. Expand a temporary label to keep or forget it, or edit the source in What River remembers. The planner considers the latest 32 active statements, with room for different [daily activities](15-rhythm.md) in the remaining eight priority slots. Confirmed memories take precedence.

Consent is device-specific. Turning it off stops temporary retrieval and rotating the consent ID prevents replay. It does not erase Journal records or metadata. The optional learned fields share the Journal store and its private sync path. A new beta code resets the local name and learning choice. This is not full account isolation. The first version has no pattern mining, persistent multi-project graph, automatic conflict resolution or general natural-language deletion. These and the broader controls below remain proposals. Verify deletion, account separation and sync before public release.

### Records and ownership

Keep the [profile as a view](04-architecture.md#record-map) assembled on demand. Use optional or defaulted SwiftData fields, stable app-issued IDs and the existing source records. Do not persist a generated biography.

| Record | Minimum fields and invariant |
| --- | --- |
| Profile setting | Owner, key, value, allowed uses, source, revision and updated time. One current preferred name per owner. Onboarding can be its own source without creating a Journal entry. |
| Context fact | ID, owner, kind, normalized key, value or source reference, subject, scope, evidence level, state, valid interval, zone, last confirmation, review date and revision. Different scopes can coexist. |
| Evidence link | Fact ID, source kind, stable source ID, source revision, capture time and relation such as supports, contradicts or confirms. Store a reference to saved text wherever possible. |
| Decision | Fact or scope key, source revision, action, effective time and superseded revision. Keep minimal deletion or rejection markers without the forgotten content. |
| Request snapshot | Short-lived list of included IDs, revisions, permission revision and expiry. Use to reject stale results and explain a suggestion. Never log raw excerpts. |

Flow still owns task completion. Journal owns original writing. The device owns scheduled notification receipts. A fact can reference any permitted source without cloning its task, reminder or text. Reuse an existing manually confirmed memory instead of counting it again as a learned fact.

### Write path

1. Save the original capture or planning answer locally with ID, revision, timestamp and zone. Offline, acknowledge the save and leave interpretation pending. Do not imply that River has learned or scheduled anything.
2. After verified activation and learning consent, extend the existing [Stream classification](../../River/Services/ThoughtClassificationService.swift) and [planning response](../../River/Views/Stream/PlanningView.swift) with an optional, versioned list of at most three candidates. In a planning turn, use only the newest user answer as new evidence. Never extract from the assistant's question or retrieved memories.
3. Validate each candidate independently. Check the allowed kind, exact supporting words, speaker, ownership, tense, ambiguity, negation, scope, sensitivity and applicable source permission. Reject unsupported candidates. A malformed memory suggestion must never discard a valid task or Journal entry.
4. Resolve references locally against the relevant source and owner. Save accepted evidence and derived changes through the [shared writer](04-architecture.md#one-change-path-across-the-app). Deduplicate by source ID, revision, fact key and scope. If no retained source supports a fact, discard it or ask to keep it explicitly.
5. Apply user corrections immediately. Rebuild eligibility and invalidate impacted requests before the next planning turn. Show consequential changes quietly on the existing receipt with Undo. Routine learning should add no required post-capture step.

For “I work at Juniper. Mira works at Cedar,” the optional portion of the proposed model response could be:

```json
{
  "memoryVersion": 1,
  "candidates": [
    {
      "kind": "workplace",
      "subject": "self",
      "value": "Juniper",
      "evidence": "I work at Juniper",
      "scope": "work"
    }
  ]
}
```

The client supplies identity, timestamps, permissions, revisions and expiry. Reject unknown versions without failing ordinary sorting. Evidence is checked against the input before temporary audio or transcript cleanup. A verified statement still cannot authorize scheduling, merging, deletion or a permanent identity change.

### Read path

1. Select the mode. A demo uses fixtures only. Sorting normally needs the current thought alone. Planning can use scoped context. Ask River in Journal is a separate, user-initiated search of original writing.
2. Filter by owner, allowed purpose, source revision, exclusion, expiry, project state and consent **before** ranking. Recheck at dispatch and before applying results. A more generous setting on another source cannot override an exclusion.
3. Reserve space for the latest answer, selected task and immediate deadline. Prefer directly linked projects, applicable confirmed constraints, recent decisions and then relevant stated facts. Use inferred candidates only for an eligible clarification. Deduplicate by fact and source. Apply relevance thresholds so unrelated facts can stay out.
4. Start with the current ceilings of ten open tasks, five completions, eight prioritized memories and eight recent entries. Count learned facts inside the memory budget. Test an additional limit of 600 input tokens for background memories per turn. Trim background first. If the active turn alone is oversized, keep it locally and offer to shorten or split it.
5. Ask one question only when its answer changes the next action. Let the person leave without answering. Render **Why this?** from the local source links. Missing reliable context calls for a concrete cue such as “Did you promise anyone something recently?”

## Corrections, privacy and recovery

| Situation | Required behaviour |
| --- | --- |
| “Just this week, mornings are busy.” | Add a dated exception. Resume the original rule when the exception ends. |
| “I don't work there anymore.” | If the company is clear, retire the scoped relationship and invalidate its dependent suggestions. Otherwise ask which one. Leave independent commitments intact. |
| Two projects called “Launch” | Require an explicit project match or ask once. Never merge by title alone. |
| “Forget what I said about the gym.” | Resolve the scope, stop retrieval immediately, remove derived values and block replay from old evidence. Explain which original entries remain. Offer separate choices for deleting original writing and retaining or cancelling any accepted alerts. |
| Learning turned off | Stop extraction, suppress learned context and discard pending candidates. Offer to erase learned facts. Preserve explicit manual choices unless the person also clears them. Switching back on never silently mines old captures. |
| An entry is edited, excluded, deleted or undone | Remove its support from every dependent fact. Recompute from remaining permitted sources. Remove unsupported facts and cached excerpts. Reject late responses using the prior revision. |
| Two devices disagree | Keep deletions and exclusions ahead of stale writes. Preserve concurrent corrections for review and withhold the disputed fact. A disconnected device can only promise a local change until sync catches up. |
| Account switch, trial ends or service fails | Isolate stores and pending work by owner. Stop paid calls when eligibility fails. Keep local inspection, correction, forgetting and existing reminder controls available. Never upload the previous owner's pending work. |

**Sensitive data.** Do not derive diagnoses, religion, sexuality, finances or political views from language or patterns. Keep sensitive disclosures and third-party details out of automatic profiles. A person can choose a concrete planning constraint such as “Keep Tuesday afternoon free” without storing its reason. Avoid showing personal facts on the lock screen. Never treat distraction as evidence of a diagnosis.

**What forgetting means.** Today, Forget for planning excludes one source and clears its correction. Journal search can still use the original. Explain this before confirming. The proposed wider action also removes linked derived context and invalidates affected conversation history, including assistant questions that echo a forgotten fact. An already transmitted request cannot be recalled. Distinguish exclusion from deleting the original, and local removal from acknowledged sync.

**Storage and operations.** Keep the profile on device with the existing private sync path where available. Do not send a whole profile to the Worker. Apply device file protection, keep access credentials in Keychain, and exclude names, excerpts, classifications and source IDs from usage telemetry. Before public release verify account isolation, deletion propagation, backups, processor retention and the accuracy of the privacy notice.

## AI cost and operating limits

Before activation the budget is **zero paid AI calls**, including retries and abandoned onboarding. After activation, extract during calls River already makes. Matching, expiry, review, ranking and profile display run locally. Avoid background summaries, embeddings and periodic model sweeps in the first release. Additional input and output tokens still cost money.

The earlier three synthetic classification requests used 3,066 input and 1,066 output tokens. The Worker estimated **$0.000839 total** for that sample, excluding transcription. Those requests predate conversational learning. They establish a comparison point only.

Using the project's current Worker metering formula for gpt-6-luna, one million uncached input tokens cost an estimated $0.10 and one million output tokens $0.50. Cached input is estimated at $0.01 per million. Verify model configuration and rates against actual billing before setting a plan allowance.

| Illustrative incremental workload | Arithmetic | Estimated extra cost |
| --- | --- | --- |
| One classification with extraction | 120 new input tokens and 80 new output tokens | $0.000052 |
| One planning turn with context and extraction | 600 new input tokens total and 60 new output tokens | $0.000090 |
| One day | Six classifications and four planning turns | $0.000672 |
| Three-day trial at that usage | Three days at the daily estimate | $0.002016 |
| Thirty days at that usage | Thirty days at the daily estimate | $0.02016 |

These examples assume uncached input and no retries. They exclude base requests, audio, infrastructure, taxes and fees. The planning example includes prompt changes within its 600 tokens. A longer profile does not increase the cap. For 1,000 trials at the example usage, incremental memory spend would be about $2.02 even if nobody converts.

Compare paired synthetic runs with extraction off and on using the deployed model. Record token deltas, latency, failed attempts and unpriced responses by feature. Report median and 95th percentile cost per activated trial and paying account, including non-converters in trial spend. Enforce quotas at the Worker, preserve ordinary capture when learning is disabled and provide a remote switch for extraction. Treat missing pricing as unknown. Choose a spend ceiling after measuring the distribution and deciding subscription economics.

The [Stream conversation design](06-conversation.md#interruptions-and-recovery) separates resumable planning decisions from long-term facts. Pausing a plan never confirms a preference.

## Implementation order and release checks

| Stage | Demonstration required |
| --- | --- |
| 1. Profile and permissions | Skip every question, restore a returning account, change a name and reset the demo. Network inspection shows zero paid calls before activation. No fixture enters customer data. Existing confirmed memories survive migration. |
| 2. Conversational learning | Replay mixed typed and transcribed inputs on the deployed model. Include code-switching, quotes, wishes, corrections, third parties and poor transcription. Compare to reviewed expected facts. Missing memory fields and invalid candidates preserve ordinary sorting. |
| 3. Lifecycle and retrieval | Exercise midnight, travel, a paused project, an edited source, a duplicate retry, two clients with similar names and an offline deletion. Inspect the exact outgoing payload and reject stale replies. |
| 4. Personalised planning | Replay Arjun's month with a simulated clock, then repeat with consent off, no gym routine and a weekend. Check the question, reason and absence of unapproved work. Test Maya's passing idea and Sarah's family details for unwanted assumptions. |
| 5. Paid rollout | Run a small opt-in cohort. Compare an explicit-memory baseline against conversational learning. Validate entitlement, usage reconciliation, sync failure recovery, rollback and customer data controls before expanding. |

Block rollout on any cross-account disclosure, forbidden source in a test payload, automatic sensitive profile, unapproved task or alert, or paid pre-activation call. Track correct attribution, unsupported claims, corrections, dismissed questions and cost. Ask users on days 3 and 30 whether River remembered something useful without making them explain it twice. Include people who never open Settings.

**Decisions still to test.** How much onboarding people will tolerate, whether the role question improves the first example, how often a pattern merits a question, when stale roles should expire and what token budget preserves quality. Start with a name-only path as the comparison. A person who declines all personalisation must still be able to capture a thought and recover it.

# Stage 3 — Stream retrieval audit

17 December 2026 · iOS redesign

## Decision

Keep the four existing sources of evidence and the optional Luna selector. Fix the missing context for short replies, reduce duplicated project information and measure the actual automatic path. Keep the six-candidate and two-selection limits. There is no evidence here to justify a bigger model or a larger context window.

## What the automatic path actually sees

1. [Stream](../../River/Views/StreamView.swift) reconstructs the captured question and up to four recent exchanges. It checks the memory generation and version, handles explicit topic changes and excludes recent verbatim memories. A selected thought has a separate path.
2. [StreamMemory](../../River/Services/StreamMemory.swift) finds direct references, terms, recent continuations and time-specific routines. An explicit pick or an already matched opener can resolve locally.
3. [RecallReview](../../River/Services/RecallReview.swift) combines those results with on-device semantic similarity, subject links and the latest available decision in a digest chain. A private, excluded, expired or future source cannot be selected. Competing subjects block automatic selection. Unresolved changes cannot be selected.
4. If there are candidates, the optional selector can return up to two references, skip, or ask a question. A failed review returns no selected excerpts. There is no extra recovery request. Stream separately adds task references and approved profile information for the final response.
5. Planning and Flow use their own paths. Planning ranks confirmed and learned notes, commitments and the planning profile. Weekly scheduling applies availability and routines. Stream retrieval scores are not permissions to change either.

## Replay

Run `sh Checks/SemanticRecall/check.sh` without live flags. The same fictional histories were replayed before and after the changes. The [automatic measurement](../../Checks/SemanticRecall/ReviewChecks.swift) reads the selector request and returns a scripted skip. It excludes the four most recent entries, uses the existing topic labels, and gives each turn no extra question. The focused [follow-up checks](../../Checks/SemanticRecall/AutomaticChecks.swift) test question context separately.

| Observation | Before | After |
| --- | ---: | ---: |
| At least one matching older topic in the automatic pool | 29/34 | 30/34 |
| Matching topic first | 28/34 | 28/34 |
| Matching topic eligible after ambiguity and unresolved checks | 26/34 | 27/34 |
| A candidate sent when no older topic matched | 1/9 | 1/9 |
| Simulated selector calls | 32 | 32 |

The wider manual review found 33/34 and sent candidates on 9/9 unrelated turns. It cannot stand in for automatic retrieval. The automatic replay measures candidate availability. It does not measure Luna's choices, a correct final answer, how intrusive the response feels, or paid latency. These cases were used for development. They are a small synthetic sample, with no held-out estimate of improvement.

## Changes and tradeoffs

- A short reply with no direct match can use the pending question for search. A valid opener source may enter the pool for review. The question is separate from the person's words. Topic switches and privacy checks block reuse. Short independent messages can still look like follow-ups. This path may cause a selector call where previously there were no candidates.
- A trial requiring two weaker neighbours to share a digest group left the result at 29/34 and was removed. Instead, when meaning alone has already admitted one match at 0.45 or above, a second within 0.05 and at least 0.40 can join that request. This can add tokens. No global threshold reduction or second selector call was added.
- Matched profile facts go in the excerpts once. When a project is selected, other indexed project statements are omitted from that turn's background profile. Unindexed prose, other approved information and the planning profile remain separate. This is partial filtering. A skipped selection does not mean the final model has no profile.
- Re-resolve direct matches by ID from the eligible store. Expire a review at the earliest source expiry, including temporary exceptions. Drop outdated conversation context after a memory version change.
- The existing Debug comparison shows candidate sources, evidence type, whether conversation context was used, selector outcome, and separate local and selector timings. These are transient diagnostics. No new transcript archive, schema migration, external service or phone reset is required.

## Remaining evidence needed

Four older topics still missed the pool. Three more had no eligible match. Check natural, consented speech across languages and multiple projects before changing ranking weights or context budgets. Measure wrong links, unnecessary questions, selector latency, total tokens and whether the response actually helped. A relevant candidate can still lead to a poor answer. Keep model quality separate from retrieval coverage.

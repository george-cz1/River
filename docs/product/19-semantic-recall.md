# Semantic recall in Stream

16 December 2026 · Debug builds only

In Settings → What River remembers → Stream, enable “Remember across conversations”. Save a few eligible excerpts, then start a fresh conversation and refer to one in different words. Open “Compare recall · Debug” to compare the excerpts chosen for the request with the two nearest candidates by meaning. The panel appears after a comparison finishes. The latest eligible query replaces the previous comparison. A short follow-up or a language the device cannot recognize may have no usable model.

## Boundary

The normal request still uses StreamMemory.relevant. The comparison runs on a separate actor without awaiting it in the request path. It never adds text to the prompt or changes any record, task, reminder or association. There is no paid call, server change, database migration, transcript search or background indexing of Journal. A selected excerpt and routine or follow-up rules can affect current recall. The semantic side ranks by similarity alone.

Both paths require current Stream consent. Candidates come only from the same user's unexpired Stream excerpts, excluding words already in recent context. The privacy filter on the incoming message is the existing heuristic, with the same language limitations. The query is bounded to 512 characters. The device uses Apple's Natural Language sentence model for the detected language and compares only same-language vectors. There is no automatic translation or remote fallback. Mixed-language and short phrases need particular scrutiny.

The actor retains one model. It recomputes vectors for at most 60 short excerpts per message. While work is pending, the inputs live in memory. The latest result holds identifiers, similarity scores, counts and elapsed time. No comparison history goes to disk or logs. A new check cancels outstanding work. Edit, forget and disable clear the comparison. Display resolves identifiers against the current unexpired excerpts. A weak nearest neighbour is deliberately visible for inspection. Similarity is not calibrated confidence.

## Offline replay

Run `sh Checks/SemanticRecall/check.sh` from the redesign worktree on a Mac with Swift 6. The [fixture](../../Checks/SemanticRecall/cases.json) contains the five fictional months. The [recorded output](../../Checks/SemanticRecall/replay.txt) includes the candidate days and scores on the test Mac. Results can vary with device and available language models.

Each person has a separate chronological history. The replay skips private captures and withholds the four most recent eligible turns from both rankers. It uses fictional captures as a proxy for saved excerpts. Real Stream saves only selected excerpts. This isolates the keyword ranker and semantic ranker, without simulating conversation carryover, opening or schedule logic. No Luna inference is involved.

| Measure | Keyword | Semantic |
|---|---:|---:|
| At least one same-topic result in 34 captures with an older target | 28 | 28 |
| Specific earlier decision retrieved when outside the recent window | 2/4 | 3/4 |
| Returned something despite no labeled older topic match | 1/9 | 9/9 |

The rankers overlapped on 23 successful cases. Their combined candidates covered 33 of 34. One target had no compatible semantic comparison. Sarah's day 15 shift change retrieved day 3 by meaning. Maya's day 18 cancellation retrieved the general project but missed the day 7 decision in both paths. A topic match does not prove a decision was recovered.

Using semantic results whenever keywords return nothing adds 25 candidates, of which only six share the reference subject. On Neha's day 20 even a score of 0.618 points to the other client. A single threshold learned from these examples could hide useful matches and still admit mistakes. Before enabling any suggested links in real replies, compare entity and decision evidence on unseen examples, allow abstention, and measure device latency and energy on a phone.

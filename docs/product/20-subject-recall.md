# Subject connections in Stream

16 December 2026 · Debug only

Open Settings → What River remembers → Stream → Compare recall after an eligible message. Subject connections shows the source excerpts and the words that connect them. The live response continues to use existing retrieval. No new request, persistent index, inferred profile or change to Journal or Flow is involved.

## What the comparison does

1. Use the same opted-in, unexpired Stream excerpts as the semantic comparison, excluding recent words. Rebuild the connections for each query on the background actor. No global subject list is shared across users.
2. Use the device's Natural Language tagger to identify nouns and likely names. Connect each normalized term to the excerpts mentioning it. Keep distinct names separate even when the same excerpt mentions both.
3. Prefer a directly named subject. A second idea can also be supported by multiple words in an independent excerpt. If different named subjects support an unnamed feature equally and have no name in common, leave the connection unresolved. Semantic similarity can break a tie within supported matches. It cannot supply a subject by itself.
4. If only one direct excerpt names a single subject, an unnamed feature can reach one more excerpt through that name. Never traverse a second inferred relationship. Return at most two excerpts. Only their IDs, evidence ranges, agreement flags and any bridge ID are retained in the latest diagnostic. Display uses current, unexpired sources. Memory edit, forget and opt-out clear the comparison.

For example, a previous message describing the waveform for Atlas can connect “The waveform froze again” to an older Atlas schedule. Add a Beacon waveform and the same query is ambiguous. Name Atlas explicitly and the Beacon match is excluded, even with an artificially strong similarity score for Beacon. These scenarios use fictional names in the test suite only.

## Replay

Run `sh Checks/SemanticRecall/check.sh` from the redesign worktree on a Mac with the on-device language assets. See the [recorded results](../../Checks/SemanticRecall/subjects.txt) and [fixture limitations](19-semantic-recall.md). Only prior words are passed to the rankers. The test harness uses reference labels for scoring and to exclude private cases. The same fixtures informed design, so the results are diagnostic.

| Measure | Keyword | Nearest by meaning | Subject connections |
|---|---:|---:|---:|
| Captures with a same-topic match among 34 eligible targets | 28 | 28 | 25 |
| Excerpts proposed | 41 | 78 | 36 |
| Proposed excerpts outside the labeled subject | 3 | 40 | 2 |
| Returned something in 9 cases without an older target | 1 | 9 | 0 |
| Exact earlier decisions found among 4 eligible revisions | 2 | 3 | 1 |

Neha's day 20 edit feedback reached days 6 and 2 through Leena, despite both nearest semantic candidates being outside the labeled topic. On day 25 the graph found both Mango and the earlier colour reference. The latter counts as outside the single reference topic. Maya's day 19 bus ticket also reached the unrelated ticket app. Sarah's shift change lacked a shared subject in the older excerpts and was missed.

Named subjects are provisional word matches. The tagger can miss mixed-language text, confuse capitalization or people with projects, and cannot disambiguate two people with the same name. This is a candidate generator. It does not establish who owns a project, which fact is current or whether a decision should be replaced. Keep it in comparison mode until tested on unseen cases and actual device usage.

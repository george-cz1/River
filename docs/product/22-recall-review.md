# AI-assisted memory review

16 December 2026 · Debug builds only

## Try it

With Stream memory enabled, open Settings → What River remembers → Test memory recall. Type a message of up to 512 characters. Alternatively, long-press your latest eligible submitted message in Stream after the reply and choose Test memory recall. This second route excludes that capture and memories dated at or after its submission. Both routes use current saved excerpts, so edits and deletions affect results. The preview does not reconstruct the original conversation.

“Find possible memories” runs locally. Review the message and every proposed excerpt. Leave the screen to discard the test, or tap “Send to Luna for review” to spend one AI request. The selector can suggest one or two sources, ask one question without selecting a source, or leave the message unlinked. No request runs for an empty list. Cancelling cannot recall data already sent.

## Boundaries

- The comparison uses Stream consent and existing privacy heuristics. It excludes expired and future entries. The filter is imperfect across languages. Review what will be sent before tapping.
- Current recall means a fresh local search, without a prior exchange, explicit selection, Flow tasks, opening, introduction, calendar or Journal. The shortlist combines this search with subject matches, sentence similarity, and linked digest decisions and focus. Earlier decisions are redirected to the newest proposed source. The digest can make mistakes.
- At most six deduplicated excerpts go to the existing authenticated Worker with a message, a competing-subjects flag, turn-local references, kinds, elapsed days and unresolved flags. No persistent memory IDs, similarity scores or reference answers are sent. The transport also supplies the usual time-of-day and a zero task count. No debug conversation trace is attached.
- A selection must cite one or two different supplied references. Competing subjects prevent selection, as do unresolved references. A question must be short and cannot carry selected references. Invalid replies are rejected. The selector cannot write, schedule, save or change any normal Stream output. There is no automatic retry. The permission generation, storage health, revision and expiry are rechecked before sending and before accepting a result.
- The view is temporary. Changes to stored memory invalidate the preview. No separate copy of the conversation or review history is written to disk by the app.

## Verification

Run `sh Checks/SemanticRecall/check.sh` for offline regression tests. The optional `--live-recall-12` flag makes paid requests using the separate evaluation identity. It does not change quotas or deploy anything. It requires available quota and fresh authorization for another paid run.

[Recorded results](../../Checks/SemanticRecall/review.txt) · [Fictional cases](../../Checks/SemanticRecall/ReviewChecks.swift)

All 12 approved requests succeeded with gpt-6-luna. Seven selected the expected sources, two asked and three skipped. Estimated text cost across all 12 was $0.00074 from the Worker meter. These were single runs on small fictional histories, not a production reliability or latency estimate. The revision example supplied only the locally selected newer source. The model did not independently resolve that change.

The separate offline replay used the same five fictional histories as previous stages and withheld the last four eligible turns to isolate older retrieval. It used the reference kind for decisions and ideas and treated other non-private captures as discussions. No topic or replacement labels were sent to a model. Current search included the reference topic in 28 of 34 eligible cases. The larger shortlist contained it in 33, of which 31 allowed at least one correct selection after local checks. The largest list had five sources. All nine cases without a labeled older match still produced candidates. No live model choices were measured on this longer replay.

Keep this manual until testing on unseen histories establishes the false-link rate, interruption burden, privacy tradeoffs and extra latency. In particular, being able to retrieve a source does not establish that it belongs in the reply.

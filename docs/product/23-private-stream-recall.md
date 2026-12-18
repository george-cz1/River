# Automatic recall in Stream

17 December 2026 · iOS Debug and Release · [Stage 3 audit](29-retrieval-audit.md)

Onboarding explains personalization and enables it by default. Change the choice in Settings → What River remembers → Memory. Turning it off clears Stream excerpts and focus learning. Explicit planning memories, the introduction, eligible recent notes, Thoughts and tasks have separate lifetimes. Notification permission, microphone access and diagnostic logging remain separate.

The app checks permission at capture and processing. Accepting does not import previous Thoughts into Stream memory. Verify on a fresh install and a returning test account, reopen the app and check that the choice persists. Test declining and re-enabling. Queued captures from before activation must not acquire new memory permissions.

## Try a conversation

1. Mention an ongoing project with a distinctive detail. Check whether River actually kept an excerpt in Settings. The assistant can decline to remember it.
2. Start a new Stream conversation. Ask about the same detail using different words. The “Conversation memory” disclosure under a reply shows which older excerpts were supplied. In Debug, Compare recall in Settings shows the baseline, earlier semantic and subject candidates, and the automatic selection for the latest eligible check.
3. Give two different projects the same feature and later make an ambiguous request. Check whether River asks just one useful question. Answer it in Stream. A clarification is a normal conversational turn with no task, reminder, memory write or automatic edit. The next turn gets the earlier exchange. Normal interpretation and confirmation rules still apply.

## What happens on a turn

Explicit picks and matched opening questions keep their source. Other eligible messages use the keyword, semantic and subject matches plus focus and decision evidence from the local digest. The digest includes recent sources for supersession checks, but the selector cannot pick excerpts already represented in the visible conversation. Inputs are limited to memories dated no later than capture and still eligible at processing. Messages over 8,192 UTF-8 bytes skip automatic excerpt selection. A direct pick still works.

The private path admits a semantic-only candidate at a provisional cosine similarity of 0.45. When that is the only signal, a runner-up within 0.05 of the leader and at least 0.40 can join the same request. These are experimental similarity scores. The manual test screen continues to show a wider pool. Up to six candidates go to the authenticated Worker alongside the message and, when eligible, the previous exchange bounded to 450 and 300 characters. A short response can also carry the last 400 characters of the question the person was answering. The message stays separate from that question. No permanent memory identifiers or similarity scores go to Luna. The selector request bypasses local conversation trace logging. Stored excerpts remain subject to the existing 30-day and 60-entry caps and heuristic privacy checks.

A valid selection contributes at most two excerpts to the normal Stream request. Skip supplies none. A question ends the turn before sorting. A second selector question on the immediate follow-up is suppressed. Normal Stream can still ask a question. If the optional selection fails, times out or returns invalid data, continue without the candidate excerpts. An empty pool uses no selector request. The selector has a seven-second network request timeout and no explicit retry. It shares the account's paid request quota. The selector uses the same authenticated Worker in both builds.

## Checks and limits

Run `sh Checks/SemanticRecall/check.sh` offline. The automatic checks inject test responses into the real selection code. They cover no candidates, pinning, privacy, stale decisions, recent exclusions, conflicting subjects, repeated questions, malformed output, deletion and permission revocation. The earlier 12 live checks used the manual selector with different context. They are not a live evaluation of the automatic path. Verify end-to-end response quality, selection latency and unnecessary interruptions during private use.

# Remembering a conversation

**Private iPhone build, 15 December 2026**

The test is whether someone can start a new conversation tomorrow, mention an unfinished idea and get a useful reply without explaining everything again. A useful reply may also be an admission that River has no matching memory.

## Four kinds of context

| Input | What Stream can use | Who controls it |
| --- | --- | --- |
| Who I am | The approved introduction and relevant excerpts about roles, preferences and routines | Edit or forget the introduction separately |
| What is happening | Relevant projects and up to two open Flow titles out of the newest 80 eligible tasks | Excluding a task from planning also excludes it here |
| What is on my mind | A brief quote about an idea, choice or goal | Review the quote or forget it |
| Our conversations | The last four exchanges of the open conversation and, when available, a question River asked about an older excerpt | Pick up a conversation from the clock or start fresh |

The planning learning switch has its own purpose. It cannot authorize Stream memory. Turning Stream memory on creates a new local permission ID. A pending capture must have that ID both at submission and at processing. A change while awaiting a reply invalidates the memory proposal. A request already sent cannot be recalled.

## From a thought to a memory

1. The same paid call that answers the person may propose one excerpt, only when enabled. No new call at launch or when typing. Introduction and day-planning sessions use their existing flows.
2. Accept only a short exact quote from this message. The model must exclude sensitive topics and other people. Local checks reject several privacy signals. These are imperfect filters, especially outside English. Never use the model’s question as a statement by the person. Conversation memory cannot create a task or alert.
3. Keep at most 60 excerpts for 30 days, in a protected local file excluded from backup. Physical pruning occurs on launch, foreground, review or write. Only relevant, unexpired records may enter a request. No retroactive mining of debug history, Journal or previous transcripts.
4. Select up to two excerpts using the relevance rules below. Explicit selection takes precedence. A cleared view drops recent context. Cross-session matching still applies until disabled. A word match does not establish that two projects are identical.
5. An edit replaces the quote and removes the associated question. Forget removes the selected record. Turning off deletes Stream memory. Neither operation deletes Journal entries, tasks, the active conversation, separate planning memories or opt-in diagnostics.

## Choosing what to bring back

- The device ranks eligible excerpts and related task titles separately. Distinctive words, matching adjacent words and shared phrases outrank a partial match. Newer records win equal scores. Generic verbs and weekdays alone cannot bring back an unrelated record. Two equally strong matches can both reach Luna for clarification.
- The previous turn can carry a reference into a short follow-up such as “What about the second one?” Only the identifiers travel between turns on the phone. River reads the current versions again and checks eligibility. Clear the current view to break that link. The ordinary four-turn conversation context remains separate from this lookup.
- When someone asks where they left off without naming a topic, River may offer one recent project, idea, decision, discussion or goal from the past seven days. It is a possible starting point. River has no full conversation archive.
- Active conversation tasks remain available for editing. Across conversations, Stream memory allows up to two additional relevant tasks out of the newest 80 eligible tasks. Task references are temporary. A completed or excluded task cannot become an edit target.
- This is local text matching. It handles some plurals and accents but can miss paraphrases, unrelated vocabulary and some languages. A subject change can be misread. The prior four exchanges may still include that subject even if no archived excerpt is retrieved.

## Verification and next decisions

Compile the command above Checks/StreamMemoryChecks.swift. Run without arguments first. The optional --live flag needs the separate evaluation account and sends six fictional turns. Add --openings for just the two opening replies. Check both the successful recall and unrelated inputs. Repeat across dates, accent variants, ambiguous names, corrections and multilingual inputs before public release.

## Opening a conversation

On a fresh visit to idle Pro Stream, River offers one question. It costs no network request. The first visit retains its own cue. A draft, active conversation, recording or unfinished plan takes priority. Returning within 30 minutes keeps the same question or leaves Stream quiet if the question was answered or dismissed.

With conversation memory enabled, the latest excerpt may suggest a question about a choice, idea, project or goal. It must be between 30 minutes and seven days old. River offers at most one memory question per 24 hours and skips the last offered excerpt. Only the category shapes the wording. The opening history holds template keys, timestamps and opaque IDs. No excerpt or prior reply appears on the opening screen. Otherwise River picks a time-of-day prompt, alternating with a general question to avoid immediate repeats.

The pending capture stores the question key and optional reference for retries. River checks consent, existence and expiry again. It can include the question and its excerpt for a matching topic or a brief answer. A different topic can drop both from the request. Dismissing the question removes that priority. Ordinary word matching still applies. Turning off “Start Stream with a question” in Settings → What River remembers leaves conversation memory available independently.

Check whether people know which choice River means, whether they can change the subject comfortably, and whether vague replies become unwanted notes. The model can still misclassify a reply. A memory category can be stale even when the excerpt is recent. No claim that River knows a choice is still open.

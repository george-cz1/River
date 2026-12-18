# Memory summary

16 December 2026 · Local debug preview

Go to Settings → What River remembers → Stream → Memory summary. Enable Stream memory first if you want to try it. This view uses the saved Stream collection, including recent excerpts, because it summarizes the collection independently of an individual reply. It never reads the debug transcript, Flow, Journal or the planning profile.

The view groups the user's words by likely names and recurring nouns. It surfaces a focus, decisions, dated facts, the most recent idea, unresolved changes and other notes. A single excerpt has one primary heading in this preview. “What changed” shows earlier sources and any intermediate excerpt used to connect them. The headings and proposed replacements are estimates. No excerpts are rewritten, and the result cannot alter replies, tasks, reminders or the user's calendar.

The view rebuilds from at most 60 Stream excerpts when opened, when the memory revision changes and at the next expiry. Edits, deletion and opt-out invalidate the displayed result. The digest stores source identifiers, heading ranges, revision and expiry in view state. There is no new file of personal data, model request or persisted relationship.

## Revision rules

Process the sources in chronological order. Keep independent decisions active. Only consider an earlier active decision or a narrowly recognized scheduled fact. A correction with an explicit old value must match that value and have supporting subject evidence. A named follow-up that only changes a weekday may use a dated intervening excerpt connecting the name and earlier subject in one clause. If the source is tentative, the evidence is ambiguous or the prior decision is absent, leave the change unresolved. Follow the chain of earlier sources for repeated corrections.

These are English-oriented heuristics with on-device noun and name tagging. They can miss paraphrases and mixed-language statements. A proposed replacement operates on an excerpt, so it cannot safely update just one field in a multi-part plan. An older decision can remain visible beside an unresolved correction. Treat this as a diagnostic, not as verified current state.

## Checks

Run `sh Checks/SemanticRecall/check.sh` from the redesign worktree with local language assets. [Recorded digest checks](../../Checks/SemanticRecall/decisions.txt) cover independent decisions, an explicit chain, tentative alternatives, mismatched weekdays and subjects, conflicting candidates, a date correction in a discussion, removal of supporting evidence, opt-out, expiry and private input.

The five fictional timelines are a component test. Each eligible capture is supplied in chronological order using its hand-labeled decision or idea kind, with other kinds mapped to discussion. Only the scorer sees the expected topic and replacement day. The real app keeps a smaller selection of excerpts. This exercise cannot establish capture quality or real-world precision.

| Change | Outcome |
|---|---|
| Neha changes the launch video to a photo | Found day 1 |
| Maya abandons the exhibition for a zine | No supported replacement |
| Sarah changes late shifts | Found day 3 via the day 12 shift list |
| Rohan corrects the lab deadline | Found day 2 |
| Rohan changes the screening venue | No supported replacement |

Three of five labeled replacements were linked, with no additional replacements proposed on this fixture. The same fixture informed design. Before using these summaries in conversation, test unseen histories, review which source excerpts actually survive capture and evaluate partial changes separately.

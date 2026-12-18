# Finding the project behind a thought

## Try a real conversation

With **Memory** on, introduce a project with a distinctive feature. For example, “I’m building Atlas. The waveform is how people see that it’s listening.” Check that Stream kept a project excerpt containing the name and feature. In a later conversation, describe a bug without naming the project. Open the saved thought and look under **Why here?** Try another project with the same feature and check that River can leave the connection open. A conversation alone may produce no saved thought or no project memory.

## What can supply a link

- A saved thought that directly names a subject can connect another thought through a distinctive shared noun. This local path works independently of Stream memory and also applies to older entries.
- For new captures, active project excerpts selected for this turn or present in the recent conversation can supply evidence. Stream uses the four-stage selector in Debug and Release. An unselected memory can block a conflicting guess but cannot supply the association.
- When exactly one project excerpt is selected, the normal Stream request can return an optional subjectClue for one saved thought. River checks the quoted phrase against the input and thought, and the feature against the excerpt. The organizer still requires a usable noun and a single recognizable owner. These checks verify the source words, not whether Luna understood the paraphrase correctly. There is no extra inference request. The conditional instructions and optional output add tokens.
- A saved correction, including Other thoughts, takes priority. Automatic suggestions stay in Thoughts. They do not authorize changing a task, deadline, reminder, planning input or shared subject in Flow. Use the subject editor to keep a label explicitly.

## Lifetime and limits

The opted-in local Stream archive can store up to 60 thought IDs per project excerpt, with token offsets for paraphrases. It stores no extra copy of the thought text. The references do not renew a memory. A stale generation or revision, private wording, expiry, editing the project excerpt, forgetting it or disabling memory prevents continued use of that evidence. Independent local matches remain possible. Older captures are not sent to a model for reclassification.

Names that are missing, transcribed in lower case, or mixed with other names may defeat identification. Generic words are filtered heuristically. The model can omit the optional clue, and the local tagger can disagree across devices and languages. No accuracy measurement follows from passing the synthetic checks.

## Verification

Run `sh Checks/Thoughts/check.sh` and `sh Checks/SemanticRecall/check.sh`. The first includes a simulated model answer and a temporary archive. The second exercises retrieval. The header of `Checks/StreamMemoryChecks.swift` contains the separate memory regression command.

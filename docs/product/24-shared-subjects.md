# A subject shared across River

The first connection follows a task back to a thought. A saved subject belongs to that thought. Editing it does not rename other thoughts, turn a subject into a Flow goal, change any deadlines or schedule reminders.

## Try it

1. In Thoughts, open an ordinary idea. Tap the subject and type line, select or add “Design lab” and save. Make a task called “Ask for a quote”.
2. Look for the subject in Flow, All tasks and any scheduled block for that task. Open the source from Flow. Change the subject and try Undo.
3. With Stream conversation memory enabled, start a new conversation and ask “What’s open for Design lab?” The title need not repeat the subject. Check the context as well as the answer. The model still decides how to respond.
4. In a daily planning answer mention Design lab. A subject can help select an eligible task only if its source was explicitly kept for planning and that permission remains current.
5. Open Continue thinking. Confirm the sharing notice names the expected subject before sending. A later retry must omit a changed label.

## Limits

- The local organizer's guesses can change as more evidence arrives. Only saved labels on directly linked thoughts supply context. One recording containing several thoughts cannot establish which one owns a task. A single thought from the same recording can still show related tasks when browsing.
- Stream uses its existing permitted task pool of up to 80 recent open items. The subject match uses a whole label in the current message and contributes at most two related task candidates. Existing title lookup and conversational recall remain separate. Planning keeps its ten-task budget. No additional inference request is made.
- This path filters private wording, worries and venting. It does not add stored notes to the Stream memory archive. An explicit continuation can share the selected excerpt and up to two displayed subjects. A digest guards the labels on retry.
- There is no automatic project merger, background task mutation or inferred deadline. Future work should test ambiguous references across projects and trace how an explicitly linked goal can inform its steps without overriding their own sources.

Run `sh Checks/Thoughts/check.sh` for a temporary local store or supply a previous model directory as the first argument for an upgrade check. Run `sh Checks/SemanticRecall/check.sh` for offline recall regressions. Neither test measures live model quality.

# Stage 4 — What Luna receives

17 December 2026 · iOS redesign · offline audit

## Request path

[StreamView](../../River/Views/StreamView.swift) collects the message, capture clock, current clock, pending question, recent dialogue, selected excerpts, tasks and project evidence. [StreamDialogue](../../River/Models/StreamPolicy.swift) assembles the JSON and builds the matching instructions. [AIPlanningService](../../River/Services/AIPlanningService.swift) sends systemPrompt and brainDump to /plan. The local River-backend/src/index.js forwards them as two messages, system and user. It defaults to gpt-6-luna with an environment override and a 2,048 completion token limit. No live deployment settings were checked. The server does not reconstruct missing conversation history from existingTaskCount or timeOfDay.

This audit covers ordinary Stream, continuing a thought, Get to Know Me and its revision step. The optional Stage 3 selector runs separately. Plan My Day already builds its own task and schedule payload and checks for changes before accepting a plan. Its ranking and schedule logic are unchanged.

## Problems reproduced and changes

- Previously a long earlier turn retained only its beginning. A fictional correction that the park was closed vanished. The last question also appeared twice. Earlier speech now retains its beginning and ending with an explicit omission marker, within 900 characters for the person and 500 for River. The last four exchanges remain eligible. The current message stays intact. An exact trailing repeat of the question is removed from the last reply, preserving any earlier explanation.
- A project memory and an editable objective previously shared the project label inside one list. The wire format now separates up to two memories, one selectedThought, one activeProject with up to ten referenced steps and up to six openTasks. Only openTasks supply editable targets. Local validation and confirmation still decide whether to act. A model suggestion is never a completed action.
- The same request builder now pairs context with instructions. An ordinary conversation without editable tasks gets a clarification rule instead of edit syntax. Existing project links require an objective. Subject evidence requires one selected project memory. Only turns with memory enabled and relevant input receive memory correction instructions. Introductions use their own draft and question rules.
- The latest message and explicit corrections take precedence. Current questions and earlier suggestions support interpretation. They cannot authorize tasks. The prompt distinguishes listening, discussing alternatives, suggesting a manageable next step and capturing a concrete commitment alongside a question. Temporary changes retain their time scope. Captured dates remain separate from the present.
- Version changes during selection clear earlier task targets, previous dialogue, memory and project references before assembly. Explicit privacy choices continue to gate learning. No new persistence, backend change, extra inference call or transcript logging was introduced.

## Verification

Run from the redesign checkout. These commands use fictional data and no network.

```sh
swiftc River/Models/{DailyRhythm,StreamPolicy,JournalEntry,FocusTask,ReminderSuggestion,ConversationMemory}.swift River/Services/StreamMemory.swift Checks/StreamContextChecks.swift -o /tmp/river-stream-context
python3 Checks/Benchmark/cases.py | /tmp/river-stream-context --scenes
```

The 100 archived scenes are inputs for checking request construction only. The test supplies local task handles for older fixtures, checks message, question and profile preservation, and verifies that edit instructions appear on the 10 scenes containing editable tasks. It does not use historical responses as answers to changed prompts.

With learning and memory enabled, the earlier general instructions measured 10,648 UTF-8 bytes. The new ordinary case without supplied records or profile measured 8,031 bytes. The mixed case with a project memory, active objective and editable task measured 10,133 bytes. Input JSON for the long fixture changed from 1,294 to 1,299 bytes while retaining the final correction. Bytes are not tokens or a billing estimate.

## Remaining questions

The middle of an earlier long turn can still contain important evidence. The omission marker signals uncertainty. Prioritize real examples of missed qualifications, awkward follow-ups, unintended capture and failed corrections. Test with consented natural conversations before drawing conclusions about reply quality. Check input and output token counts and latency on actual requests before forecasting costs.

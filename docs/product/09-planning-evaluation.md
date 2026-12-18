# What it costs to help someone plan

**15 December 2026 · Private iPhone build · First measurements**

**Decision.** Choose the experience that gives someone a useful, trustworthy plan. Measure its cost, then look for savings that preserve that result. Keep consent, privacy, authentication and abuse controls in place. A shorter conversation is useful when it saves the person effort. Counting fewer model calls alone cannot tell us that.

## One conversation

We ran fictional inputs through River’s authenticated Worker using the Swift prompt and planning request builder. The device had 47 fictional tasks, a writing preference and a proposal due tomorrow. The request included a selection of ten task titles. The model was gpt-6-luna. The two answers below came from a test script, not a customer.

| Turn | Goal | Final observed behaviour | Worker estimate |
| --- | --- | --- | ---: |
| “I have 45 minutes today. Start with the proposal and leave the invoice until later.” | Honour time, priority and deferral. | Returned all three phrases and asked for the first step. | $0.000193 |
| “I want to spend 20 minutes on the outline first. My next call is at 10.” | Separate a small first step from a new commitment. | Returned 20 minutes as time on the priority task, no duplicate task, and a stop marker. The app offers a review before applying the order. | $0.000321 |
| Total | Two text requests | 1,727 input and 681 output tokens. | **$0.000514** |

The previous version produced a separate outline task for that second answer. Its two calls cost $0.000578. Neither result establishes a stable average. Sampling can change the output. The app still relies on the person to report free time. The next call at 10 was not a verified calendar event.

## Why quality comes first

Three separate single-turn probes with the earlier prompt cost $0.000438 combined. In the revised prompt we asked for source phrases for available time, the task to start and the task to leave for later. The same three probes cost $0.000606. The difference was $0.000168 across all three. In the deferred-invoice example, the older question sounded reasonable but gave the app no structured decision to keep. The extra output was worth testing. These are distinct runs from the two-turn conversation above.

The iOS simulator separately checked the interface with scripted answers. Local checks exercise task selection, grounded references, exclusions, duplicates, dates, changed records and recovery. These tests do not demonstrate how often live interpretation will be right.

## Illustrative use over 30 days

At exactly one session like the final two-turn example each day, text planning would be about $0.015 per month. At the Worker's configured Whisper rate of $0.006 per minute, two minutes of transcribed speech per day add $0.36 per month. This arithmetic shows the relative size of those components. It excludes everyday sorting, additional planning, Journal questions, speech playback, retries, infrastructure and store fees. It is neither a forecast of total user cost nor a provider invoice.

The figures come from River's D1 usage ledger, using its configured rate estimates for successful requests during each isolated time window. No provider rate or billing settings were changed. Missing charges and unsuccessful calls need separate reporting. No customer text, audio, credentials or account identifiers belong in usage reports.

## Next evaluation

Measure whether someone can leave the app and trust the plan. Test real interruptions, a change of priorities halfway through the day, missed deadlines, short gaps between meetings and returning after several days. Track corrections, duplicated tasks, missed commitments, unwanted reminders, time to a usable plan and cost per accepted plan, including abandoned sessions. Compare model options on the same consented or synthetic scenarios before making price-driven changes.

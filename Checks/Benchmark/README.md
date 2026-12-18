# River conversation benchmark

The frozen set has 100 fictional Stream turns across five personas and 20 groups. It compares the same input across three models. No field from the private phone history is used. The expected task count, model name and reviewer notes never go into the model prompt.

## Review without seeing the key

Open [the offline review](../../docs/product/benchmark/review.html) in a browser. Choose the answer you would trust in everyday use. Read the proposed actions too. Tie and None are valid. The first 20 sample all topics and each person four times. Optional reasons describe what influenced a choice, not a numeric score. Export before changing browsers. To tally an exported file after judging, run this from this directory.

    python3 votes.py /path/to/river-votes.json

Replies are shuffled within each case. The browser file contains no model map, remote scripts, trackers or real account data. The answer key, CSV, metrics and raw responses will unblind the exercise. Do not give them to reviewers first.

## Reproduce locally without model calls

From this directory on a Mac with Xcode, run the following commands.

    sh build.sh
    python3 report.py --inspect
    python3 findings.py

The Swift binary compiles the actual Stream prompt builder and response decoder. Model dependencies outside this path have minimal type stand-ins. The script regenerates the request from every scene and checks the SHA-256 digest against each response. It accepts either key order for the two outer JSON fields. The message content must match exactly. Future prompt changes intentionally fail the check. Retain this source snapshot to reproduce the run.

## Scope

- Each turn is a separate test with fictional context supplied directly. Prior exchanges, profile summaries and retrieved memories are fixed, including the four-turn history cases. No extra model gets a better context window. The tests cover responses to planning questions in Stream, not River's dedicated planning session or a calendar integration.
- Learning and conversation memory are both enabled for the prompt. Day and hour are fixed at 09:00 on Tuesday 15 December 2026 in each person's local time zone. The backend passes two chat messages and a 2,048 completion token ceiling. Each case is run once per model. The starting order rotates. Some scenarios deliberately resemble prior debugging cases. This is a regression suite, not a held-out estimate of customer outcomes.
- A task-count match requires a non-rejected, non-review Swift response and the expected number of Flow tasks. A zero count does not certify correctness, task identity, timing, memory, tone or factual accuracy. Extra and missed are net count differences per case. They do not catch substitutions. Some expectations are judgement calls, especially prerequisite tasks. The review shows raw proposals. Local validation, timing parsing, learning permissions and later persistence can change the result. No writes, phone notifications or speech transcription are exercised.
- Latency includes network time from the test machine under bounded concurrency, not time to record, transcribe or render. Costs are standard text token estimates from [OpenAI pricing](https://developers.openai.com/api/docs/pricing/) using each response's reported cached, uncached and completion tokens. The uncached sensitivity prices the same token volumes with zero cache hits. Excludes speech, retries, hosting, tax and store fees.
- The live runner is an archive of the metered run. It requires an approved, short-lived Worker override, a separate test identity and the exact model headers. The ordinary production Worker intentionally cannot run it. Do not reset quotas or deploy automatically. To run another experiment, use a new directory and a new reviewed budget. Never mix changed prompts with existing outputs.

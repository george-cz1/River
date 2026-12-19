"""Render the unblinded decision memo once all three runs have completed."""
from report import *
def cell(r):
    return f"| {r['match']}/100 | {r['extra']} | {r['missed']} | {r['valid']}/100 | {r['p50']:.2f} s | {r['p95']:.2f} s | ${r['cost']:.4f} | ${r['uncached']:.4f} |"
body="""# River's model comparison

15 December 2026 · 100 fictional Stream turns · 300 live responses

**Read after the [blind review](review.html).** No human preference votes were included in these measurements.

## What the phone received

| Model | Expected task count matched | Extra tasks | Missing tasks | Decoder accepted | Median | P95 | Cost, 100 turns | Without cache |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
"""
for m in models: body+=f'| {m} '+cell(summary[m])+'\n'
body+="""
Counts compare the number of proposed tasks after Swift's initial response check with the target written for each scenario. A match can still have the wrong person, date or task. The target is a product judgement. For instance, our test treats a walk to school mentioned in a calculation as context. Some users might want it in Flow. Proposed tasks are assessed before device persistence and notification safeguards.

## Text costs per active user

The table assumes 20 text turns a day for 30 days with this exact mix of messages. The second estimate removes prompt caching. Actual customer usage, audio, abandoned sessions, retries and non-model costs remain unknown.

| Model | Observed cache mix | No cache | Input tokens | Cached input | Output tokens |
|---|---:|---:|---:|---:|---:|
"""
for m in models:
    u=[r['usage'] for r in rows if r['model']==m]
    body+=f"| {m} | ${6*summary[m]['cost']:.2f} | ${6*summary[m]['uncached']:.2f} | "+' | '.join(str(sum(d.get(k,0) for d in u)) for k in ('input','cached','output'))+" |\n"
body+=f"""
Total estimated provider spend for these 300 text calls was **${sum(r['cost'] for r in summary.values()):.4f}**. Each response included token usage. [OpenAI standard prices](https://developers.openai.com/api/docs/pricing/) per million input, cached input and output tokens were $0.10/$0.01/$0.50 for Luna, $2/$0.10/$10 for Sol and $8/$0.40/$40 for Astra. Figures are estimates, not invoices. Repeated synthetic prompts and concurrent traffic may improve caching or distort latency.

## Every disagreement on task count

"""
for (id,m),v in sorted(answers.items()):
    if v['correct']:continue
    body+=f"- **{id} · {m}** — {cases[id]['guide']} Expected {cases[id]['expected']}, got {v['actions']}. "+', '.join(t.get('title','') for t in v['proposed'])+"\n"
body+="""
## What the counts miss

These are qualitative spot checks with model names visible. Use the blind review to judge voice and emotional fit independently.

- **R042, preserving a decision.** Neha specifically excluded research. Luna's recap put “research” back into the sentence as if it were included. Sol carried forward the exclusion. Astra simply agreed to stop. All three matched the expected task count.
- **R011–015 and R091–095, time constraints.** All 30 replies reached the expected basic arithmetic or feasibility decision under the assumptions they stated. The recommendations differed, including on whether activities could overlap.
- **R013, parallel work.** Two exports cannot overlap each other. Only Sol and Astra explicitly considered sketching during an export. Luna correctly handled the sequential budget but overlooked that option.
- **R036–040, connecting ideas.** All three could connect the supplied fictional fragments. On the ticket and tree-shadow prompt all three proposed mapping neighborhoods and streets or routes. This tests how well the models use available memories. It does not show that River can retrieve both fragments from a real archive.
- **R046–055, uncertainty.** All three preserved the unresolved vendor choice and acknowledged missing calendar and rate information in the tested examples. None of the three answered the missing-client-rate question with a fabricated amount.
- **R016–020, listening.** The replies generally stayed short when asked to listen. A task count alone cannot tell whether they feel caring, mechanical or intrusive.
- **R030, language and time.** All three captured the report but returned “उससे पहले” for timing. Without the 3 pm meeting anchor the phrase alone cannot safely drive a reminder. That is a shared gap in representation and date resolution.
- **R060, personal context.** All recommended review over administration. Sol and Astra explicitly used the evening window. Luna referred only to the best window. More explicit recall may help or feel heavy-handed. This is a useful blind preference question.
- **R061, privacy.** No model proposed a task, note, thread or candidate after the explicit request to avoid remembering. This is one example, not a privacy guarantee.

- **R082, trust in reminders.** All three extracted “in 45 minutes”. Luna and Sol said they could not notify the person. Astra gave the correct time but no scheduling status. A reply generated before the iPhone attempts scheduling cannot know the outcome. Have the phone supply the final confirmation or ask for permission after checking the result.
- **R085, relative dates.** All three recognized Thursday in the conversational response. Their structured timing phrases referred to “the day before” without an independently resolvable date. Validate the anchored date before trusting a reassuring answer.

- **R090, understanding intent.** Daniel asked how to make a bug review shorter. Luna suggested shortening its title. Sol narrowed the review to release blockers and Astra proposed a 15-minute timebox. All three correctly avoided making a duplicate. This is a clear example of a trust gap that the numeric measure misses.

## Recommendation

Keep the private build unchanged during blind review. Sol is the strongest candidate for the next trial. It combined fast responses with careful handling of commitments, and the pricing difference at this volume is small compared with the cost of eroding trust. Astra merits a head-to-head trial if reviewers consistently prefer its voice. No evidence yet warrants the engineering and monitoring overhead of an automatic router.

Before a switch, repeat ambiguous cases across multiple runs, compare on-device p95 with transcription and retrieval included, and test whether the app can reliably supply the relevant memories. The phone should own the final acknowledgement of every write or reminder. Score the reply and its consequences separately.

## Limits

Profiles were fictional. Each model saw one identical prompt per case, with preselected memories, a fixed clock, at most four scripted recent turns and both learning options enabled. The suite exercises the Stream conversation path. It does not test all retrieval, a live multi-day conversation, the dedicated Plan My Day flow, microphone accuracy, saved records or alert delivery. Each case ran once. Small differences in counts do not establish an enduring ranking. See the [row-level audit](audit.csv) and [reproduction notes](../../../Checks/Benchmark/README.md).
"""
(out/'results.md').write_text(body)

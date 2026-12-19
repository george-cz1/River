# River’s Guided Mind Dump

**Research, design and first implementation · 17 December 2026 · iPhone Stream**

**Product decision** — River leads the first conversation using deliberate broadening (Approach C). A person can say two words, speak for five minutes, or leave after one reminder. Before they leave, they should know what River kept and what will come back. We’ll decide how later conversations work after we’ve tested and refined the first one.

**The central design choice** — Let people finish their own train of thought. When it runs out, River can offer a different place to look. The new subject can come from River. The facts must come from the person.

[Research](#what-the-research-changes) · [First session](#the-first-session) · [Next question](#how-to-choose-the-next-question) · [Examples](#six-conversations-to-design-against) · [System design](#what-must-change-in-river) · [Evaluation](#how-to-find-out-if-this-helps)

## Luna-led first conversation · 18 December 2026

The [audit of the previous build](35-conversation-audit.md) found that examples and proposed stopping points had become a script. The current [first-use policy](../../River/Models/StreamPolicy.swift) gives Luna both dimensions of the mind sweep below. Luna chooses the opening, wording, topics and pace. All quoted exchanges here illustrate behaviours to test.

- On activation with personalization enabled, Stream requests a read-only opening. It supplies local time, language and whether a name is available. The phone fills in an optional name placeholder. The mic stays available. Starting an answer supersedes the invitation.
- Subsequent turns use Stream capture. The conversation travels in one reply. The device validates proposed operations independently and renders actual Flow and Thoughts records. A review can include Luna’s closing reflection. The user can finish or request another invitation.
- A valid checkpoint can restore the current line and item references within 24 hours. Ordinary recent exchanges depend on in-memory receipts. Earlier River lines are bounded to six short excerpts. They are dialogue context, never proof of a commitment.
- Explicit stop and privacy shortcuts remain English-first. Audio may already be recorded and transcribed when a spoken privacy request is detected. Live quality, privacy coverage, cost and multilingual performance need field testing.

[GuidedDumpChecks](../../Checks/GuidedDumpChecks.swift) and the [scripted conversation replay](../../Checks/GuidedConversationAudit.swift) verify client behaviour. They cannot evaluate the questions Luna will actually choose.

### Stage 1 · Extract memory independently of filing

During Guided Mind Dump, River reads two optional sources from the same Luna response. A thread can describe the project behind a task. Individual first-person statements can supply other supported excerpts, even when no Thought was created. The phone checks the evidence against the current utterance. Overlapping evidence such as an intention and project expressing the same thing yields one excerpt.

The guided capture uses the existing temporary Stream store, with up to 60 excerpts for 30 days. No additional inference call or synthetic journal entry is required. A task can remain useful after its associated memory expires. Planning approvals, scheduling rules and permanent profile storage are unchanged. A suggested intention alone does not become an obligation. Stream still excludes private turns, pending corrections, worries and venting from automatic capture.

All excerpts are written together after the primary capture succeeds. A second concurrent capture may contribute its own evidence. A stale edit, consent change or forget must invalidate the old request. Undo removes new excerpts from that capture, and Settings can forget one excerpt individually. The debug log records the resulting memory kinds separately from saved tasks.

[Offline regression checks](../../Checks/GuidedMemoryChecks.swift) cover the project behind a pitch deck, mixed outputs, talk-only facts, privacy, recall, consent, retry and undo. This path applies to new guided turns. It does not mine earlier conversations or change later Stream behaviour.

### Stage 2 · Evolving conversation context

A cue, a blank and a personal disclosure are three different things. The guided request now distinguishes them. An invitation about home marks that cue as offered. If someone draws a blank, Luna can change the angle. If they ask to skip, Luna should leave it alone until they bring it up. Neither answer establishes a fact about their home.

Luna can return optional annotations alongside its reply in the same request. Each turn can contribute up to three short quotes from the current message. A topic can be open for further conversation, waiting on someone, already covered or resolved. Two projects can share an area. An update can replace a specific earlier topic by its session reference. Labels are model judgements. Only the person's words can support an excerpt. The phone ignores invalid annotations independently of the response and never uses them to authorize an operation.

- The phone keeps up to 12 topics, favouring open and waiting threads. It keeps track of cues offered, blank responses and passes. These are hints, with no quotas or required order. This map cannot write a profile, create tasks, schedule notifications or force a question.
- Guided messages and requests for a different prompt can include ten recent exchanges, subject to the existing 15-minute receipt window. Earlier exchanges have shorter excerpts. Standalone prompts already represented in dialogue are omitted. Ordinary Stream and editable task targeting retain their four-turn windows.
- The existing protected checkpoint carries the map for an interrupted session. It expires after 24 hours and is invalidated by consent or dialogue changes. Queued metadata excludes the topic map. Full recent exchanges still depend on available in-memory receipts. The app drops stale conversational responses when a newer answer has started.
- The payload may grow, but this stage adds no separate model request. Debug request logs remain governed by the existing opt-in. A missing annotation leaves River with its normal conversation history. A person's relief and the quality of Luna's choices still need live testing.

[Guided context checks](../../Checks/GuidedContextChecks.swift) exercise reuse, stale responses, grounding, replacement, simultaneous subjects, bounds and checkpoint compatibility.

### Stage 3 · How Luna leads the first conversation

The opening gives permission to speak in fragments and offers one familiar moment to start from. Asking for another prompt should change both the subject and the way River helps someone remember. During capture, Luna chooses whether to follow a thread, offer a new cue, listen or close. Ordinary Stream keeps its coaching guidance. Guided capture shares the same evidence, timing and edit rules and uses the existing request.

Use these moments to review real conversations with consent. The examples illustrate choices, without prescribing lines for Luna to repeat.

| What someone says | What to look for in River’s reply |
| --- | --- |
| “The play. We still need a poster.” | A short answer has substance. If they sound excited, invite the story behind the play. Leave design advice for when they ask. |
| “I sent the form. It’s up to the library now.” | Distinguish waiting from work they still have to do. Leave room for a related concern or a different subject. |
| “No… nothing there either.” | Break the pattern of yes/no checks. Try a different way to remember, such as finishing a sentence. Ease off if the person seems tired. |
| “Let’s skip home. I had two ideas for the club…” | Respect the pass. If they share only one, leave room for the other. |
| “I just want to complain for a minute.” | Listen. Can the person keep talking without having to answer a question? |
| “I need to return the keys. That’s it for today.” | Keep the commitment and close without another prompt. Check the actual review for the saved item. |

[Guided checks](../../Checks/GuidedDumpChecks.swift) and [Stream checks](../../Checks/StreamContextChecks.swift) verify which instructions are sent. Only observing conversations can establish whether the questions feel natural or help people remember more with less effort.

## What the research changes

| Evidence | Design implication for River | Limit |
| --- | --- | --- |
| [Tulving & Pearlstone, 1966](https://www.alicekim.ca/7.ET_Pearlstone.pdf) found that category names made more studied words accessible than unaided recall. | Offer a category someone can search mentally, such as a reply they still owe. | A word-list experiment cannot identify the best first question for a phone app. |
| [A meta-analysis of part-list cuing](https://pubmed.ncbi.nlm.nih.gov/36917371/) found that showing some studied items can impair recall of the remainder. | While someone is talking, keep earlier items available on demand. Test a quiet summary against a constantly expanding list. | Supplying studied items differs from giving a broad category. This is a reason to test the display, not proof that a summary hurts. |
| [Belli, Shay & Stafford, 2001](https://pubmed.ncbi.nlm.nih.gov/11264054/) compared calendar-based and list interviews. Some reports improved, while others showed more overreporting. | Try a familiar event as a cue. Let the person supply what happened. Count incorrect commitments as a cost of prompting. | Retrospective survey interviews differ from remembering intentions. No access to a calendar is required. |
| The [GTD workflow](https://gettingthingsdone.com/what-is-gtd/) separates capturing from clarifying and organizing. Its [Incompletion Trigger List](https://gettingthingsdone.com/wp-content/uploads/2014/10/Mind_Sweep_Trigger_List.pdf) spans personal and professional concerns. | Keep a broad pool of cues behind the scenes. Let people speak without sorting, ranking or dating everything first. | A practitioner method offers a useful structure. It does not establish an optimal order, duration or conversion rate. |
| [College of Policing guidance on non-leading questions](https://www.college.police.uk/guidance/obtaining-initial-accounts/non-leading-approach-questioning) describes how misleading prompts can introduce unsupported details. | Use the person's own terms. Leave room for “no.” Never turn the assistant's example into a task or a profile fact. | Transfer the interviewing precaution only. River is a voluntary personal tool. |
| [Fuermaier and colleagues, 2013](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0058338) compared 45 adults with ADHD and 45 matched controls. The largest group difference on their task was in planning. Differences in recalling and carrying out a plan were smaller. | Let a person say fragments. River can separate actions from possibilities and defer sequencing until asked. | One task and sample cannot predict an individual's needs. Do not diagnose, assume forgetfulness or infer attention from a pause. |
| [Gilbert, 2015](https://pubmed.ncbi.nlm.nih.gov/25404057/) found that external reminders improved performance in experiments on delayed intentions. [Masicampo & Baumeister, 2011](https://pubmed.ncbi.nlm.nih.gov/21688924/) found that specific plans reduced interference from unfinished goals in their studies. | Give a credible answer to “What happens next?” Show an actual alert time, an unconfirmed suggestion or an unscheduled task accurately. | These studies do not establish that capture alone brings relief or that every thought needs a plan. |
| [Horvitz on mixed initiative](https://www.microsoft.com/en-us/research/publication/principles-mixed-initiative-user-interfaces/), [Amershi and colleagues on human–AI interaction](https://www.microsoft.com/en-us/research/publication/guidelines-for-human-ai-interaction/) and [Google’s conversation design guidance](https://developers.google.com/assistant/conversation-design/questions) address initiative, correction and question scope. | Accept unexpected answers. Give the user control over stopping and correcting. Narrow the question when ambiguity has consequences. | Interaction principles guide the design. Exact rules below are product hypotheses. |
| [Lally and colleagues, 2010](https://doi.org/10.1002/ejsp.674) studied repeated everyday behaviours in stable contexts. Automaticity developed gradually and varied across people. | Evaluate confidence and relief at the end of the first conversation. Leave habit formation for a separate study. | A first session cannot demonstrate habit formation. These were everyday behaviours, not River usage. |

**Synthesis.** Start with a cue that makes a memory easier to reach. Let the person supply their own associations. Offer breadth when the conversation narrows. Show evidence of a reliable handoff. Research supports testing these decisions. It does not validate a particular script or promise that every thought will surface.

## What the first conversation should achieve

Design for someone who is curious, skeptical or ready to leave. Some people will arrive ready to talk. Let them start immediately. The first experience should earn confidence even if the person gives River very little.

**Example.** Someone says “I need to send the photos to Jo.” Capture the task and show it in Flow. At a natural pause, ask “Any ideas you’d like to keep for later?” If that brings back a half-formed idea for a photo book, show it in Thoughts with no deadline.

The first impression to aim for is “I came here with one thing, remembered something else, and now I know where both went.” One correctly handled item is also a success. Never manufacture a second item to demonstrate breadth.

## The first session

### 1 · One familiar place

After activation and disclosure of how capture and memory work, open Stream. Keep the preferred name local. Preserve the white background, breathing waveform, microphone and familiar text alternative. No long explanation, questionnaire, progress wheel or second recording surface.

Ask Luna for a familiar moment that someone can picture and answer in a few words. Test whether people can respond even after an unusual day. An opening scene suggested by River supplies no evidence about the person.

The mic is the primary action. **Try another prompt** changes the cue without requiring an answer. **Finish** stays reachable throughout.

### 2 · Let the person speak

Keep the active question visible while recording. Never interrupt a long answer to get a date, celebrate an item or ask about the last noun. A person can ignore the question entirely. After sending, show their words when available, with access to correction. The wave can show processing. Reserve text status for information someone can act on.

Under the current turn, show a quiet, expandable line once items are actually saved. For example, **2 tasks · 1 thought**. Show the newest concrete result alongside it, such as “Call the dentist · No reminder set.” The line opens the items in place. Alert status belongs to its task. No score, confetti, required minimum or quota for life areas.

A person can continue talking without opening the list. If processing is slow, keep capture available and preserve turn order. A new recording takes priority over an arriving question. Never change the question underneath an answer.

### 3 · Offer one useful cue, or leave space

River can follow an unfinished thread, invite a new subject, resolve one consequential ambiguity, listen without another question, or wrap up. It can show the next question without a spoken preamble. Avoid restating the whole answer. If the person is midway through a list, “Go on” can be enough.

### 4 · Close with proof

**Illustrative session.** The person says “Call the dentist. Need to send the draft by Friday. Maybe start a newsletter. Remind me Thursday at nine in the morning about the draft.” Assume the device has confirmed the alert for the intended Thursday.

> **Here’s what I’ve got**
>
> **Flow · 2**  
> Call the dentist · No reminder set  
> Send the draft by Friday · Reminder set for Thursday at 9 am
>
> **Thoughts · 1**  
> Start a newsletter · Idea
>
> Next time something comes to mind, tap the mic and say it.
>
> **Done**

Three records. One linked alert. Never count a reminder as a fourth thought. Show an unambiguous local date around week boundaries. Let the person expand, correct, change timing or undo an eligible result. Show unresolved items above the summary when action is needed. “Thursday at 9 am suggested” and “Notifications are off” are different from “Reminder set.”

Done closes the first conversation. No profile approval gate. If nothing was captured, omit the empty receipt and simply make the mic available. If the person only wanted to talk, respect that outcome.

## How to choose the next question

These principles guide the conversation. The phone does not choose a cue or count areas covered.

### Keep two maps in mind

**Where to look** might include work, study, household responsibilities, relationships, errands, personal projects, learning or leisure. **What is occupying attention** might be an unfinished action, promise, wait, idea, decision, worry, recurring responsibility or intention. They are independent. A household idea deserves the same care as a business idea.

Treat each as a possible retrieval cue. Unknown does not mean missing data that must be filled. Do not infer employment, family structure, money, health or relationships. Avoid probing sensitive subjects. Only use a person's own sensitive topic to respond to the immediate request within River's safety boundaries.

### Guidance for Luna

1. **Respect the latest instruction.** Stop, skip, correct, delete, change topic or listen takes precedence. “That’s it for work” closes work. “That’s it for today” closes the session. A silence is neither consent nor a refusal.
2. **Protect the current thought.** Resolve a possible misheard action or uncertain requested alert before claiming success. Ask at most one necessary question. Let nonessential details wait. A date for every task would turn capture into administration.
3. **Check for a loose thread.** If the person explicitly said “there’s another thing,” return to it after the current thought. If they are still listing things, yield. Never make them answer a prompt to keep speaking.
4. **Broaden deliberately.** After a useful result on one topic, prefer a different kind of thought over another question about that topic, unless the person wants depth. One new direction can be adjacent, such as an idea alongside an active project. A second can change the setting entirely, such as a recent conversation. This is how River can uncover something never mentioned.
5. **Recover from a blank.** Try one concrete scene or familiar action. If that fails too, stop leading. Offer the mic and an optional new prompt. A short answer like “passport renewal” is informative. Length alone says nothing about engagement.
6. **Stop when the next question has little value.** Acknowledge fatigue or a self-contained dump. Leave room for more if the person wants to continue. A long answer or a short one alone cannot decide this.

When two questions qualify, prefer the one that can surface a useful item with less effort and less personal disclosure. If neither would change what River can help hold, stop. Never ask two questions in a turn.

### Illustrations for evaluation

| Situation | Possible cue | What it could surface | What to avoid |
| --- | --- | --- | --- |
| Someone names one project | “What else, if anything, has been on your mind alongside that?” | Parallel work, responsibilities, a personal issue | Assuming a second project exists |
| Only obligations so far | “Any idea you’d like to keep, even if you never act on it?” | Side projects, creative ideas | Turning an idea into a commitment |
| A blank after a broad opener | “Think of the last conversation you had. Anything to get back to?” | A reply, promise or decision | Claiming River can read messages |
| A run of work topics | “Anything outside that you’d like to put down here?” | A change of setting | Assuming home or family obligations |
| Another blank, if the person requests help | “Anything you’ve been meaning to replace or fix?” | A tangible errand | Giving a list of suggested purchases |
| Several unfinished actions | “Are you waiting on anything before you can move one of these along?” | A dependency | Inventing a person or deadline |
| An upcoming event volunteered | “Is there anything you want to remember before then?” | Preparation | Treating the event time as the reminder time |
| Multiple ideas, no actions | “Is there another thought you’d like to keep with those?” | A related idea | Forcing a plan |
| “I can’t stop thinking about it” | “Would you like to leave it here or talk it through?” | Desired mode | Offering a diagnosis or converting distress into a task |

Interpret a negative answer in context. “Nothing else” ends the session. No claim of completeness. An unmentioned idea can remain undiscovered, and that is acceptable.

## Six conversations to design against

These are fictional design cases. The words in brackets describe expected behaviour.

### 1 · The person who never mentions a second project

> **Person** · Building a website.
>
> **River** · Anything about the website you’re trying to remember?
>
> **Person** · I need to get the photos from Jo.
>
> *[One action in Flow. No invented date.]*
>
> **River** · Any ideas you’d like to keep, even if you never act on them?
>
> **Person** · Actually I’ve been thinking of doing weekend photo walks. Maybe a little guidebook too.
>
> *[Two ideas in Thoughts. Neither assigned to the website without evidence.]*

The switch from doing to imagining supplies a new way to search memory. If the person instead says “No, just the website,” retire the ideas cue. If they say “I’m already running two other sites,” ask about those only if they want to continue. Never equate the word “website” with entrepreneurship.

### 2 · The person who goes blank

> **Person** · No idea.
>
> **River** · Think of the last conversation you had. Anything to get back to?
>
> **Person** · Oh, the keys. I said I’d return them.
>
> *[Save “Return the keys.” The assistant’s mention of a conversation creates no second item.]*

If the second answer is “Still nothing,” show “That’s okay. You can come back whenever something comes up.” No further automatic prompts. A mic tap still works.

### 3 · The person with thirty seconds

> **Person** · Remind me to bring the form tomorrow at eight.
>
> **River** · Eight in the morning or evening?
>
> **Person** · Morning. That’s all.

Resolve against the local date at capture. Schedule only when allowed. Display the result, then end. If permission is denied, show the saved task and “Notifications are off. No reminder set.” Do not launch a permission loop or ask about other areas.

### 4 · The person who says it all at once

> **Person** · Need to send the invoice, wait, I sent that. I’m waiting for approval. Pick up the frame, and maybe learn to make my own frames someday. That’s it.

No task to send an invoice. Preserve waiting status where supported, one pickup action and one possible future interest. Avoid creating a woodworking routine. Stop. Review corrections in the full utterance before writing.

### 5 · The person who needs to be heard

> **Person** · I’m worried about how that conversation went. I just need to say it. Don’t save that.
>
> **River** · I hear you. We can leave it there.

No new task, Thought, alert or lasting profile fact. Explain any unavoidable processing and retention before capture. This proposed behaviour needs a verified privacy path across pending files, memory and diagnostics before River can promise it. Never ask who the conversation was with.

### 6 · The person interrupted in the middle

> **Person** · I need to check the deposit. And there was another thing about the trip.
>
> *[A call interrupts just after the first item is committed.]*
>
> **River, on a valid return** · You mentioned one more thing about the trip. What was it?
>
> **Person** · Never mind. Actually, I want to talk about an idea.

Keep one deposit task, retire the trip thread and follow the person’s new direction. If privacy or context has changed, offer a neutral resume action instead of displaying old details.

## What must change in River

### Design changes from the previous interview

| Starting point | Design target |
| --- | --- |
| [Introduction policy](../../River/Models/StreamPolicy.swift) limits answers to three and prioritizes one practical suggestion. Its meeting response parser treats the exchange as talk. | Give guided capture a distinct session state within ordinary Stream. Remove the interview limit from that path. Keep explicit profile editing separate. |
| [Stream captures](../../River/Views/StreamView.swift) already persist text or audio, stamp the question, process ordinary actions and provide receipts. Introduction turns exclude the normal Stream memory token and use a separate handoff for capture. | Use the regular capture path from the first utterance. No need to repeat or resubmit a thought. Retain guided receipts independently of introduction dismissal. |
| [Context assembly](30-stream-context.md) has bounded recent dialogue, question and selected context. [Memory](../../River/Services/StreamMemory.swift) separates approved facts, temporary excerpts and checkpoints. | Add minimal session context for subjects already mentioned, unresolved references, declined cues and the active question. Do not add an inferred life profile to every request. |
| [Reminder service](../../River/Services/TaskReminders.swift) checks permission and eligibility. [Stream openings](31-proactive-follow-ups.md) can offer later help. | Reuse actual device state for receipts. Suppress competing greetings while guiding. |
| [Thoughts](../../River/Views/Journal/JournalStreamView.swift), [Flow](../../River/Views/FlowTabView.swift) and the [week draft](18-scheduling.md) already have distinct jobs. | Link to the actual records. No extra inbox, forced weekly plan, habit tracker or new notification schedule. |

### When the first conversation ends

Track first-use status separately from the temporary transcript. A call or app restart may resume the same unfinished conversation from a valid checkpoint. Never replay the opening or import an earlier answer twice. Finish, an explicit stop or dismissal ends the session, even when nothing was saved. An expired checkpoint cannot restore the session. Late model replies can update valid capture results but cannot reopen a closed conversation.

### Who decides what

**Luna leads the conversation.** Use one reply for any acknowledgement, reflection, invitation or closing. A separate wrapUp flag requests the review. The phone does not require labels for conversational topics. A person can return to the same subject as often as useful.

**The phone enforces consequences.** Check consent, evidence, current revisions and the active turn. Use local confirmation controls for consequential operations. Counts, alert times and success language come from committed state. Discard superseded invitations. Show retry on a failed invitation and keep capture available.

**The person stays in control.** Separate saving a task or thought, using conversation memory, approving a durable profile and scheduling a notification. Explain these differences in plain language before first use. Honour existing settings. A submitted thought can create a record under ordinary Stream rules. It cannot silently promote “I might start running” into a recurring profile routine.

### Minimum session state

- A local session identifier, current turn, capture IDs, sequence and status. Reference saved items by ID and revision. A copy of every past transcript is unnecessary.
- The River line shown when recording began, bounded prior prompts and an identifier for any pending invitation.
- Consent version, local time and zone at capture, checkpoint expiry and pending operations. Keep the session recoverable only under valid permissions. Clear ephemeral prompts and inferred state on completion, expiry or reset.
- Send only the fields needed for this turn. Do not upload contact lists, messages, calendars, complete task inventories or an inferred map of private life. If automatic retrieval is off, use only permitted live dialogue. If cross-launch context is unavailable, retain eligible captured work and resume without exposing prior context.

### Failure and correction rules

| Event | Required result |
| --- | --- |
| Two submissions overlap or a retry returns twice | Use stable capture and item IDs. Commit each effect once. Reconcile device alerts separately. A late reply cannot replace a newer question. |
| “Actually, not Friday, Monday” | Bind only to an unambiguous target. Confirm a consequential edit as required. Retire the old alert only through a verified update. If two tasks fit, ask which. |
| “The other one too” | Resolve against the shown options or ask. Never guess from general profile similarity. |
| Transcription uncertain or network unavailable | Keep eligible input recoverable. Show “Needs review” or “Still on this phone” with an available action. Never count it as sorted. Do not ask for more context to mask a failure. |
| Notification denied, scheduling failed or permission changed | Keep task status distinct from reminder status. On return, reconcile before displaying an alert as active. Never silently shift a missed reminder forward. |
| App closes after a write | Rebuild the receipt from record IDs, including edits and deletions. Resume the remaining question only if valid. Do not reimport saved work. |
| “Undo that” or “forget that” | Clarify the scope if task, profile and reminder could all be meant. Respect existing undo restrictions. An alert or edited item can require separate handling. |
| Finish while work remains | Stop prompting immediately. Show committed results and pending items separately. Make outstanding work findable later. Finish is not deletion. |
| Explicit privacy request or consent reset | Suppress new derived data in the affected scope. Discard stale model output. Inspect local queues, backups and debug history before claiming deletion. |

### Cost and responsiveness

Budget one additional request for the opener after activation and one for each requested fresh prompt. Normal conversation uses the existing capture request. Transcription, retrieval and retries may add cost. Measure cost per session and time to the first useful response. There is no separate call for the recap.

## How to find out if this helps

### First, test the conversation without building it

Use a researcher playing River with paper or static screens. Tell volunteers a person is simulating the assistant. Use fictional or low-stakes examples and allow private omissions. Give the facilitator only what the participant says. Show the result after each turn. Never ask someone to prove they have a busy mind.

Use C for every first conversation. Test how to deliver it. Vary one thing at a time, such as the opening cue, when to broaden or how much of the saved result to show. Keep the mic, time available and ability to finish consistent. Give each participant only one first experience.

Test an interruption during the first conversation. Can the person resume without repeating themselves? Test an explicit early finish separately. Does River stop asking questions immediately and make any pending work clear?

Start with a small qualitative pilot across different lives. Include terse speakers, people who go blank, people who speak at length, students, carers, shift workers, people between jobs, creators and people who describe attention challenges. Include people who prefer typing and people speaking in another language. No diagnosis is required. Do not coach participants to mention multiple projects.

**The hidden-topic test.** Give participants a fictional situation with one obvious undertaking, an unrelated private idea and a household errand. The facilitator cannot see the latter two. Let participants start with as little as one word. Repeat with different volunteers whose scenario genuinely has only one concern. River should create an opening for the hidden topic and accept its absence equally well. Never award a point for guessing content.

**Then test natural recall.** Use a separate group without a seeded list. At the end ask privately, “What came to mind that you hadn’t planned to mention?” and “Was there anything you felt pushed to say?” A pre-session inventory could itself prompt recall. Do not report a percentage of all thoughts recovered.

### Measure relief and trust together

| Question | Evidence |
| --- | --- |
| What earned confidence? | Ask “What stood out, if anything?” before mentioning the design goals. Then ask “What would you trust River to handle next time?” Check whether that expectation matches what River can actually do. |
| Did guidance surface something useful? | Share of sessions with a participant-confirmed additional item after a cue. Separate volunteered items, prompted items and false additions. |
| Did it feel lighter? | Optional before and after rating of how much the person feels they must hold in mind. Ask which prompt felt like work. Compare abandonment and time to first correct result. |
| Can the person rely on the result? | Ask them to identify what was saved, where it went and which alert will fire. Check against records and device state. Count missed and invented commitments separately. |
| Did we respect their control? | Unwanted questions after refusal, repeated cues, correction effort, duplicate records, private details retained and alerts without authorization. |

**Decision rule.** Choose the cue wording, timing and receipt that surface useful thoughts with the least effort and the clearest understanding of what was saved. If people feel pushed, move the cue later or stop sooner. Treat an impressive first reaction followed by confusion about a reminder as a failure.

**Release blockers.** Any reproduced unauthorized alert, false reminder confirmation, loss of committed work, duplicate effect on retry, private fact saved against instructions or continued probing after an explicit stop blocks rollout until fixed and retested. Offline tests can verify those boundaries.

## Scope of the first build, if approved later

1. Keep the familiar Stream surface. Add a guided state, a concrete opening, a user-controlled alternative, ordinary per-turn capture, correction, Finish and a truthful receipt.
2. Add selective broadening and interruption recovery. Exercise the six cases above with scripted responses, stale revisions, rapid submissions and denied permissions.
3. Evaluate free-form speech with consent. Check whether people who start with very little can uncover a useful thought and understand what River did with it.

Keep the Wheel of Life, progress scoring, streaks, automatic life profiling and shareable summaries out of the first test. **What did River help the person put down, and do they feel comfortable letting it go?**

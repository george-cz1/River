# How can River help?

**Free your mind.** Say something once, find it when you need it, and know what to do next.

Someone might leave a call thinking, “I owe Jo a draft by Thursday. I’m worried the opening drags. Maybe we should start with the customer story.” A useful River keeps the draft in Flow, keeps the worry and idea in Thoughts, and makes the reminder status visible. If they ask where to begin, it can suggest trying the customer story as the first paragraph. It should take less effort to say all that than to decide where each part goes.

This is the capability inventory for the iPhone app. Each row describes a way to help and the smallest piece of context that makes a difference. Use it to decide whether to ask a question. It is not a script to take someone through.

**How to read this** · The first six sections describe implemented paths. Interpretation and advice depend on the model. A proposed plan, a suggestion and a confirmed change are different outcomes. See [Get to Know Me](33-first-use.md) for what happens during the first conversation.

## 1 · Get it out of my head

| What the person needs | What River can do | What River needs |
| --- | --- | --- |
| “I’m going to lose this thought.” | Record speech or take text in Stream. Show the words after transcription. | The thought. A name, project list and schedule are unnecessary. |
| “I have five things at once.” | Extract several actions and thoughts from one message. Show what went into Flow and Thoughts. | The person's own distinctions between commitments, ideas and possibilities. Ask only about consequential ambiguity. |
| “I just need to talk.” | Respond conversationally, reflect a worry, think through an idea or answer a question without requiring a new task. | Whether they are venting, exploring or asking for action, usually evident from the message. |
| “I don’t know where to start talking.” | Offer a short opening in Stream. Ask another question when requested during the introduction. | No profile for a general opening. Use approved context selectively for a personal one. |
| “That’s not what I said.” | Review uncertain transcripts, correct words, retry processing and inspect results. | The correction. Avoid making someone repeat the whole story. |
| “I got interrupted.” | Keep supported pending captures, draft answers and unfinished introductions on the device. Resume a planning conversation separately. | The same installation, valid checkpoint and permissions. Recovery is time-limited. |
| “Something occurred to me while focusing.” | Quick dump during a focus session, then return to the work. | Just the interruption. |

[Stream implementation](../../River/Views/StreamView.swift) · [Conversation continuity](27-memory-architecture.md) · [Focus](../../River/Views/FocusView.swift)

## 2 · Help me make sense of this

| What the person needs | What River can do | What River needs |
| --- | --- | --- |
| “Is there a simpler way?” | Suggest a smaller experiment, compare tradeoffs or identify a next step in conversation. | The desired outcome and one constraint if it changes the advice. |
| “I can’t choose.” | Compare the options against what matters to the person. Keep an open decision distinct from a commitment. | The options and, only when missing, the deciding factor. |
| “Where did that idea go?” | Search Thoughts and browse ideas, worries, reflections, decisions, gratitude and venting. | A word, subject or type. |
| “These are all about the same thing.” | Show subjects, related thoughts and linked tasks. Suggest relationships from context. Let the person change a type or subject and undo corrections. | Enough evidence to distinguish the subject. Leave uncertain links open. |
| “What have I said about this?” | Ask River about a collection using excerpts from up to 12 notes. | A selected collection and question. Results cover the supplied evidence only. |
| “I want to think about that again.” | Continue a selected thought in Stream, or add a linked first step to Flow. | Which thought and what to add. Selecting a thought shares it and its subject when sending. |
| “I keep coming back to this.” | Surface related material and remembered topics for reflection. | Multiple relevant examples. No inference about personality, diagnosis or mental health. |

[Thoughts](../../River/Views/Journal/JournalStreamView.swift) · [Thought actions](../../River/Views/Journal/JournalEntryRow.swift) · [Shared subjects](24-shared-subjects.md) · [Project inference](25-project-inference.md)

## 3 · Turn intention into progress

| What the person needs | What River can do | What River needs |
| --- | --- | --- |
| “This feels too big.” | Suggest a first move, use Make it smaller in Flow, or create related project steps from an actionable Stream request. | A concrete outcome. Ask about the obstacle only when the first step depends on it. |
| “I’m doing several things at once.” | Relate work to a project, distinguish the goal from its steps and show one actionable item in Flow. All tasks keeps the wider list accessible. | Distinct names or enough context to tell projects apart. A profile project alone creates no Flow records. |
| “I can’t do this yet.” | Account for prerequisites and waiting items. Make an item ready again when appropriate. | The dependency or what is pending. Elapsed time cannot prove someone replied. |
| “The task changed.” | Propose a supported change to an identified open task, or let the person edit it directly. | A clear target and change. Confirm ambiguous references before applying edits. |
| “I need to finish or drop this.” | Mark done, undo supported actions, delete tasks and review deleted work. | The intended task. Ignoring a prompt is never completion. |
| “I keep drifting off.” | Start timed work and breaks, pause, skip or end a session, use Live Activity controls, review focus history and optionally restrict selected apps. | A task or session length. Blocking requires device authorization and compatible access. |

[Project rules](17-projects.md) · [Flow](../../River/Views/FlowTabView.swift) · [Task breakdown](../../River/Views/Stream/TaskBreakdownSheet.swift)

## 4 · Make time visible

| What the person needs | What River can do | What River needs |
| --- | --- | --- |
| “What should I do today?” | Plan in Stream using open work, answers and relevant memory. Review what fits a time budget, change the budget and accept a plan. | Real tasks and available time. If the list is empty, start with one actual commitment. |
| “How long might this take?” | Show effort estimates, allow corrections and use eligible focus history to inform planning. | A defined task. Estimates remain uncertain. |
| “Where does everything fit?” | Draft blocks across today and the following 13 local dates. Browse Monday–Sunday, see daily totals, gaps and unplaced work. | Explicit free hours, estimated work, relevant busy periods and dependencies. Without free hours, show what is missing. |
| “I have a fixed commitment.” | Confirm supported free or busy windows from Stream, or add hours manually. Account for supported timed routines. | A day and usable time range. A morning habit alone does not authorize a block. |
| “My week changed.” | Review a replacement plan, keep or stop an accepted plan, and optionally move missed work. Validate revisions, time zone and availability. | The change and the user's choices. Browsing a draft changes nothing. |
| “I got distracted while planning.” | Pause planning for a new thought and return to a valid checkpoint. | The unfinished plan. |

[Day planning](../../River/Views/Stream/DayPlanReview.swift) · [Scheduling boundaries](18-scheduling.md) · [Local time](14-time.md) · [Rhythms](15-rhythm.md)

## 5 · Remember on my behalf

| What the person needs | What River can do | What River needs |
| --- | --- | --- |
| “Don’t let me miss this.” | Automatically schedule an eligible, clearly timed commitment with smart reminders enabled and iOS permission. Otherwise offer an inline choice when appropriate. | A real task, reliable timing and permission. The scheduled time on the task is the confirmation. |
| “I need a head start.” | For supported deadlines, offer preparation and a later check. Choose one, change the time, decline, undo or stop alerts. | A clear deadline and enough lead time. No endless escalation. |
| “Help me remember to plan.” | Offer a configurable daily planning reminder. | Explicit setting and notification authorization. |
| “I opened River. What matters now?” | Offer help near an eligible deadline or accepted work block. Hide the title until revealed. A direct acceptance can request a read-only first step. | An eligible task and enabled personalization. Respect quiet periods, dismissals and competing alerts. |
| “Give me some space.” | Dismiss an opening, turn off questions, respect known sleep windows and avoid repeated prompts. | An explicit choice or sufficient evidence of a sleep window. |

[Reminder controls](../../River/Views/TaskReminderEditor.swift) · [Notification service](../../River/Services/TaskReminders.swift) · [Follow-ups](31-proactive-follow-ups.md)

## 6 · Know enough that I don’t have to start over

| What the person needs | What River can do | What River needs |
| --- | --- | --- |
| “Know what I mean by my project.” | Use an approved introduction, recent exchanges, selected excerpts and related work to resolve references. | A clear connection. With two plausible projects, ask which one. |
| “Remember this about me.” | Review an introduction, add more by voice, edit it and approve durable roles, projects, preferences, routines, goals or context. | Their words and approval. A preferred name is used locally in the greeting. |
| “That’s just for this week.” | Support bounded exceptions, corrections and retiring old information. Keep temporary conversation excerpts separate from approved facts. | A clear target and scope. An exception must not silently rewrite the base routine. |
| “Let me see or change what you use.” | Review, correct or forget remembered information, adjust planning memory and control automatic conversation memory. | The relevant record or setting. Turning off automatic memory does not delete the approved introduction. |
| “Don’t make me explain again.” | Carry the current question and recent dialogue into a reply. Select a small amount of relevant background and let a new topic take precedence. | Current consent and valid sources. Retrieval can miss things. |

[Memory changes](28-memory-evolution.md) · [Retrieval](29-retrieval-audit.md) · [Context sent to Luna](30-stream-context.md) · [Memory controls](../../River/Views/PlanningMemoryView.swift)

## What we should never sell as automatic

- Writing to an external calendar, reading messages, contacting people, paying bills or completing real-world work.
- A guaranteed schedule from a single vague project, perfect assignment of unnamed ideas or a reminder for every deadline. Some time and language patterns are limited to English.
- Habit streaks, a comprehensive life assessment, a daily mood score, a shareable snapshot or a clinical interpretation of someone's mind.
- Unlimited recall or guaranteed recovery after a reset. AI, voice processing and some focus features depend on entitlement, connectivity, device support and permission.

## The question worth asking

Before asking, finish this sentence internally. **If they answer A, I will do this. If they answer B, I will do something different.** When the two responses lead to the same help, skip the question.

For a draft due Friday, asking whether the person needs to write it or is waiting for feedback changes the next step. Asking what they do to unwind rarely does. Save broader learning for the moment it can help.

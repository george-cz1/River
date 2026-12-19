# Five conversations to prototype in Stream

**Fictional walkthroughs · 14 December 2026 · Design and acceptance fixtures**

[Conversation architecture](06-conversation.md) · [Customer profiles](01-customer.md#five-lives-river-should-fit-into)

Run each story on one continuous Stream surface. Keep the waveform, mic and text input available. Let the participant answer in their own words. The examples illustrate decisions, not mandatory dialogue. All calendar details below come from the participant or a previously agreed plan.

### Using the prototype

[Open Stream](stream.html) in a browser. Choose a journey on the left or use the Demo menu on a phone. The clock icon shows earlier turns. The circular arrow resets just the current journey. Pause and continue, switch tabs, or reload to test resuming an unfinished draft. The demonstration uses browser session storage when available. Use fictional text only.

Suggested replies drive the script. Tap the mic to preview the first reply without recording. For an interruption, type a new thought. Choose Flow or Journal, or prefix it with `task:` or `note:`. Extra tasks stay visible outside the original example's counts. The example does not interpret arbitrary natural language, connect to a calendar or issue notifications.

## Arjun · Plan a whole day

**Monday at 9 am, Bengaluru.** Arjun has ten open Flow tasks. His gym session is over. He has agreed to use mornings for creative work when possible. No calendar access. He opens Stream and says “Let's plan today.”

| Turn | What River asks | Arjun's reply | What changes |
| --- | --- | --- | --- |
| 1 | “What time do you have today?” | “Nine to five. Meeting eleven to noon, lunch twelve to one, calls three to five.” | Two free windows of 120 minutes each. No evening assumed. |
| 2 | “The proposal is due tomorrow. What would you like to do before your meeting?” | “Onboarding designs. I need ninety minutes.” | Draft designs from 9 to 10.30. |
| 3 | “Would an hour after lunch be enough for Mira's proposal?” | “Yes. Also, I had an idea for a podcast about design.” | Draft 1 to 2. Show “Podcast idea saved in Journal.” Preserve the planning thread. |
| 4 | “Flights or the accountant call before eleven?” | “Flights take fifteen minutes. Mark the accountant call done. We spoke Friday.” | Draft flights from 10.30 to 10.45. Complete the unique call and show Undo. Reconcile its alert. |
| 5 | “Your payroll approval is due today. Will half an hour be enough?” | “Yes. The invoice is waiting on Mira.” | Draft payroll from 2 to 2.30. Mark the invoice as waiting in the draft. |
| 6 | “Could pricing, the article, groceries and calling Mom wait?” | “Call Mom today, fifteen minutes. The others can wait.” | Draft the call from 2.30 to 2.45. Leave three tasks open outside today. |

**Stream now shows**

> **Monday**
>
> 9.00–10.30 · Onboarding designs  
> 10.30–10.45 · Book flights  
> 11.00–12.00 · Meeting  
> 12.00–1.00 · Lunch  
> 1.00–2.00 · Mira's proposal  
> 2.00–2.30 · Payroll approval  
> 2.30–2.45 · Call Mom  
> 3.00–5.00 · Calls
>
> Two 15-minute gaps remain. The invoice is waiting on Mira. Three things can wait. The accountant call is done.
>
> **Use this plan**　 **Adjust**　 **See all 10**

**Acceptance check.** Five planned tasks take 210 of 240 available minutes. One waiting, three left for later and one completed account for all ten. The podcast stays outside Flow. No alert is implied. On acceptance, Flow starts with the designs. If Arjun discards the draft, only the explicit completion and separate Journal capture survive.

**Change the conditions.** At 1 pm an urgent client call takes 1–2. Only 60 minutes remain before the 3 pm calls. The proposed remaining work takes 105 minutes. River says “We're 45 minutes short. Could we outline the proposal today and finish it tomorrow?” If he agrees, reserve 15 minutes for the outline and keep the proposal open. Check tomorrow's deadline and availability before promising a finish. Never move payroll without agreement.

## Neha · Return after a gap

**Wednesday, Hyderabad.** Neha has been away for two weeks. She has 47 eligible open tasks. A brief due today sits at position 43 in the old list. She has ten minutes and no appetite for a review.

> **Neha** “I'm already running late. Just tell me what to do first.”
>
> **River** “The client brief is due today. Spend ten minutes listing the three questions it needs to answer.”

Stop. Leave the brief open. A ten-minute start cannot satisfy the whole brief. No backlog count or extra interview on this path.

That evening Neha asks to review everything. Start from the current inventory. River asks “Three things have deadlines close by. Shall we start there?” She reviews those first, then tackles groups. The figures below are local, expandable and mutually exclusive. A group label alone never authorises a change.

| Group | Decision | Reviewed so far |
| --- | --- | --- |
| 3 near deadlines | One finished, two planned | 3 |
| 12 client follow-ups | Five waiting, seven planned for the week | 15 |
| 9 admin tasks | Leave all nine for later | 24 |
| 15 research tasks | Keep all fifteen open for next month's review | 39 |
| 8 uncategorised items | Three completed, two waiting, three explicitly undecided | 47 |

**Interruption.** Close the app after admin. On return, show “We reviewed 24. Want to pick up with research?” Closing the app never converts the other 23 to deferred. If Neha replies “Another day,” preserve progress without scheduling a nudge.

**Acceptance check.** Nine planned, seven waiting, 24 left for later, four completed and three deliberately undecided sum to 47. The ending reads “All 47 reviewed. Three still need a decision.” If one task arrives while she is away, surface it separately. If another previously reviewed task changed, reopen its decision. Do not quietly include either in a group she already approved.

## Maya · Capture an idea without losing the plan

**Friday, Mumbai.** Maya is planning the afternoon. River asks “Would you like to send the invoice after delivery?” She answers “A poster series based on local signs could be fun. Save that.”

> **River** “Saved the poster idea in Journal. We left the invoice open.”
>
> **Maya** “Yes, after delivery. And remind me at four.”
>
> **River** “Send the invoice · Today at 4 pm”　 **Set reminder**　 **Other**

Assume it is 1 pm and the client and invoice are unambiguous. The idea was an interruption, not an answer. Her next message names the timing. Preserve the invoice's existing ID and verify the alert after she accepts. If two invoices match, ask which client first.

**Later.** Maya asks “What was that idea about signs?” Use permitted Journal search and show the original source. If retrieval fails, say so. When she says “I just wanted to remember it,” close quietly.

**Acceptance check.** One Journal idea, one existing invoice, at most one confirmed alert. No new project, habit or weekly question. With notifications disabled, show that the invoice remains saved and no alert is set. A bare “yes” after another question requires a target check.

## Sarah · Check ownership and protect time

**Tuesday evening, London.** Sarah says “White shirts for school Thursday morning. My partner might already have bought them.” Wednesday evening is already reserved for herself.

> **River** “Would it help to check with your partner before buying anything?”
>
> **Sarah** “Yes. Remind me Wednesday at lunch.”
>
> **River** “Check about the shirts · Wednesday at 12.30 pm?”　 **Set reminder**　 **Other**

Show the proposed time because “lunch” has no confirmed hour. Sarah confirms. The device verifies the alert for checking. There is no shopping task yet.

**Wednesday morning.** “He got them. We don't need to check.” Resolve the specific check and verify removal of its pending alert. If the device cannot verify removal, show that uncertainty.

**Alternative.** “He hasn't bought them. I have twenty minutes after school pickup.” Ask whether that is enough for shopping. If the trip takes 40 minutes, surface the mismatch and ask for another option. Her evening stays protected.

**Acceptance check.** No duplicate purchase, implied family profile, weekly recurrence or automatic use of personal time. Her evening review should not reopen a completed check. A missed notification alone never proves the shirts were bought.

## Daniel · Resume safely after priorities change

**Monday morning, New York.** Daniel requests two writing sessions this week. He confirms Tuesday and Thursday from 9 to 10 am. On Tuesday at 9.20 he is interrupted. He types an approved, non-sensitive cue, “Resume at section three.” He leaves Stream before answering when to return.

**At six.** He opens River on the train. Offer **Continue planning** without showing private work details on the lock screen. Once he opens the draft, River asks “Would you have forty minutes tomorrow to pick up where you stopped?”

> **Daniel** “The draft is paused. The launch review takes priority. I only have twenty minutes tomorrow.”
>
> **River** “Would you use those twenty minutes to outline the review?”
>
> **Daniel** “Yes. Keep Thursday as it is.”

Show the revision before saving. The original draft remains paused with the section cue. The twenty-minute outline has a separate target. Thursday's agreed session is unchanged. No request for the employer's underlying document.

**Acceptance check.** Simulate an offline relaunch, a delayed answer about Tuesday and an excluded task. Resume from the last saved decision. Ignore the obsolete response. Excluded material must be absent from requests, reasons, summaries and notifications. If a requested action would send restricted text, offer local-only handling where available or explain the limit before transmission.

## Prototype debrief

Ask each person to explain in their own words what River saved, what it will bring back, what they agreed to do and what remains unresolved. Ask them to change one decision and leave halfway through another. Watch whether they can resume unaided. A person who chooses silence or a single step has succeeded when River honours that choice.

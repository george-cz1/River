# River’s first visit

**Research and prototype · 15 December 2026 · iOS design proposal**

[Try the revised first visit](onboarding.html) · [Customer profiles](01-customer.md) · [Journey](02-journey.md)

**Lead with a small experience of being able to forget.** Someone opening River between meetings may have twenty seconds and no words. Let them borrow a thought, make a choice about when it should come back and experience the result. Ask for personal details once they can see why sharing them would help.

The prototype is an offline, scripted walkthrough for interviews. Reloading clears the session. No accounts, network requests, purchases, device permissions, AI calls or real alerts. The sample price of ₹299 per month is a placeholder. This is separate from the installed app.

## Native first visit

The iPhone tour follows the [voice guide](08-brand-voice.md). It opens on a new, empty installation and can be replayed from Settings → How River works. The first screen introduces River as a thought companion throughout the day and points to recurring thoughts people can notice over time. The initial tour has one forward action per page and Back after the first page. Only the Settings replay has Close. The separate Get to know me conversation remains optional. The replay ends before purchase and profile setup. Real billing remains the existing one-time Pro purchase. The trial is only in the browser preview. No sample enters the capture queue, memory, Journal, Flow or notification centre.

The native example follows one proposal. A deadline goes to Flow. Thoughts distinguishes a worry about length, a decision to cut the intro and an idea to tell a customer story. The idea connects to an older example about Mira’s reaction to a customer story. Only the deadline leads to a reminder suggestion. The result shows “Suggested reminder” for Thursday at 9 am, a day before Friday’s deadline. The next screen explains automatic reminders and when River asks. Continue opens the real iOS notification prompt only if permission is undecided, the feature is enabled and this is the initial tour. Either choice goes directly to the planning example. There is no separate alert preview. The walkthrough never schedules a real reminder. Returning to the permission screen with alerts off points to iPhone Settings. Replay never requests permission. A simple promise such as “I promised Mira the proposal by Friday” can qualify for automatic scheduling with permission. The mixed example above requires confirmation in real use.

The planning screen uses the earlier decision and customer story idea to show one possible plan for Mira’s proposal. Tuesday at 10 am is for cutting the intro (15 minutes), Wednesday at 2 pm for adding the story (30 minutes) and Thursday at 9 am for reviewing and sending (15 minutes). Friday stays free. These illustrative steps are scripted. [WeekScheduleChecks](../../Checks/WeekScheduleChecks.swift) verifies the planner can place them in those slots given matching availability and dependencies. The example does not read a calendar, run inference, save a plan or convert user ideas into commitments.

## What the research changes

| Evidence | Decision for River | Limit |
| --- | --- | --- |
| [Adapty’s 2026 onboarding report](https://adapty.io/state-of-onboarding/) covers App Store experiences built with Adapty from November 2025 through October 2026. On the opening screen, 10.2% of sessions ended. Productivity flows had a median of four screens. Across categories, one to five screens had higher completion than 21 or more, yet the longest flows earned more gross revenue per opening. | Give the first tap a purpose. Count time and decisions until the user understands the result. | The apps differ in category, pricing, traffic and audience. Four screens is a reference point, not a design target. |
| [Apple’s onboarding guidance](https://developer.apple.com/design/human-interface-guidelines/onboarding) favours optional, interactive learning. [W3C’s cognitive accessibility guidance](https://www.w3.org/WAI/WCAG2/supplemental/objectives/o6-memory/) recommends avoiding reliance on recall. | Start with a supplied sentence or familiar situation. Keep the task visible while choosing its reminder. Keep Back available in the tour. Let people skip the later personal conversation. | These are design principles. They do not predict a conversion lift or establish a preference for everyone with ADHD. |
| [RevenueCat’s 2026 report](https://www.revenuecat.com/state-of-subscription-apps) puts roughly 22% of productivity trial starts after the first day. Across categories, median trial-to-paid conversion was 25.5% for trials up to four days and 37.4% for five to nine days. | Preserve a return route for someone who declines. Keep three days for the first test and compare seven days later if real commitments rarely come back before renewal. | Trial length is correlated with product and pricing. The figures are for trial starters, not all downloads. They cannot forecast River’s performance. |
| [Mimo’s growth lead](https://www.revenuecat.com/blog/growth/optimize-funnel-metrics-mimo) reports that explaining trial timing more clearly more than doubled opt-ins and improved trial-to-purchase conversion by 50%. [Filip Němeček’s independent account](https://nemecek.be/blog/205/my-experience-with-the-blinkist-trial-big-boost) reports starts rising from under 2% to above 4%, trial conversion falling from about 31% to 22%, and roughly 40% more new subscriptions. | Give trial dates and billing equal prominence to the action. Follow every first-open cohort through payment and renewal. | These are self-reported product results with different implementations. Neither provides a transferable expected lift for River. |
| [Apple’s subscription guidance](https://developer.apple.com/app-store/subscriptions/) calls for clear offer terms, full localized renewal pricing and a route for current subscribers. | Restore before asking for profile information. Show eligibility, actual charge, billing period, renewal, cancellation, privacy and terms. | The prototype simulates outcomes. Production must use verified StoreKit data and a real management route. |

## Earlier browser prototype

The revised [first visit](onboarding.html) replaces both earlier paths. Having two buttons throughout made every step feel like a choice. The new demo has one forward action per screen. Back remains available, and subscribers can restore access. The desktop navigation is for reviewing the design.

| Moment | What the person sees | Forward action |
| --- | --- | --- |
| Welcome | The waveform and the promise to organise, connect and remember. | Show me how |
| Monday | One spoken-style thought mixes a Friday promise, an errand and a podcast idea. | Sort this thought |
| Result | Two tasks in Flow. One idea in Journal, plus an older podcast thought. The proposal gets a suggested preparation time. | Try a Thursday 9 am reminder |
| Thursday | A private notification and the original task, still due Friday. | Plan my day |
| Planning | One question uses the proposal deadline to help the person start. | See trial details |
| Offer | Explain the paid service, trial length, price, renewal and cancellation. | Start my 3-day free trial |
| Stream | Optional name, then a cue about the last conversation. Typing replaces the alternate cue action with Save. | Open Stream |

### What we can demonstrate honestly

- [Classification](../../River/Services/PlanningPromptBuilder.swift) separates commitments and ideas. The example is hand-written. The model can phrase or classify real input differently.
- [Journal](../../River/Views/Journal/JournalStreamView.swift) retrieves related entries using shared keywords. Both entries contain “podcast”. The older thought belongs to the fictional user. This is not an automatic project or a permanent semantic grouping.
- [Reminder checks](../../Checks/ReminderSuggestionChecks.swift) cover a Thursday 9 am preparation suggestion for “by Friday” captured on Monday. The user tries a simulated reminder. Real [reminders](../../River/Services/TaskReminders.swift) require approval and a verified local schedule. Never assume consent from continuing onboarding.
- [Planning](../../River/Services/PlanningRitualService.swift) can use open tasks and recent notes. The exact follow-up is illustrative. The example compresses Journal, Flow and Stream into a single walkthrough.
- Production still needs verified eligibility, a paid-only offer where appropriate, renewal and privacy details, restore and cancellation paths. Provide an exit and keep paid requests gated. This preview neither checks entitlements nor collects payment.

## How to decide

**First, observe.** Recruit six to eight people spanning missed promises, household logistics, creative ideas and difficulty starting. Ask them to imagine they just left a call and have a minute before the next thing. Stay quiet. Record where they hesitate, skip or misinterpret a result. This checks comprehension, not conversion.

- After sorting, ask “What do you expect River to do next? What happens to the idea?”
- At the offer, ask “If you continue, how much would you pay and when? How would you stop it?”
- After a real first capture in the future native build, ask “Is there anything here you’d still keep in your head?” Check again after the first reminder.
- Ask how the older idea appeared and who chose the reminder. Treat any belief that the sample created a real alert or charge as a design fault. Fix comprehension problems before testing prices.

**Then measure in the native app.** If testing a shorter version later, randomly assign eligible new installations once and keep assignment stable. Exclude test builds, known existing subscribers and restores from acquisition analysis. Keep everyone assigned, including early exits. Compare like-for-like channels and storefronts. Choose the minimum useful difference and sample size from a pilot baseline before starting. Wait for cohorts to mature. Report uncertainty if traffic is insufficient.

| Decision | Measure |
| --- | --- |
| Did the opening earn paid use? | First successful subscription charge within 35 days divided by all assigned eligible first opens. Report refunds separately. |
| Where did people struggle? | Demo start and completion, time to first correct explanation in interviews, offer views, starts per eligible view, trial-to-paid and early cancellations. |
| Did it help? | First real sorted capture, first meaningful return and optional relief feedback. Separate people with no reminder opportunity. Track unwanted alerts, missed alerts and corrections. |
| Can River afford it? | Day 60 net proceeds after fees and refunds less AI, transcription and variable infrastructure costs per assigned first open, including spend on non-converters. Track first renewal by plan. |

Log only consented step identifiers, variant, coarse timing, entitlement outcomes and aggregate costs. Exclude names, roles, transcripts, task titles and reminder details. Require zero paid requests before verified activation, including canceled purchases and retries. Keep the trial length fixed while testing the opening. Test three versus seven days separately using the same price and onboarding.

**Native testing prerequisite.** Use a separate Debug identity, local store, preferences, capture queue, notification namespace and credentials with sync disabled. Confirm that existing tasks, memory, widgets, queued audio and alerts cannot cross over. Restarting this HTML prototype does not reset the iPhone.

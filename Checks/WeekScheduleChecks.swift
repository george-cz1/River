// swiftc River/Models/{DailyRhythm,FocusTask,ReminderSuggestion}.swift River/Shared/{TimerState,TimerPhase,Constants}.swift River/Services/{WeekSchedule,ScheduleLearning}.swift Checks/WeekScheduleChecks.swift -o /tmp/week && /tmp/week
import Foundation
import SwiftData

enum ThoughtType: String { case task, reminder, idea, worry, reflection, gratitude, venting, decision }
struct ProposedTask { var title: String; var estimatedMinutes: Int; var category: ThoughtType; var rationale: String; var isMultiStep: Bool; var timingPhrase: String? }

@main struct ScheduleChecks {
    @MainActor static func main() {
        let zone = "Asia/Kolkata"
        let tz = TimeZone(identifier: zone)!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 8))!
        func parse(_ text: String) -> ScheduleWindow? { ScheduleWindow.parse(text, at: now, zone: zone) }
        let hours = parse("I’m free from 9 am to noon on weekdays.")!
        let busy = parse("I am busy from 10:00 to 11:00 today")!
        precondition(hours.start == 540 && hours.end == 720 && busy.busy && busy.date == "2026-12-15")
        precondition(parse("I am free from 9 to 12 today") == nil)
        precondition(parse("I am free from 9 am to noon today and call Sam") == nil)
        func task(_ title: String, _ minutes: Int, _ phrase: String? = nil) -> FocusTask {
            let t = FocusTask(title: title)
            t.estimatedMinutes = minutes
            t.timingPhrase = phrase
            t.capturedAt = now
            t.captureTimeZone = zone
            return t
        }
        func invite(_ list: [FocusTask], _ alerts: Set<UUID> = []) -> FlowSchedule.Invitation? {
            FlowSchedule.invitation(tasks: list, schedule: nil, alerts: alerts, now: now, zone: tz)
        }
        let soonDue = task("Send report", 20, "by today at 10 am")
        precondition(invite([soonDue]) == nil)
        soonDue.capturedAt = now.addingTimeInterval(-3600)
        precondition(invite([soonDue])?.time == now.addingTimeInterval(7200))
        precondition(invite([soonDue], [soonDue.id]) == nil && invite([soonDue,soonDue]) == nil)
        let tie = task("File invoice", 20, "by today at 10 am")
        tie.capturedAt = soonDue.capturedAt
        precondition(invite([soonDue,tie]) == nil)
        tie.timingPhrase = "today at 10 am"
        precondition(invite([tie]) == nil)
        tie.timingPhrase = "by today"
        precondition(invite([tie]) == nil)
        soonDue.excludedFromPlanning = true
        precondition(invite([soonDue]) == nil)
        soonDue.excludedFromPlanning = false
        precondition(FlowSchedule.invitation(tasks: [soonDue], schedule: nil, alerts: [], now: now, zone: .gmt) == nil)
        soonDue.waitingFor = "Pat"
        precondition(invite([soonDue]) == nil)
        soonDue.waitingFor = nil
        soonDue.isCompleted = true
        precondition(invite([soonDue]) == nil)
        var timer = TimerState(taskTitle: "Timer", workDuration: 1500)
        timer.startWorkPhase()
        timer.phaseEndDate = Date().addingTimeInterval(1200)
        timer.pause()
        let activeSeconds = timer.measuredWorkSeconds
        precondition((300...302).contains(activeSeconds))
        timer.skipToNextPhase()
        precondition(timer.timerPhase.isBreak && timer.measuredWorkSeconds == activeSeconds)
        timer.skipToNextPhase()
        timer.phaseEndDate = Date().addingTimeInterval(-90)
        timer.completeCurrentPhase()
        precondition(timer.measuredWorkSeconds == activeSeconds + 1500)
        let timerData = try! JSONEncoder().encode(timer)
        let recovered = try! JSONDecoder().decode(TimerState.self, from: timerData)
        precondition(recovered.measuredWorkSeconds == timer.measuredWorkSeconds)

        var pace = ScheduleLearning()
        let future = task("New creative work", 30)
        future.originalModelMinutes = 30
        future.aiCategory = "creative"
        let localMorning = Calendar.current.startOfDay(for: now).addingTimeInterval(10 * 3600)
        for day in 1...5 {
            let end = localMorning.addingTimeInterval(Double(-day * 86400))
            for category in ["creative", "admin"] {
                let old = task("Hidden private text", 30)
                old.originalModelMinutes = 30
                old.aiCategory = category
                let seconds = category == "creative" ? 3600 : 1800
                pace.record(id: old.id, start: end.addingTimeInterval(-Double(seconds)), end: end, seconds: seconds)
                precondition(pace.completedCount == (day - 1) * 2 + (category == "creative" ? 0 : 1))
                old.isCompleted = true
                pace.confirm(old, at: end)
                pace.confirm(old, at: end)
            }
            if day < 5 {
                precondition(pace.minutes(for: future) == 30 && pace.dailyMinutes(before: now) == nil)
            }
        }
        precondition(pace.completedCount == 10 && pace.minutes(for: future) == 45)
        precondition(pace.dailyMinutes(before: now) == 90)
        let history = try! JSONEncoder().encode(pace)
        precondition(!String(decoding: history, as: UTF8.self).contains("Hidden private text"))
        precondition(ScheduleLearning.read(history, now: now.addingTimeInterval(61*86400)).completedCount == 0)
        let manualTime = task("My own estimate", 30)
        manualTime.aiCategory = "creative"
        precondition(pace.minutes(for: manualTime) == 30)
        let smallTasks = [future, manualTime, task("Another", 30)]
        let personal = WeekSchedule.draft(tasks: smallTasks, windows: [hours], priority: smallTasks.map(\.id), now: now, zone: tz, learning: pace)
        precondition(personal.blocks.count == 3 && personal.blocks[0].adjusted)
        precondition(personal.blocks[0].end.timeIntervalSince(personal.blocks[0].start) == 2700)
        precondition(!cal.isDate(personal.blocks[2].start, inSameDayAs: now))
        precondition(future.estimatedMinutes == 30)
        let savedHours = try! JSONEncoder().encode([hours])
        let learnedPlan = FlowSchedule(draft: personal, tasks: smallTasks, hours: savedHours, now: now, zone: tz)!
        let delayed = learnedPlan.replanned(tasks: smallTasks, hours: savedHours, routines: [], now: personal.blocks[0].end, zone: tz)!
        let laterBlocks = delayed.remaining(tasks: smallTasks, now: personal.blocks[0].end).blocks
        let movedLearned = laterBlocks.first { $0.id == future.id }!
        precondition(movedLearned.end.timeIntervalSince(movedLearned.start) == 2700)
        // The onboarding example uses a fictional week with three available stretches.
        let proposal = task("Mira’s proposal", 0, "by Friday")
        let intro = task("Cut the intro", 15)
        let story = task("Add the customer story", 30)
        let send = task("Review and send to Mira", 15)
        for item in [proposal, intro, story, send] { item.projectID = proposal.id }
        story.prerequisiteIDs = [intro.id]
        send.prerequisiteIDs = [story.id]
        let slots = [(3, 10, 15), (4, 14, 30), (5, 9, 15)]
        let availability = slots.map { day, hour, length in
            ScheduleWindow(days: [day], date: nil, start: hour * 60, end: hour * 60 + length, busy: false)
        }
        let example = WeekSchedule.draft(tasks: [proposal, intro, story, send], windows: availability, now: now, zone: tz)
        precondition(example.gaps.isEmpty && example.blocks.map(\.id) == [intro.id, story.id, send.id])
        for (block, slot) in zip(example.blocks, slots) {
            precondition(cal.component(.weekday, from: block.start) == slot.0)
            precondition(cal.component(.hour, from: block.start) == slot.1 && cal.component(.minute, from: block.start) == 0)
            precondition(block.end.timeIntervalSince(block.start) == Double(slot.2 * 60))
        }
        let goal = task("Launch", 0, "within two weeks")
        let test = task("Test", 30, "for at least a week")
        let copy = task("Write listing", 60)
        let submit = task("Submit", 20)
        let review = task("Review", 10)
        review.waitingFor = "Apple"
        submit.prerequisiteIDs = [test.id,copy.id]
        let tasks = [goal,test,copy,submit,review]
        for t in tasks { t.projectID = goal.id }
        func plan() -> WeekSchedule {
            WeekSchedule.draft(tasks: tasks, windows: [hours,hours,busy], now: now, zone: tz)
        }
        precondition(plan().blocks.map(\.id) == [copy.id] && plan().gaps.count == 3)
        test.isCompleted = true
        let result = plan()
        precondition(result.blocks.map(\.id) == [copy.id,submit.id])
        precondition(result.blocks.last!.start == now.addingTimeInterval(10800))
        precondition(!submit.isCompleted && submit.prerequisiteIDs.count == 2)
        let ranges = try! JSONEncoder().encode([hours,busy])
        let accepted = FlowSchedule(draft: result, tasks: tasks, hours: ranges, now: now, zone: tz)!
        func scheduled(_ offset: Double) -> FlowSchedule.Invitation? {
            FlowSchedule.invitation(tasks: tasks, schedule: accepted, alerts: [],
                now: result.blocks[0].start.addingTimeInterval(offset), zone: tz)
        }
        precondition(scheduled(-601) == nil && scheduled(-600)?.id == copy.id)
        precondition(scheduled(0)?.deadline == false && scheduled(900) == nil)
        let oldTitle = copy.title
        copy.title = "Updated brief"
        precondition(scheduled(0) == nil)
        copy.title = oldTitle
        let saved = try! JSONEncoder().encode(accepted)
        precondition(!String(decoding: saved, as: UTF8.self).contains(copy.title))
        precondition(FlowSchedule.read(saved, hours: Data(), now: now, zone: tz) == nil)
        precondition(FlowSchedule.read(saved, hours: ranges, now: now, zone: .gmt) == nil)
        precondition(FlowSchedule.read(saved, hours: ranges, now: now.addingTimeInterval(14*86400), zone: tz) == nil)
        let restored = FlowSchedule.read(saved, hours: ranges, now: now, zone: tz)!
        let first = result.blocks[0]
        precondition(restored.remaining(tasks: tasks, now: now).nextReady?.start == first.start)
        precondition(restored.remaining(tasks: tasks, now: first.start).nextReady?.id == copy.id)
        precondition(restored.remaining(tasks: tasks, now: first.end).nextReady == nil)
        let late = first.end
        func adjust(_ plan: FlowSchedule, at date: Date, focusing: Bool = false) -> FlowSchedule? {
            plan.replanned(tasks: tasks, hours: ranges, routines: [], now: date, zone: tz, focusing: focusing)
        }
        precondition(adjust(restored, at: first.start) == nil)
        precondition(adjust(restored, at: late, focusing: true) == nil)
        let inside = first.start.addingTimeInterval(5 * 60)
        precondition(restored.replanned(tasks: tasks, hours: ranges, routines: [], now: inside,
                                       zone: tz, focusEnded: true, previousFocus: copy.title) == nil)
        let overrun = restored.replanned(tasks: tasks, hours: ranges, routines: [], now: inside,
                                         zone: tz, focusEnded: true, previousFocus: "Earlier session")!
        precondition(overrun.remaining(tasks: tasks, now: inside).nextReady!.start >= inside.addingTimeInterval(600))
        var manual = restored
        manual.automatic = false
        precondition(adjust(manual, at: late) == nil)
        manual.automatic = nil
        precondition(adjust(manual, at: late) == nil)
        let moved = adjust(restored, at: late)!
        let revised = moved.remaining(tasks: tasks, now: late)
        precondition(revised.blocks.map(\.id) == [copy.id,submit.id])
        precondition(revised.blocks[0].start == late.addingTimeInterval(3600))
        precondition(revised.blocks[0].movedFrom == first.start)
        precondition(revised.blocks[1].conditional && !cal.isDate(revised.blocks[1].start, inSameDayAs: late))
        precondition(adjust(moved, at: late) == nil)
        let serialized = try! JSONEncoder().encode(moved)
        let resumed = FlowSchedule.read(serialized, hours: ranges, now: late, zone: tz)!
        precondition(resumed.remaining(tasks: tasks, now: late).nextReady?.start == revised.blocks[0].start)
        precondition(!copy.isCompleted && !submit.isCompleted)
        copy.isCompleted = true
        precondition(adjust(restored, at: late) == nil)
        precondition(restored.remaining(tasks: tasks, now: first.start).nextReady?.start == result.blocks[1].start)
        precondition(restored.remaining(tasks: tasks, now: result.blocks[1].end).nextReady == nil)
        copy.isCompleted = false
        copy.estimatedMinutes += 1
        precondition(restored.remaining(tasks: tasks, now: now).nextReady == nil)
        copy.estimatedMinutes -= 1
        copy.excludedFromPlanning = true
        precondition(restored.remaining(tasks: tasks, now: now).nextReady == nil)
        copy.excludedFromPlanning = false
        let long = task("Layout", 120)
        precondition(WeekSchedule.draft(tasks: [long], windows: [], now: now, zone: tz).blocks.isEmpty)
        let limited = WeekSchedule.draft(tasks: [long], windows: [hours], routines: ["I go to the gym at 10 am on weekdays"], now: now, zone: tz)
        precondition(limited.needsRoutineEnd && limited.blocks.isEmpty)
        let gym = "I go to the gym at 10 am on weekdays"
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
        let exception = WeekSchedule.draft(tasks: [long, task("More layout", 120)], windows: [hours],
            routines: [gym], now: now, zone: tz, suspendedUntil: [DailyRhythm.normalized(gym): tomorrow])
        precondition(exception.blocks.count == 1 && exception.blocks[0].start < tomorrow && exception.needsRoutineEnd)
        let during = WeekSchedule.draft(tasks: [copy], windows: [hours],
                                        routines: ["I go to the gym at 10 am on weekdays"],
                                        now: now.addingTimeInterval(9000), zone: tz)
        precondition(during.blocks.first.map { !cal.isDate($0.start, inSameDayAs: now) } == true)
        let excluded = task("Private", 20)
        excluded.excludedFromPlanning = true
        let blocked = task("Next", 10)
        blocked.prerequisiteIDs = [excluded.id]
        let unclear = task("Later", 10, "tomorrow morning")
        let urgent = task("Urgent", 30, "by today at 9 am")
        let uncertain = WeekSchedule.draft(tasks: [excluded, blocked, unclear, urgent], windows: [hours], now: now, zone: tz)
        precondition(uncertain.blocks.isEmpty && uncertain.gaps.count == 3)
        let due = task("Due", 120, "by Friday")
        let fixed = task("Call", 30, "tomorrow at 10 am")
        let draft = WeekSchedule.draft(tasks: [long,due,fixed], windows: [hours], now: now, zone: tz)
        precondition(draft.blocks.map(\.id) == [due.id,fixed.id,long.id])
        precondition(cal.component(.hour, from: draft.blocks[1].start) == 10)
        let fixedPlan = FlowSchedule(draft: draft, tasks: [long,due,fixed], hours: ranges, now: now, zone: tz)!
        let lateDate = draft.blocks[0].end
        let refreshed = fixedPlan.replanned(tasks: [long,due,fixed], hours: ranges, routines: [], now: lateDate, zone: tz)!
        let kept = refreshed.remaining(tasks: [long,due,fixed], now: lateDate)
        precondition(kept.blocks.first { $0.id == fixed.id }?.start == draft.blocks[1].start)
        precondition(kept.blocks.first { $0.id == long.id }?.start == draft.blocks[2].start)
        precondition(kept.blocks.first { $0.id == due.id }?.start ?? .distantPast > draft.blocks[2].end)
        let appointment = task("Meet", 20, "today at 9 am")
        let appointmentDraft = WeekSchedule.draft(tasks: [appointment], windows: [hours], now: now, zone: tz)
        let booked = FlowSchedule(draft: appointmentDraft, tasks: [appointment], hours: ranges, now: now, zone: tz)!
        precondition(booked.replanned(tasks: [appointment], hours: ranges, routines: [], now: late, zone: tz) == nil)
        let deadline = task("File", 60, "by today at 10 am")
        let day = WeekSchedule.draft(tasks: [deadline], windows: [hours], now: now, zone: tz)
        let acceptedDay = FlowSchedule(draft: day, tasks: [deadline], hours: ranges, now: now, zone: tz)!
        let missed = acceptedDay.replanned(tasks: [deadline], hours: ranges, routines: [], now: late, zone: tz)!
        precondition(missed.remaining(tasks: [deadline], now: late).blocks.isEmpty)
        precondition(missed.remaining(tasks: [deadline], now: late).gaps.count == 1)
        precondition(missed.replanned(tasks: [deadline], hours: ranges, routines: [], now: late, zone: tz) == nil)
        let batch = (0..<40).map { task(String($0), 50) }
        let full = WeekSchedule.draft(tasks: batch, windows: [hours,hours], now: now, zone: tz)
        precondition(full.blocks.count == 30 && full.gaps.count == 10)
        for (a,b) in zip(full.blocks,full.blocks.dropFirst()) { precondition(b.start.timeIntervalSince(a.end) >= 600) }
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        for (month,day,hour) in [(3,8,2),(11,1,1)] {
            let date = cal.date(from: DateComponents(year: 2026, month: month, day: day))!
            let window = ScheduleWindow(days: [], date: ScheduleWindow.dayKey(date,cal), start: hour*60+30, end: 240, busy: false)
            let dst = WeekSchedule.draft(tasks: [copy], windows: [window], now: date, zone: cal.timeZone)
            precondition(dst.skippedClockChange && dst.blocks.isEmpty)
        }
        let current = DraftWeek(result, now: now, selection: nil, zone: tz)
        precondition(current.minutes(on: current.today) == 80)
        precondition(current.blocks(on: current.today).map(\.id) == [copy.id,submit.id])
        for (month, day) in [(3, 7), (11, 1), (12, 28), (12, 31)] {
            let date = cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: 17))!
            var week = DraftWeek(WeekSchedule(), now: date, selection: nil, zone: cal.timeZone)
            precondition(week.today == week.selected && week.adjacent(forward: false) == nil)
            var visited = Set<Date>()
            repeat {
                precondition(cal.component(.weekday, from: week.days[0]) == 2)
                precondition(cal.component(.weekday, from: week.days[6]) == 1)
                precondition(week.days.contains(week.selected) && week.range.contains(week.selected))
                for d in week.days where week.range.contains(d) {
                    precondition(cal.component(.hour, from: d) == 0 && visited.insert(d).inserted)
                }
                guard let next = week.adjacent(forward: true) else { break }
                week = DraftWeek(WeekSchedule(), now: date, selection: next, zone: cal.timeZone)
                precondition(week.adjacent(forward: false) != nil)
            } while true
            precondition(visited.count == 14)
            let reset = DraftWeek(WeekSchedule(), now: week.range.upperBound, selection: week.selected, zone: cal.timeZone)
            precondition(reset.selected == reset.today)
        }
        print("Week schedule checks passed")
    }
}

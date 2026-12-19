// swiftc -swift-version 6 River/Models/ProjectUpgrade.swift Checks/ProjectUpgradeChecks.swift -o /tmp/river-upgrade && /tmp/river-upgrade
import Foundation

@main struct ProjectUpgradeChecks {
    static func task(_ title: String, goal: UUID? = nil, own: Bool = false) -> ProjectUpgradeTask {
        let id = UUID()
        return ProjectUpgradeTask(id: id, projectID: own ? id : goal, title: title)
    }

    static func main() {
        let dinner = task("Host dinner", own: true)
        let menu = task("Plan the dinner", goal: dinner.id)
        let cook = task("Cook", goal: dinner.id)
        let app = task("Build River", own: true)
        let onboarding = task("Improve onboarding", goal: app.id)
        let sameTitle = task("Host dinner", own: true)
        let sameStep = task("Plan the dinner", goal: sameTitle.id)
        let lone = task("Buy coffee")
        let emptyGoal = task("Learn piano", own: true)
        let orphan = ProjectUpgradeTask(id: UUID(), projectID: UUID(), title: "Lost step")
        let all = [dinner, menu, cook, app, onboarding, sameTitle, sameStep, lone, emptyGoal, orphan]

        let plan = ProjectUpgrade.plan(tasks: all)
        precondition(plan.count == 3, "goals with steps only")
        let named = plan.map(\.name)
        precondition(named == ["Build River", "Host dinner", "Host dinner"], "stable order")
        precondition(Set(plan.map(\.id)).count == 3, "two goals with one title are never merged")
        let members = Set(plan.flatMap(\.memberIDs))
        precondition(!members.contains(lone.id) && !members.contains(emptyGoal.id) && !members.contains(orphan.id),
                     "ordinary tasks, empty goals and orphan steps are left alone")
        let dinnerPlan = plan.first { $0.goalID == dinner.id }!
        precondition(Set(dinnerPlan.memberIDs) == [dinner.id, menu.id, cook.id] && dinnerPlan.memberIDs.first == dinner.id,
                     "goal first, own steps only")

        precondition(ProjectUpgrade.plan(tasks: all.reversed()) == plan, "order of the saved tasks does not matter")
        precondition(ProjectUpgrade.plan(tasks: all, existing: Set(plan.map(\.id))).isEmpty, "second run adds nothing")
        let partial = ProjectUpgrade.plan(tasks: all, existing: [plan[0].id])
        precondition(partial.count == 2 && !partial.contains { $0.id == plan[0].id }, "only the missing projects are added")
        precondition(plan.allSatisfy { $0.id != $0.goalID }, "a project never reuses its goal's id")
        precondition(ProjectUpgrade.projectID(forGoal: dinner.id) == ProjectUpgrade.projectID(forGoal: dinner.id), "id is repeatable")
        print("Project upgrade checks passed: goals with steps, no merging, orphans left alone, repeatable, safe to rerun")
    }
}

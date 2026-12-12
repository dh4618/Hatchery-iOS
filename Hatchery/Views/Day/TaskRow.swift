import SwiftUI
import HatcheryStore

/// One task on the day page: the box, the name, what it belongs to and when, and a menu.
struct TaskRow: View {
    let task: TaskInstance
    let date: DateKey
    /// Inside a goal's section the heading already names the goal.
    var hideGoal = false
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var boxFrame: CGRect = .zero

    var body: some View {
        let done = world.log.isDone(date, task.id)
        VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 12) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    CheckCircle(done: done)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { boxFrame = $0 }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(task.name)
                            .font(palette.ui(15, weight: .medium))
                            .strikethrough(done, color: palette.muted)
                            .foregroundStyle(done ? palette.muted : palette.ink)
                            .multilineTextAlignment(.leading)
                        meta
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(done ? .isSelected : [])

            Menu {
                // A carried task is edited where it is stored, not on the day it is shown.
                Button(lang.t("common.edit")) { model.openEdit(task, date: task.carriedFrom ?? date) }
                if task.isRecurring {
                    Button(lang.t("task.skipToday")) { model.skip(task.id, on: date) }
                    Button(lang.t("task.stopRepeating"), role: .destructive) { model.stopRepeating(task.id, on: date) }
                } else {
                    if !world.log.isDone(date, task.id) {
                        // The plan sheet: another day, or no day at all.
                        Button(lang.t("plan.move")) { model.planning = waiting }
                        MissionMenu(current: world.goal(task.goalId).flatMap { $0.isMission ? $0.id : nil }) {
                            model.setMission(task.id, missionId: $0)
                        }
                    }
                    Button(lang.t("common.delete"), role: .destructive) { model.deleteTask(task.id) }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .rotationEffect(.degrees(90))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.muted)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 4)
        .hairline()
        if let from = task.carriedFrom, !world.log.isDone(date, task.id), Missions.needsNudge(carriedFrom: from, on: date) {
            nudge
        }
        }
    }

    /// A keep-until-complete task carried for a week: move it somewhere it can wait.
    private var nudge: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(lang.t("nudge.text")).font(palette.ui(12)).foregroundStyle(palette.muted)
            HStack(spacing: 8) {
                Button(lang.t("someday.title")) { model.moveToList(task.id, missionId: nil) }
                    .buttonStyle(QuietButtonStyle(accentText: true))
                let missions = world.missions.filter { !$0.isAchieved }
                if !missions.isEmpty {
                    Menu {
                        ForEach(missions, id: \.id) { mission in
                            Button(mission.name) { model.moveToList(task.id, missionId: mission.id) }
                        }
                    } label: {
                        Text(lang.t("nudge.mission"))
                    }
                    .buttonStyle(QuietButtonStyle(accentText: true))
                }
            }
        }
        .padding(.leading, 38)
        .padding(.bottom, 10)
    }

    /// This task as the plan sheet takes it, stored where it is kept: a carried task on the
    /// day it was first put.
    private var waiting: Waiting {
        let mission = world.goal(task.goalId).flatMap { $0.isMission ? $0.id : nil }
        return Waiting(id: task.id, name: task.name, goalId: task.goalId, missionId: mission,
                       deadline: world.deadline(task.deadline, goalId: task.goalId),
                       addedOn: task.addedOn, missedOn: nil, storedOn: task.carriedFrom ?? date)
    }

    private func toggle() {
        // The star flies from the box whichever half of the row you tapped.
        model.toggle(task.id, on: date, from: boxFrame == .zero ? nil : boxFrame)
    }

    @ViewBuilder
    private var meta: some View {
        // The row names its category when the section doesn't, and always its mission.
        let goal = world.category(of: task.goalId)
        let mission = world.goal(task.goalId).flatMap { $0.isMission ? $0 : nil }
        let showGoal = goal != nil && !hideGoal
        let deadline = world.deadline(task.deadline, goalId: task.goalId)
        if task.time != nil || showGoal || mission != nil || deadline != nil || task.isRecurring || task.carryOver || task.carriedFrom != nil {
            FlowLayout(spacing: 6, lineSpacing: 4) {
                if let time = task.time { TimeBadge(time: time) }
                if let mission { MissionTag(mission: mission) }
                if let deadline, !world.log.isDone(date, task.id) { DeadlineText(deadline: deadline) }
                if let goal, showGoal {
                    HStack(spacing: 4) {
                        GoalMark(icon: goal.icon, color: palette.goal(world.colorSlot(goal)), size: 11, dot: 6)
                        Text(goal.name).font(palette.ui(11)).foregroundStyle(palette.muted)
                    }
                }
                if task.isRecurring { metaIcon("repeat") }
                if task.carryOver { metaIcon("arrow.turn.down.right") }
                if let from = task.carriedFrom {
                    Text(lang.t("task.carriedFrom", ["date": lang.shortDate(from)]))
                        .font(palette.ui(11))
                        .foregroundStyle(palette.muted)
                }
            }
        }
    }

    private func metaIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.muted)
    }
}

/// The round tick box.
struct CheckCircle: View {
    let done: Bool
    var size: CGFloat = 22
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            Circle()
                .fill(done ? palette.accent : palette.surface)
            Circle()
                .stroke(done ? palette.accent : palette.muted, lineWidth: 1.5)
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.55, weight: .heavy))
                    .foregroundStyle(palette.surface)
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(done ? 1 : 0.98)
        .animation(.spring(response: 0.3, dampingFraction: 0.5), value: done)
    }
}

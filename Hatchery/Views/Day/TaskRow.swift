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
    }

    private func toggle() {
        // The star flies from the box whichever half of the row you tapped.
        model.toggle(task.id, on: date, from: boxFrame == .zero ? nil : boxFrame)
    }

    @ViewBuilder
    private var meta: some View {
        let goal = world.goal(task.goalId)
        let showGoal = goal != nil && !hideGoal
        if task.time != nil || showGoal || task.isRecurring || task.carryOver || task.carriedFrom != nil {
            FlowLayout(spacing: 6, lineSpacing: 4) {
                if let time = task.time { TimeBadge(time: time) }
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

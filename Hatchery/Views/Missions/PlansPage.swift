import SwiftUI
import HatcheryStore

// The Plans tab's list: categories, each holding its missions, repeats and ready-to-add tasks;
// missions with no category on their own; the category form; and a category made from inside
// another form. A category is only ever a category: missions sit under one, or under none.
// The Android app's Plans.kt.

/// Someday first, then each category with what is planned in it, then missions with no
/// category, then Others, then the achieved ones, folded.
struct PlansList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var showAchieved = false

    var body: some View {
        let open = world.missions.filter { !$0.isAchieved }
        let categories = world.categories.filter { !$0.isAchieved }
        let known = Set(world.categories.map(\.id))
        let loose = open.filter { $0.parentId.map { !known.contains($0) } ?? true }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(lang.t("missions.title")).font(palette.display(26, weight: .black)).foregroundStyle(palette.ink)
                Spacer()
                Menu {
                    Button { model.editingMission = MissionDraft() } label: { Label(lang.t("missions.new"), systemImage: "flag") }
                    Button { model.editingCategory = model.newCategory() } label: { Label(lang.t("plans.newCategory"), systemImage: "circle.fill") }
                } label: {
                    Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(palette.ink)
                        .frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .accessibilityLabel(lang.t("category.add"))
            }
            .padding(.bottom, 10)

            if world.goals.isEmpty && world.waiting(in: nil).isEmpty && !hasOthers {
                // Nothing planned at all: the two things there are to make, each in a line.
                StartCard(title: lang.t("missions.new"), hint: lang.t("plans.missionHint"), color: palette.accent, symbol: "flag.fill") {
                    model.editingMission = MissionDraft()
                }
                StartCard(title: lang.t("plans.newCategory"), hint: lang.t("plans.categoryHint"), color: palette.goal(0), symbol: "plus") {
                    model.editingCategory = model.newCategory()
                }
            } else {
                list(open: open, categories: categories, loose: loose)
            }
        }
    }

    @ViewBuilder
    private func list(open: [Goal], categories: [Goal], loose: [Goal]) -> some View {
        // Someday shows once something waits in it.
        if !world.waiting(in: nil).isEmpty {
            NavigationLink(value: MissionRoute.someday) { SomedayCard() }.buttonStyle(.plain)
        }

        ForEach(categories, id: \.id) { category in
            CategoryCard(category: category, missions: open.filter { $0.parentId == category.id })
        }
        if !loose.isEmpty {
            SectionLabel(text: lang.t("plans.looseSection")).padding(.top, 18).padding(.bottom, 4)
            ForEach(loose, id: \.id) { missionLink($0) }
        }
        if hasOthers {
            NavigationLink(value: MissionRoute.others) { othersRow }.buttonStyle(.plain).padding(.top, 10)
        }
        Button { model.editingCategory = model.newCategory() } label: {
            Label(lang.t("plans.newCategory"), systemImage: "plus").frame(maxWidth: .infinity)
        }
        .buttonStyle(QuietButtonStyle())
        .padding(.top, 14)

        // Achieved missions, and categories achieved before missions existed.
        let achieved = world.achievedGoals
        if !achieved.isEmpty {
            Button { withAnimation { showAchieved.toggle() } } label: {
                HStack {
                    Text(lang.t("missions.achievedSection", ["n": "\(achieved.count)"]))
                        .font(palette.ui(15)).foregroundStyle(palette.muted)
                    Spacer()
                    Image(systemName: showAchieved ? "chevron.down" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
                }
                .padding(.vertical, 14)
                .contentShape(Rectangle())
                .hairline()
            }
            .buttonStyle(.plain)
            .padding(.top, 14)
            if showAchieved {
                ForEach(achieved, id: \.id) { goal in
                    if goal.isMission { missionLink(goal) } else { achievedCategory(goal) }
                }
            }
        }
    }

    /// Whether anything is planned with no category: repeats or ready-to-add tasks.
    private var hasOthers: Bool {
        world.recurring.contains { world.goal($0.goalId) == nil && ($0.endDate == nil || $0.endDate! >= world.today) }
            || world.presets.contains { world.goal($0.goalId) == nil }
    }

    private func missionLink(_ mission: Goal) -> some View {
        NavigationLink(value: MissionRoute.mission(mission.id)) { MissionCard(mission: mission) }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
    }

    private var othersRow: some View {
        HStack(spacing: 10) {
            Circle().fill(palette.muted).frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(lang.t("common.others")).font(palette.ui(15, weight: .semibold)).foregroundStyle(palette.ink)
                Text(lang.t("plans.othersHint")).font(palette.ui(12)).foregroundStyle(palette.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .hairline()
    }

    private func achievedCategory(_ goal: Goal) -> some View {
        NavigationLink(value: MissionRoute.category(goal.id)) {
            HStack(spacing: 10) {
                GoalBadge(goal: goal, faded: true)
                Text(goal.name).font(palette.ui(15)).foregroundStyle(palette.muted)
                Spacer()
                if let date = goal.achievedDate {
                    Text(lang.shortDate(date)).font(palette.mono(11)).foregroundStyle(palette.muted)
                }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .hairline()
        }
        .buttonStyle(.plain)
    }
}

/// One of the two things to make, on an empty Plans tab: big, with a line saying what it is.
private struct StartCard: View {
    let title: String
    let hint: String
    let color: Color
    let symbol: String
    let action: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(palette.onAccent)
                    .frame(width: 40, height: 40).background(color, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(palette.ui(17, weight: .semibold)).foregroundStyle(palette.ink)
                    Text(hint).font(palette.ui(13)).foregroundStyle(palette.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(palette.bg, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, 12)
    }
}

/// Someday's card at the top of Plans: how many wait, and the oldest.
struct SomedayCard: View {
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let items = world.waiting(in: nil)
        let oldest = items.compactMap { Missions.waited(since: $0.addedOn, today: world.today) }.max()
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "moon").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.muted)
                    .frame(width: 28, height: 28).background(palette.bg, in: Circle())
                Text(lang.t("someday.title")).font(palette.ui(16, weight: .semibold)).foregroundStyle(palette.ink)
                Spacer()
                Text("\(items.count)").font(palette.ui(13, weight: .medium)).foregroundStyle(palette.muted)
            }
            Text(lang.t("someday.hint")).font(palette.ui(13)).foregroundStyle(palette.muted)
            if let oldest {
                Badge(text: lang.t("someday.oldest", ["n": "\(max(1, oldest / 7))"]), hot: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
        .padding(.bottom, 6)
    }
}

/// A category: its name, then its missions inside it, then what repeats and what is ready to
/// add, then a way to start a mission in it. Tapping the head opens its page.
struct CategoryCard: View {
    let category: Goal
    let missions: [Goal]
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let repeats = world.recurring.filter { $0.goalId == category.id && ($0.endDate == nil || $0.endDate! >= world.today) }
        let ready = world.presets.filter { $0.goalId == category.id }
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: MissionRoute.category(category.id)) {
                HStack(spacing: 10) {
                    GoalBadge(goal: category, size: 28)
                    Text(category.name).font(palette.ui(17, weight: .semibold)).foregroundStyle(palette.ink).lineLimit(2)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            VStack(spacing: 0) {
                ForEach(missions, id: \.id) { mission in
                    NavigationLink(value: MissionRoute.mission(mission.id)) { MissionCard(mission: mission) }
                        .buttonStyle(.plain)
                        .padding(.vertical, 4)
                }
            }
            .padding(.horizontal, 10)
            VStack(alignment: .leading, spacing: 3) {
                if !repeats.isEmpty {
                    Text(lang.t("plans.repeatLine", ["names": repeats.map(\.name).joined(separator: ", ")])).lineLimit(2)
                }
                if !ready.isEmpty {
                    Text(lang.t("plans.readyLine", ["names": ready.map(\.name).joined(separator: ", ")])).lineLimit(2)
                }
                if missions.isEmpty && repeats.isEmpty && ready.isEmpty { Text(lang.t("plans.nothing")) }
            }
            .font(palette.ui(13))
            .foregroundStyle(palette.muted)
            .padding(.horizontal, 14)
            .padding(.top, missions.isEmpty ? 0 : 6)
            Button { model.editingMission = MissionDraft(parentId: category.id) } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus").font(.system(size: 13, weight: .semibold))
                    Text(lang.t("plans.addMission")).font(palette.ui(14, weight: .medium))
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 8)
            .padding(.top, 4)
            .padding(.bottom, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.line, lineWidth: 1))
        .padding(.top, 10)
    }
}

// ---- the category form ----

/// A category being made or changed: its name, colour and icon.
struct CategoryDraft: Identifiable {
    let id = UUID()
    var categoryId: String?
    var name = ""
    var colorSlot = 0
    var icon: String?

    init(name: String = "", colorSlot: Int = 0) { self.name = name; self.colorSlot = colorSlot }
    init(_ goal: Goal, slot: Int) {
        categoryId = goal.id; name = goal.name; colorSlot = slot; icon = goal.icon
    }
}

/// New category, or changing one: its name, colour and icon.
struct CategoryFormSheet: View {
    @State var draft: CategoryDraft
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: lang.t("category.name"))
                        TextField(lang.t("manage.newGoalName"), text: $draft.name).focused($nameFocused).inputBox()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: lang.t("category.colour"))
                        HStack(spacing: 12) {
                            ForEach(0..<Goals.colorSlots, id: \.self) { slot in
                                let on = slot == draft.colorSlot
                                Button { draft.colorSlot = slot } label: {
                                    ZStack {
                                        Circle().fill(palette.goal(slot)).frame(width: 28, height: 28)
                                        if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(palette.onAccent) }
                                    }
                                    .frame(width: 36, height: 36)
                                    .overlay(Circle().stroke(on ? palette.ink : .clear, lineWidth: 2))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(lang.t("manage.changeColour"))
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: lang.t("category.icon"))
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                            ForEach(GoalIcons.all) { choice in
                                let on = draft.icon == choice.id
                                // The same icon again clears it, back to a plain dot.
                                Button { draft.icon = on ? nil : choice.id } label: {
                                    Image(systemName: choice.symbol)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(on ? palette.onAccent : palette.muted)
                                        .frame(maxWidth: .infinity)
                                        .aspectRatio(1, contentMode: .fit)
                                        .background(on ? palette.goal(draft.colorSlot) : palette.bg, in: RoundedRectangle(cornerRadius: 8))
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? palette.goal(draft.colorSlot) : palette.line, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(lang.t("goalIcon.\(choice.id)"))
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(palette.surface)
            .navigationTitle(draft.categoryId == nil ? lang.t("plans.newCategory") : lang.t("category.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(lang.t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(lang.t("common.save")) {
                        if let id = model.saveCategory(draft) {
                            dismiss()
                            // A new category opens on its page, ready to fill.
                            if draft.categoryId == nil {
                                model.tab = .missions
                                model.missionPath = [.category(id)]
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .toolbarBackground(palette.surface, for: .navigationBar)
        }
        .presentationBackground(palette.surface)
        .onAppear { if draft.categoryId == nil { nameFocused = true } }
    }
}

// ---- a category made from inside a form ----

/// The "+ New" pill at the end of a form's categories.
struct NewCategoryPill: View {
    @Binding var open: Bool
    @Environment(\.lang) private var lang

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                Text(lang.t("category.newPill"))
            }
        }
        .buttonStyle(PillButtonStyle(on: open))
    }
}

/// A name and Add, under a form's categories: the category is made at once, with the next
/// colour, and picked. Its colour and icon can be changed later from its page.
struct NewCategoryField: View {
    let made: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.lang) private var lang
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField(lang.t("manage.newGoalName"), text: $name)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(commit)
                .inputBox()
            Button(action: commit) {
                Label(lang.t("category.add"), systemImage: "checkmark")
            }
            .buttonStyle(QuietButtonStyle(accentText: true))
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .onAppear { focused = true }
    }

    private func commit() {
        if let id = model.addCategory(name: name) { made(id) }
    }
}

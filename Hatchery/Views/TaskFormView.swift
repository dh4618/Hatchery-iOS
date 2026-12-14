import SwiftUI
import HatcheryStore

/// The add/edit task sheet. It keeps its own copy of the form from the draft it was
/// opened with, and asks the model to save it; the rules for what saving means are
/// TaskForm's, in HatcheryCore.
struct TaskFormView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss
    @State private var form: TaskForm
    /// The calendar under When is open.
    @State private var pickingDay = false
    @State private var pickingTime = false
    @State private var addingCategory = false
    /// The Category tree is open.
    @State private var choosingCategory = false
    /// A tap on a mission task's fixed category: it shakes, and says why for a few seconds.
    @State private var lockedTaps = 0
    @State private var showingLockedNote = false
    /// Advanced settings are open.
    @State private var advanced = false
    @FocusState private var nameFocused: Bool

    init(draft: TaskDraft) {
        _form = State(initialValue: draft.form)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    field(lang.t("task.label")) {
                        TextField(lang.t("task.placeholder"), text: $form.name)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .inputBox()
                    }
                    // What every task needs is open: its name, when, and its category. The rest
                    // waits behind Advanced settings, whose row says what is set in it.
                    // A Quick add template is one-off or repeating, with no day of its own.
                    if form.presetMode && form.mode == .add { repeatsField }
                    else if !form.presetMode && !(form.mode == .edit && form.repeats) { whenField }
                    if form.repeats { scheduleField }
                    categoryField
                    if !form.presetMode && form.mode == .add && !form.repeats, let goalId = form.goalId {
                        quickAdd(goalId)
                    }
                    advancedSection
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(palette.surface)
            .navigationTitle(form.mode == .add ? lang.t("task.new") : lang.t("task.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(lang.t("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(lang.t("common.save")) {
                        if model.save(form) { dismiss() }
                    }
                    .fontWeight(.semibold)
                    .disabled(!form.canSave)
                }
            }
            .toolbarBackground(palette.surface, for: .navigationBar)
        }
        .presentationBackground(palette.surface)
        .onAppear { if form.mode == .add { nameFocused = true } }
    }

    // ---- fields ----

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: label)
            content()
        }
    }

    private var repeatsField: some View {
        field(lang.t("task.repeatsLabel")) {
            if form.mode == .add {
                Segmented(options: [
                    (value: false, label: form.presetMode ? lang.t("task.oneOff") : lang.t("task.justToday")),
                    (value: true, label: form.presetMode ? lang.t("task.repeated") : lang.t("task.repeats")),
                ], selection: $form.repeats)
            } else {
                Hint(text: form.repeats ? lang.t("task.lockedRepeating") : lang.t("task.lockedOneOff"))
            }
        }
    }

    private var scheduleField: some View {
        field(lang.t("task.repeatEvery")) {
            Segmented(options: [(value: "weekly", label: lang.t("task.freqWeekly")), (value: "monthly", label: lang.t("task.freqMonthly"))],
                      selection: $form.freq)
                .padding(.bottom, 4)
            if form.freq == "monthly" {
                Text(lang.t("task.whichDates")).font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
                LazyVGrid(columns: columns, spacing: 5) {
                    ForEach(Schedule.monthDays, id: \.self) { n in
                        chip("\(n)", on: form.monthDays.contains(n)) { form.toggle(monthDay: n) }
                    }
                }
                Hint(text: lang.t("task.monthEndHint")).padding(.top, 4)
            } else {
                HStack(spacing: 6) {
                    Button(lang.t("days.everyDay")) { form.days = Schedule.allDays }
                    Button(lang.t("days.weekdays")) { form.days = [1, 2, 3, 4, 5] }
                    Button(lang.t("days.weekends")) { form.days = [0, 6] }
                }
                .buttonStyle(QuietButtonStyle())
                // A grid, like the dates of the month: seven squares across the whole width.
                // In a plain row each square shrank to the size of its letter.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                    ForEach(Array(Schedule.weekdayOrder.enumerated()), id: \.offset) { i, weekday in
                        chip(lang.weekdayLetters[i], on: form.days.contains(weekday)) { form.toggle(weekday: weekday) }
                    }
                }
            }
            if form.mode == .edit {
                Hint(text: lang.t("task.editAffectsAll")).padding(.top, 6)
            }
        }
    }

    /// A square the width of its column, with its day or date in the middle. The square is
    /// sized by the shape, not the text: sized by its text, it shrank to the letter and cut
    /// "28" down to "…".
    private func chip(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 8)
                .fill(on ? palette.accent : palette.bg)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? palette.accent : palette.line, lineWidth: 1))
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Text(text)
                        .font(palette.ui(14, weight: .semibold))
                        .foregroundStyle(on ? palette.surface : palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var datesField: some View {
        field(lang.t("task.activeDates")) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("task.starts")).font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                    DateSegments(pickLabel: lang.t("task.setDeadline"), date: dayKey(\.startDate, blank: world.today),
                                 fallback: { [today = world.today] in today })
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("task.ends")).font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                    DateSegments(noneLabel: lang.t("task.noEnd"), pickLabel: lang.t("task.setDeadline"), date: $form.endDate,
                                 fallback: { [form, today = world.today] in form.startDate.isEmpty ? today : form.startDate })
                }
            }
            Hint(text: lang.t("task.datesHint")).padding(.top, 4)
        }
    }

    /// Any time, or a time. Once set, the second choice shows the time itself, as Pick a day
    /// shows the day; choosing it opens the wheel under it, and choosing it again closes it.
    private var timeField: some View {
        field(lang.t("task.time")) {
            Segmented(
                options: [(value: false, label: lang.t("task.anyTime")),
                          (value: true, label: form.hasTime ? form.time : lang.t("task.setTime"))],
                selection: Binding(
                    get: { form.hasTime },
                    set: { on in
                        if on && form.hasTime {
                            withAnimation { pickingTime.toggle() }
                        } else {
                            form.hasTime = on
                            withAnimation { pickingTime = on }
                        }
                    }
                )
            )
            if form.hasTime && pickingTime {
                DatePicker("", selection: timeBinding, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .transition(.opacity)
            }
        }
    }

    /// Today, another day, every so often, or Someday. A task once made stays one-off or
    /// repeating, so editing offers only its own kind. Another day opens a calendar under the
    /// choice, and the choice then shows the day (as DateSegments does).
    private var whenField: some View {
        field(lang.t("task.when")) {
            let other = !form.repeats && !form.noDay && form.date != world.today
            let adding = form.mode == .add
            // A mission has no repeats, so its task is never offered one.
            let forMission = world.goal(form.goalId)?.isMission == true
            let canRepeat = adding && !forMission && !(form.lockRepeats && !form.repeats)
            let canOnce = !(adding && form.lockRepeats && form.repeats)
            var options: [(value: Int, label: String)] = []
            if canOnce {
                options.append((value: 0, label: lang.t("task.whenToday")))
                options.append((value: 1, label: other ? lang.fullDate(form.date) : lang.t("task.whenPick")))
            }
            if canRepeat { options.append((value: 3, label: lang.t("task.whenRepeat"))) }
            if canOnce { options.append((value: 2, label: lang.t("task.whenNoDay"))) }
            return VStack(alignment: .leading, spacing: 6) {
                Segmented(options: options, selection: Binding(
                    get: { form.repeats ? 3 : form.noDay ? 2 : (form.date == world.today ? 0 : 1) },
                    set: { choice in
                        if choice == 3 {
                            pickingDay = false
                            form.repeats = true
                            form.noDay = false
                            return
                        }
                        let wasOther = !form.repeats && !form.noDay && form.date != world.today
                        form.repeats = false
                        form.noDay = choice == 2
                        if choice == 0 { form.date = world.today }
                        if choice == 1 && form.date == world.today { form.date = Dates.addDays(world.today, 1) }
                        if form.noDay { form.carryOver = false }
                        withAnimation { pickingDay = choice == 1 && (wasOther ? !pickingDay : true) }
                    }
                ))
                if pickingDay && other {
                    InlineCalendar(date: $form.date, from: world.today) { withAnimation { pickingDay = false } }
                        .padding(.top, 4)
                }
                if form.noDay && !form.repeats {
                    let mission = world.goal(form.goalId).flatMap { $0.isMission ? $0 : nil }
                    Hint(text: mission.map { lang.t("task.waitsInMission", ["name": $0.name]) } ?? lang.t("task.waitsInSomeday"))
                        .padding(.top, 4)
                }
            }
        }
    }

    /// When it must be done by: none, or a date.
    private var deadlineField: some View {
        field(lang.t("task.deadline")) {
            DateSegments(noneLabel: lang.t("task.noDeadline"), pickLabel: lang.t("task.setDeadline"), date: $form.deadline,
                         fallback: { [today = world.today] in Dates.addDays(today, 7) })
            if !form.deadline.isEmpty {
                // Later than its mission's: allowed, and the earlier one counts.
                if let mission = world.goal(form.goalId), mission.isMission, let theirs = mission.deadline, form.deadline > theirs {
                    Hint(text: lang.t("task.afterMission", ["name": mission.name, "date": lang.shortDate(theirs)]))
                        .padding(.top, 4)
                }
            }
        }
    }

    /// Where the task belongs. A task for a mission takes its mission's category, shown as a
    /// fixed line: it was added from the mission, and stays in it. Any other task picks a
    /// category, or none, from a list of categories only. Closed, it is a row naming the
    /// choice; open, the list.
    @ViewBuilder
    private var categoryField: some View {
        let chosen = world.goal(form.goalId)
        let category = world.category(of: form.goalId)
        if let mission = chosen.flatMap({ $0.isMission ? $0 : nil }) {
            field(lang.t("task.goal")) {
                Button {
                    lockedTaps += 1
                    let tap = lockedTaps
                    withAnimation { showingLockedNote = true }
                    Task {
                        try? await Task.sleep(for: .seconds(4))
                        if tap == lockedTaps { withAnimation { showingLockedNote = false } }
                    }
                } label: {
                    HStack(spacing: 8) {
                        categoryMark(category)
                        Text(category?.name ?? lang.t("common.others")).font(palette.ui(15)).foregroundStyle(palette.ink).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "lock.fill").font(.system(size: 12)).foregroundStyle(palette.muted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(palette.line.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyframeAnimator(initialValue: CGFloat(0), trigger: lockedTaps) { content, x in
                    content.offset(x: x)
                } keyframes: { _ in
                    KeyframeTrack {
                        LinearKeyframe(-6, duration: 0.05)
                        LinearKeyframe(6, duration: 0.1)
                        LinearKeyframe(-4, duration: 0.1)
                        LinearKeyframe(0, duration: 0.05)
                    }
                }
                .accessibilityIdentifier("category-field")
                .accessibilityHint(lang.t("task.goalFromMission", ["name": mission.name]))
                if showingLockedNote {
                    Hint(text: lang.t("task.goalFromMission", ["name": mission.name]))
                        .padding(.top, 4)
                        .transition(.opacity)
                }
            }
        } else {
            field(lang.t("task.goal")) {
                VStack(spacing: 0) {
                    Button { withAnimation { choosingCategory.toggle() } } label: {
                        HStack(spacing: 8) {
                            categoryMark(category)
                            Text(category?.name ?? lang.t("common.others"))
                                .font(palette.ui(15)).foregroundStyle(palette.ink).lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
                                .rotationEffect(.degrees(choosingCategory ? 90 : 0))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("category-field")
                    if choosingCategory {
                        treeRow(lang.t("common.others"), on: chosen == nil, indent: false) { pick(nil) } mark: { categoryMark(nil) }
                        // An achieved category takes no new work, but stays for a task that
                        // already belongs to it, so editing can't silently strip it.
                        ForEach(world.categories.filter { !$0.isAchieved || category?.id == $0.id }, id: \.id) { c in
                            treeRow(c.name, on: chosen?.id == c.id, indent: false) { pick(c.id) } mark: { categoryMark(c) }
                        }
                        Button { withAnimation { addingCategory.toggle() } } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                                Text(lang.t("plans.newCategory")).font(palette.ui(14, weight: .medium))
                                Spacer()
                            }
                            .foregroundStyle(palette.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                            .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
                        }
                        .buttonStyle(.plain)
                        if addingCategory {
                            NewCategoryField { id in
                                addingCategory = false
                                pick(id)
                            }
                            .padding(.horizontal, 10)
                            .padding(.bottom, 10)
                        }
                    }
                }
                .background(palette.bg, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.line, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private func pick(_ id: String?) {
        form.goalId = id
        withAnimation { choosingCategory = false }
    }

    @ViewBuilder
    private func categoryMark(_ goal: Goal?) -> some View {
        if let goal {
            GoalMark(icon: goal.icon, color: palette.goal(world.colorSlot(goal)), size: 13, dot: 9)
        } else {
            Circle().fill(palette.muted).frame(width: 9, height: 9)
        }
    }

    private func treeRow<Mark: View>(_ text: String, on: Bool, indent: Bool, action: @escaping () -> Void,
                                     @ViewBuilder mark: () -> Mark) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                mark().frame(width: 16)
                Text(text).font(palette.ui(14, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? palette.accent : palette.ink).lineLimit(1)
                Spacer()
                if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accent) }
            }
            .padding(.leading, indent ? 34 : 12)
            .padding(.trailing, 12)
            .padding(.vertical, 10)
            .background(on ? palette.accentSoft : palette.bg)
            .contentShape(Rectangle())
            .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Time, dates, deadline, carrying over and Quick add: folded behind one row that names
    /// what is set in it, so a set value is never out of sight.
    private var advancedSection: some View {
        let oneOff = !form.repeats && !form.presetMode
        var set: [String] = []
        if !form.noDay && form.hasTime { set.append(form.time) }
        if form.repeats && !form.startDate.isEmpty && form.startDate > world.today {
            set.append(lang.t("manage.fromDate", ["date": lang.shortDate(form.startDate)]))
        }
        if form.repeats && !form.endDate.isEmpty { set.append(lang.t("manage.untilDate", ["date": lang.shortDate(form.endDate)])) }
        if oneOff && !form.deadline.isEmpty { set.append(lang.t("mark.due", ["date": lang.shortDate(form.deadline)])) }
        if !form.repeats && !form.noDay && form.carryOver { set.append(lang.t("task.sumCarry")) }
        if !form.repeats && !form.presetMode && form.saveAsPreset { set.append(lang.t("task.sumQuick")) }
        return VStack(alignment: .leading, spacing: 18) {
            Button { withAnimation { advanced.toggle() } } label: {
                HStack(spacing: 6) {
                    Text(lang.t("task.advanced")).font(palette.ui(15, weight: .medium)).foregroundStyle(palette.ink)
                    if !set.isEmpty && !advanced {
                        Text("· " + set.joined(separator: " · ")).font(palette.ui(13)).foregroundStyle(palette.muted).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
                        .rotationEffect(.degrees(advanced ? 90 : 0))
                }
                .padding(.vertical, 13)
                .contentShape(Rectangle())
                .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
            }
            .buttonStyle(.plain)
            if advanced {
                if !form.noDay { timeField }
                if form.repeats { datesField }
                if oneOff { deadlineField }
                if !form.repeats {
                    VStack(spacing: 4) {
                        // A task with no day already waits until it is done.
                        if !form.noDay { Toggle(lang.t("task.keepUntilComplete"), isOn: $form.carryOver) }
                        if !form.presetMode && world.goal(form.goalId)?.isMission != true { Toggle(lang.t("task.saveAsPreset"), isOn: $form.saveAsPreset) }
                    }
                    .font(palette.ui(14))
                    .foregroundStyle(palette.ink)
                    .tint(palette.accent)
                }
            }
        }
    }

    @ViewBuilder
    private func quickAdd(_ goalId: String) -> some View {
        let presets = world.presets.filter { $0.goalId == goalId }
        if !presets.isEmpty {
            field(lang.t("task.quickAdd", ["goal": world.goal(goalId)?.name ?? ""])) {
                FlowLayout(spacing: 8) {
                    ForEach(presets, id: \.id) { preset in
                        Button(preset.time.map { "\(preset.name) · \($0)" } ?? preset.name) { form.use(preset) }
                            .buttonStyle(PillButtonStyle(on: false))
                    }
                }
            }
        }
    }

    // ---- dates and times as pickers want them ----

    /// A date key as a day on the picker; blank shows `blank` until it is changed.
    private var timeBinding: Binding<Date> {
        Binding(
            get: { LocalDay.time(form.time) },
            set: { form.time = LocalDay.hhmm($0) }
        )
    }

    /// A date of the form that always has a value: `blank` stands in while it is empty.
    private func dayKey(_ path: WritableKeyPath<TaskForm, DateKey>, blank: DateKey) -> Binding<DateKey> {
        Binding(get: { form[keyPath: path].isEmpty ? blank : form[keyPath: path] }, set: { form[keyPath: path] = $0 })
    }

}

/// Date keys and "HH:mm" against the person's own calendar, which is what the pickers
/// show.
enum LocalDay {
    static func date(_ key: DateKey) -> Date {
        let p = Dates.parse(key)
        return Calendar.current.date(from: DateComponents(year: p.year, month: p.month, day: p.day, hour: 12)) ?? Date()
    }

    static func key(_ date: Date) -> DateKey { Dates.key(for: date) }

    static func time(_ hhmm: String) -> Date {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        let now = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        var c = now
        c.hour = parts.first ?? 9
        c.minute = parts.count > 1 ? parts[1] : 0
        return Calendar.current.date(from: c) ?? Date()
    }

    static func hhmm(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

extension View {
    /// A text field drawn as the prototype's inputs: on the page colour, with a hairline.
    func inputBox() -> some View { modifier(InputBox()) }
}

private struct InputBox: ViewModifier {
    @Environment(\.palette) private var palette
    func body(content: Content) -> some View {
        content
            .font(.system(size: 16))
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(palette.bg, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.line, lineWidth: 1))
    }
}

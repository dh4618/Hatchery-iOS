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
                    if !(form.mode == .add && form.lockRepeats) { repeatsField }
                    if form.repeats {
                        scheduleField
                        datesField
                    }
                    timeField
                    goalField
                    if !form.presetMode && form.mode == .add && !form.repeats, let goalId = form.goalId {
                        quickAdd(goalId)
                    }
                    if !form.repeats {
                        VStack(spacing: 4) {
                            Toggle(lang.t("task.keepUntilComplete"), isOn: $form.carryOver)
                            if !form.presetMode {
                                Toggle(lang.t("task.saveAsPreset", ["goal": world.goal(form.goalId)?.name ?? lang.t("common.others")]),
                                       isOn: $form.saveAsPreset)
                            }
                        }
                        .font(palette.ui(14))
                        .foregroundStyle(palette.ink)
                        .tint(palette.accent)
                    }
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
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("task.starts")).font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                    DatePicker("", selection: dayBinding(\.startDate, blank: world.today), displayedComponents: .date)
                        .labelsHidden()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("task.ends")).font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                    if form.endDate.isEmpty {
                        Button(lang.t("task.noEnd")) { form.endDate = form.startDate.isEmpty ? world.today : form.startDate }
                            .buttonStyle(QuietButtonStyle())
                    } else {
                        HStack(spacing: 2) {
                            DatePicker("", selection: dayBinding(\.endDate, blank: world.today), displayedComponents: .date)
                                .labelsHidden()
                            IconButton(symbol: "xmark", size: 12, label: lang.t("task.noEnd")) { form.endDate = "" }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Hint(text: lang.t("task.datesHint")).padding(.top, 4)
        }
    }

    private var timeField: some View {
        field(lang.t("task.time")) {
            Segmented(options: [(value: false, label: lang.t("task.anyTime")), (value: true, label: lang.t("task.setTime"))], selection: $form.hasTime)
            if form.hasTime {
                DatePicker("", selection: timeBinding, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .padding(.top, 4)
            }
        }
    }

    private var goalField: some View {
        field(lang.t("task.goal")) {
            FlowLayout(spacing: 8) {
                Button(lang.t("common.others")) { form.goalId = nil }
                    .buttonStyle(PillButtonStyle(on: form.goalId == nil))
                // An achieved goal takes no new work, but stays selectable for a task that
                // already belongs to it, so editing can't silently strip its goal.
                ForEach(world.goals.filter { !$0.isAchieved || form.goalId == $0.id }, id: \.id) { goal in
                    let picked = form.goalId == goal.id
                    Button {
                        form.goalId = goal.id
                    } label: {
                        HStack(spacing: 6) {
                            GoalMark(icon: goal.icon, color: picked ? palette.bg : palette.goal(world.colorSlot(goal)), size: 12, dot: 6)
                            Text(goal.name)
                        }
                    }
                    .buttonStyle(PillButtonStyle(on: picked))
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
    private func dayBinding(_ path: WritableKeyPath<TaskForm, DateKey>, blank: DateKey) -> Binding<Date> {
        Binding(
            get: { LocalDay.date(form[keyPath: path].isEmpty ? blank : form[keyPath: path]) },
            set: { form[keyPath: path] = LocalDay.key($0) }
        )
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { LocalDay.time(form.time) },
            set: { form.time = LocalDay.hhmm($0) }
        )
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

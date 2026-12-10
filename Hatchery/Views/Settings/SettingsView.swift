import SwiftUI
import HatcheryStore

/// Settings, behind the header gear: the goals, then language, preferences, notifications,
/// the account, and your data.
/// Opening a goal pushes that goal's page.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.settingsPath) {
            SettingsList()
                .navigationDestination(for: String.self) { route in
                    switch route {
                    case LanguagePage.route: LanguagePage()
                    case PreferencesPage.route: PreferencesPage()
                    case NotificationsPage.route: NotificationsPage()
                    case DataPage.route: DataPage()
                    default: GoalDetailView(goalId: route)
                    }
                }
        }
        .tint(palette.accent)
        .presentationBackground(palette.surface)
    }
}

private struct SettingsList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var adding = false
    @State private var newName = ""
    @State private var newKind = "ongoing"
    @State private var renaming: String?
    @State private var renameText = ""
    @State private var iconPickerFor: String?
    @State private var showAchieved = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Categories: missions are on their own tab.
                if world.categories.isEmpty { EmptyNote(text: lang.t("manage.noGoals"), padding: 20) }
                ForEach(world.categories.filter { !$0.isAchieved }, id: \.id) { goal in
                    goalRow(goal)
                    if iconPickerFor == goal.id { iconGrid(goal) }
                }
                othersRow.padding(.top, 8)
                addGoal.padding(.top, 12)
                achieved
                // Rows that each open a page of their own, so there is room for more settings as
                // they come. Together under no title: each row's name already says what it is.
                // Plain rows with a line between, as a list. Preferences shows no value beside
                // it, since it holds several.
                section(nil) {
                    VStack(spacing: 0) {
                        PageRow(title: lang.t("manage.language"), value: model.language.nativeName, route: LanguagePage.route)
                            .hairline()
                        PageRow(title: lang.t("manage.preferences"), route: PreferencesPage.route)
                            .hairline()
                        PageRow(title: lang.t("manage.notifications"),
                                value: lang.t(model.streakReminder || model.deadlineReminder || model.sundayNudge ? "notify.on" : "notify.off"), route: NotificationsPage.route)
                    }
                }
                section(lang.t("manage.account")) { AccountSection() }
                // Backup, last and on a page of its own: the account keeps everything, so a file
                // is for the rarer times — moving without an account, or going back.
                section(nil) {
                    PageRow(title: lang.t("manage.yourData"), route: DataPage.route)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(palette.surface)
        .navigationTitle(lang.t("manage.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(palette.surface, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(lang.t("common.done")) { model.showSettings = false }.fontWeight(.semibold)
            }
        }
    }

    private func goalRow(_ goal: Goal) -> some View {
        HStack(spacing: 10) {
            GoalBadge(goal: goal) { model.cycleColor(goal.id) }
            if renaming == goal.id {
                TextField("", text: $renameText)
                    .focused($focused)
                    .font(palette.ui(15))
                    .foregroundStyle(palette.ink)
                    .submitLabel(.done)
                    .onSubmit(commitRename)
                    .onChange(of: focused) { _, now in if !now { commitRename() } }
            } else {
                NavigationLink(value: goal.id) {
                    HStack(spacing: 6) {
                        Text(goal.name).font(palette.ui(15)).foregroundStyle(palette.ink).multilineTextAlignment(.leading)
                        if world.log.canAchieve(goal) { ReadyChip() }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            IconButton(symbol: "face.smiling", size: 15, label: lang.t("manage.pickIcon")) {
                iconPickerFor = iconPickerFor == goal.id ? nil : goal.id
            }
            IconButton(symbol: "pencil", size: 14, label: lang.t("manage.rename")) {
                renameText = goal.name
                renaming = goal.id
                focused = true
            }
            IconButton(symbol: "trash", size: 14, label: lang.t("common.delete")) { model.deleteGoal(goal.id) }
        }
        .padding(.vertical, 8)
        .hairline()
    }

    private func commitRename() {
        guard let id = renaming else { return }
        model.rename(id, to: renameText)
        renaming = nil
    }

    private func iconGrid(_ goal: Goal) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
            ForEach(GoalIcons.all) { icon in
                let on = goal.icon == icon.id
                Button {
                    model.setIcon(goal.id, icon.id)
                } label: {
                    Image(systemName: icon.symbol)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(on ? palette.accent : palette.muted)
                        .frame(maxWidth: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .background(on ? palette.accentSoft : palette.bg, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? palette.accent : palette.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(lang.t("goalIcon.\(icon.id)"))
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private var othersRow: some View {
        NavigationLink(value: Goals.noGoalId) {
            HStack(spacing: 10) {
                Circle().fill(palette.muted).frame(width: 18, height: 18).frame(width: 26)
                Text(lang.t("common.others")).font(palette.ui(15)).foregroundStyle(palette.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hairline()
    }

    @ViewBuilder
    private var addGoal: some View {
        if adding {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField(lang.t("manage.newGoalName"), text: $newName)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(commitAdd)
                        .inputBox()
                    Button(action: commitAdd) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.muted)
                            .frame(width: 34, height: 34)
                            .overlay(Circle().strokeBorder(palette.muted, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lang.t("manage.addGoal"))
                }
            }
        } else {
            Button {
                adding = true
                focused = true
            } label: {
                Label(lang.t("manage.addGoal"), systemImage: "plus").frame(maxWidth: .infinity).padding(.vertical, 2)
            }
            .buttonStyle(QuietButtonStyle())
        }
    }

    private func commitAdd() {
        // A category: a mission is made on the Missions tab.
        guard model.addGoal(name: newName, kind: "ongoing") else { return }
        newName = ""
        newKind = "ongoing"
        adding = false
    }

    @ViewBuilder
    private var achieved: some View {
        let goals = world.achievedGoals.filter { !$0.isMission }
        if !goals.isEmpty {
            Button {
                showAchieved.toggle()
            } label: {
                HStack(spacing: 8) {
                    Rectangle().fill(palette.line).frame(height: 1)
                    SectionLabel(text: lang.t("manage.achievedSection", n: goals.count)).fixedSize()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.muted)
                        .rotationEffect(.degrees(showAchieved ? 0 : -90))
                    Rectangle().fill(palette.line).frame(height: 1)
                }
                .padding(.top, 18)
                .padding(.bottom, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showAchieved {
                ForEach(goals, id: \.id) { goal in
                    NavigationLink(value: goal.id) {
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
                    }
                    .buttonStyle(.plain)
                    .hairline()
                }
            }
        }
    }

    private func section<Content: View>(_ title: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { FieldLabel(text: title).padding(.bottom, 10) }
            content()
        }
        // A list of rows under no title starts right under the line, as its rows are spaced.
        .padding(.top, title == nil ? 0 : 16)
        .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
        .padding(.top, 22)
    }
}

/// A goal's colour as a round badge with its icon in it. Tapping cycles the colour.
struct GoalBadge: View {
    let goal: Goal
    var faded = false
    var size: CGFloat = 26
    var action: (() -> Void)?
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let badge = ZStack {
            Circle().fill(palette.goal(world.colorSlot(goal)))
            if let symbol = GoalIcons.symbol(goal.icon) {
                Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(palette.onAccent)
            }
        }
        .frame(width: size, height: size)
        .opacity(faded ? 0.55 : 1)
        if let action {
            Button(action: action) { badge }
                .buttonStyle(.plain)
                .accessibilityLabel(lang.t("manage.changeColour"))
        } else {
            badge
        }
    }
}

/// "READY": a project with nothing outstanding, which can be achieved.
struct ReadyChip: View {
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles").font(.system(size: 8, weight: .bold))
            Text(lang.t("goal.ready").uppercased())
        }
        .font(palette.ui(10, weight: .bold))
        .foregroundStyle(palette.accent)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(palette.accentSoft, in: Capsule())
    }
}

/// A row that opens a page of Settings, with what is set there beside it, if one thing is.
private struct PageRow: View {
    let title: String
    var value: String? = nil
    let route: String
    @Environment(\.palette) private var palette

    var body: some View {
        NavigationLink(value: route) {
            HStack {
                Text(title).font(palette.ui(15, weight: .semibold)).foregroundStyle(palette.ink)
                Spacer()
                if let value { Text(value).font(palette.ui(14)).foregroundStyle(palette.muted) }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.muted)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A switch with its words, and a line saying what it does when it needs one: a plain row with
/// a line under it, as the rest of Settings.
private struct SwitchRow: View {
    let title: String
    var hint: String? = nil
    let isOn: Bool
    let set: (Bool) -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { isOn }, set: set)) {
                Text(title).font(palette.ui(15, weight: .semibold)).foregroundStyle(palette.ink)
            }
            .tint(palette.accent)
            if let hint {
                Text(hint).font(palette.ui(12)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 4)
        .hairline()
    }
}

/// The theme, whether the time of day chooses it, and whether pets sleep.
struct PreferencesPage: View {
    static let route = "~preferences"
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(lang.t("prefs.theme").uppercased())
                    .font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                HStack(spacing: 10) {
                    ForEach(ThemeId.allCases) { theme in ThemeCard(theme: theme) }
                }
                VStack(spacing: 0) {
                    SwitchRow(title: lang.t("prefs.byTime"), hint: lang.t("prefs.byTimeHint"), isOn: model.themeByTime) { model.themeByTime = $0 }
                    SwitchRow(title: lang.t("prefs.petsSleep"), hint: lang.t("prefs.petsSleepHint"), isOn: model.petsSleep) { model.petsSleep = $0 }
                    SwitchRow(title: lang.t("prefs.planDay"), hint: lang.t("prefs.planDayHint"), isOn: model.planDay) { model.planDay = $0 }
                }
                .padding(.top, 8)
                Text(lang.t("prefs.dateFormat").uppercased())
                    .font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                    .padding(.top, 14)
                DateStylePicker()
            }
            .padding(20)
        }
        .background(palette.surface)
        .navigationTitle(lang.t("manage.preferences"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// What the app may tell you about, each on or off. The streak reminder, for now.
struct NotificationsPage: View {
    static let route = "~notifications"
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SwitchRow(title: lang.t("notify.streak"), isOn: model.streakReminder) {
                    model.setStreakReminder($0)
                }
                SwitchRow(title: lang.t("notify.deadlines"), hint: lang.t("notify.deadlinesHint"), isOn: model.deadlineReminder) {
                    model.setDeadlineReminder($0)
                }
                SwitchRow(title: lang.t("notify.sunday"), hint: lang.t("notify.sundayHint"), isOn: model.sundayNudge) {
                    model.setSundayNudge($0)
                }
                if model.notificationsDenied {
                    // The phone said no, and only its own Settings can change that.
                    VStack(alignment: .leading, spacing: 8) {
                        Text(lang.t("notify.denied")).font(palette.ui(13)).foregroundStyle(palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(lang.t("notify.openSettings")) {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                        .buttonStyle(QuietButtonStyle())
                    }
                    .padding(.top, 4)
                }
            }
            .padding(20)
        }
        .background(palette.surface)
        .navigationTitle(lang.t("manage.notifications"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.checkNotificationPermission() }
    }
}

/// Your data: a backup file to export, or one to restore from.
struct DataPage: View {
    static let route = "~data"
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(lang.t("data.hint")).font(palette.ui(13)).foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text(lang.t("manage.backup").uppercased())
                    .font(palette.ui(11, weight: .semibold)).foregroundStyle(palette.muted)
                    .padding(.top, 14)
                HStack(spacing: 8) {
                    Button { model.backup = .export } label: {
                        Label(lang.t("backup.export"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    Button { model.backup = .restore } label: {
                        Label(lang.t("backup.restore"), systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(QuietButtonStyle())
            }
            .padding(20)
        }
        .background(palette.surface)
        .navigationTitle(lang.t("manage.yourData"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A theme, drawn in its own colours. With the time of day choosing, the cards show which
/// it has chosen and can't be picked.
private struct ThemeCard: View {
    let theme: ThemeId
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        let own = theme.palette
        let on = model.theme == theme
        Button {
            model.chosenTheme = theme
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle().fill(own.accent).frame(width: 12, height: 12)
                    VStack(alignment: .leading, spacing: 4) {
                        Capsule().fill(own.ink).frame(height: 4)
                        Capsule().fill(own.muted).frame(width: 40, height: 4)
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                .background(own.surface, in: RoundedRectangle(cornerRadius: 5))
                .padding(8)
                .background(own.bg, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.ink.opacity(0.12), lineWidth: 1))
                HStack {
                    Text(lang.t(theme.nameKey)).font(palette.ui(13, weight: .semibold)).foregroundStyle(palette.ink)
                    Spacer()
                    if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(palette.accent) }
                }
                HStack(spacing: 4) {
                    ForEach(0..<Goals.colorSlots, id: \.self) { slot in
                        Circle().fill(own.goal(slot)).frame(width: 11, height: 11)
                    }
                }
            }
            .padding(10)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(on ? palette.accent : palette.line, lineWidth: on ? 2 : 1))
        }
        .buttonStyle(.plain)
        .disabled(model.themeByTime)
        .opacity(model.themeByTime && !on ? 0.55 : 1)
    }
}

/// Every language, each in its own name, the current one ticked. Choosing one switches to it
/// and goes back, so the Settings you return to is already in the new language.
struct LanguagePage: View {
    static let route = "~language"
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Language.allCases) { language in
                    Button {
                        model.language = language
                        dismiss()
                    } label: {
                        HStack {
                            Text(language.nativeName)
                                .font(palette.ui(15, weight: language == model.language ? .semibold : .regular))
                                .foregroundStyle(palette.ink)
                            Spacer()
                            if language == model.language {
                                Image(systemName: "checkmark").foregroundStyle(palette.accent)
                            }
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(language == model.language ? .isSelected : [])
                    Rectangle().fill(palette.line).frame(height: 1)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .background(palette.surface)
        .navigationTitle(lang.t("manage.language"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// How dates are written: each style shown on today's date, the chosen one ticked.
private struct DateStylePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.world) private var world
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(DateStyle.allCases.enumerated()), id: \.element) { i, style in
                Button { model.dateStyle = style } label: {
                    HStack {
                        Text(Lang(language: lang.language, dateStyle: style).fullDate(world.today))
                            .font(palette.ui(15)).foregroundStyle(palette.ink)
                        Spacer()
                        if model.dateStyle == style {
                            Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accent)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.dateStyle == style ? .isSelected : [])
                if i < DateStyle.allCases.count - 1 { Divider().overlay(palette.line) }
            }
        }
        .background(palette.bg, in: RoundedRectangle(cornerRadius: 12))
    }
}

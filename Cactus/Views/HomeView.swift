import SwiftUI
import FamilyControls
import StoreKit

// Design tokens (colors, fonts, Radius/Spacing) and the card/pill chrome live
// in DesignSystem.swift, which is also compiled into the CactusShare extension.

// MARK: - Shared components

/// Icon + label header used at the top of every form card.
struct CardHeaderView: View {
    let icon: String
    let title: String

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: icon)
                .font(.cardHeader)
                .foregroundStyle(Color.c075)
                .frame(minWidth: 24, minHeight: 24)
            Text(title)
                .font(.cardHeader)
                .foregroundStyle(Color.c075)
        }
    }
}

// MARK: - HomeView

struct HomeView: View {
    @StateObject private var vm = HomeViewModel()
    @State private var editingRule: CactusRule?
    @State private var isAddingRule = false
    /// The guided first-rule flow, opened from the empty-state card.
    @State private var isCreatingFirstRule = false
    @ObservedObject private var screenTime = ScreenTimeService.shared
    /// True once the in-content title has scrolled up under the navigation bar,
    /// which is when the bar takes over showing it — hand-rolling the crossfade a
    /// native large title would do for us.
    @State private var isTitleCollapsed = false
    @State private var shownTip: EducationMoment?
    @State private var tipBudgetMinutes: Int = 5
    @AppStorage("hasSeenFirstRuleTip") private var hasSeenFirstRuleTip = false
    @AppStorage("hasSeenFirstPauseTip") private var hasSeenFirstPauseTip = false
    @AppStorage("hasSeenFirstResumeTip") private var hasSeenFirstResumeTip = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color.c000.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        // The title is drawn here rather than as the navigation
                        // bar's large title, so it can carry the app's own type
                        // (and a mark beside it, if you add one).
                        titleLockup(font: .display)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 24)
                            // Fades out as the bar's copy fades in, so the two
                            // never read as one title duplicated. Only the
                            // visible copy is exposed to VoiceOver.
                            .opacity(isTitleCollapsed ? 0 : 1)
                            .accessibilityHidden(isTitleCollapsed)

                        VStack(spacing: 12) {
                            // No welcome screen in front of home: with no rules
                            // yet, the list is one card that offers to make the
                            // first one. It leaves for good once a rule exists.
                            if vm.rules.isEmpty {
                                EmptyRuleCard { startFirstRuleTapped() }
                            }

                            ForEach(vm.rules) { rule in
                                RuleCard(
                                    rule: rule,
                                    isActive: vm.isActive(rule),
                                    isPaused: vm.isPaused(rule),
                                    pauseEndTime: vm.pauseEndTime(rule),
                                    onTap: { editingRule = rule },
                                    onResume: {
                                        vm.resumeRule(rule)
                                        if !hasSeenFirstResumeTip {
                                            hasSeenFirstResumeTip = true
                                            shownTip = .firstResume
                                        }
                                    }
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    // Clears the navigation bar, which carries the + and ⋯
                    // buttons above the title row.
                    .padding(.top, 8)
                    .padding(.bottom, 100)
                }
                // The bar is transparent, so the content title would slide
                // through it rather than behind it — the handoff has to be a
                // crossfade, and it needs the scroll offset to know when.
                .onScrollGeometryChange(for: CGFloat.self) { geo in
                    geo.contentOffset.y + geo.contentInsets.top
                } action: { _, scrolled in
                    let collapsed = scrolled > 24
                    if collapsed != isTitleCollapsed {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isTitleCollapsed = collapsed
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    titleLockup(font: .headline)
                        .opacity(isTitleCollapsed ? 1 : 0)
                        .accessibilityHidden(!isTitleCollapsed)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        withScreenTime { isAddingRule = true }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .tint(nil)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            let appearance = UINavigationBarAppearance()
            appearance.configureWithTransparentBackground()
            UINavigationBar.appearance().standardAppearance = appearance
            UINavigationBar.appearance().scrollEdgeAppearance = appearance
        }
        .sheet(item: $editingRule) { rule in
            let isActive = vm.isActive(rule)
            let isPaused = vm.isPaused(rule)
            let budget = vm.remainingBudget(for: rule)
            RuleFormView(
                rule: rule,
                // Expired always-on rules are inert — reopen them editable so the
                // user can re-arm a fresh commitment. A hard-locked rule is
                // read-only whatever its schedule says: that's the whole of
                // Hard mode.
                isReadOnly: isActive || (rule.isAlways && !rule.isExpired) || rule.isHardLocked,
                pauseEndTime: vm.pauseEndTime(rule),
                remainingBudget: budget,
                breakTier: vm.breakTier(for: rule),
                onPause: isActive && !isPaused && budget > 0 ? {
                    vm.pauseRule(rule)
                    if !hasSeenFirstPauseTip {
                        hasSeenFirstPauseTip = true
                        tipBudgetMinutes = rule.breakBudgetMinutes
                        shownTip = .firstPause
                    }
                } : nil,
                onResume: isPaused ? {
                    vm.resumeRule(rule)
                    if !hasSeenFirstResumeTip {
                        hasSeenFirstResumeTip = true
                        shownTip = .firstResume
                    }
                } : nil,
                onSave: { saved in
                    vm.saveRule(saved)
                },
                // A hard-locked rule can't be deleted at all — no onDelete means
                // the form never shows the button. Expiry releases the lock
                // along with everything else.
                onDelete: rule.isHardLocked ? nil : {
                    vm.deleteRule(rule)
                }
            )
        }
        .sheet(isPresented: $isAddingRule) {
            RuleFormView(rule: nil, onSave: { saved in
                vm.saveRule(saved)
                if !hasSeenFirstRuleTip {
                    hasSeenFirstRuleTip = true
                    shownTip = .firstRule
                }
            }, onDelete: nil)
        }
        .sheet(item: $shownTip) { tip in
            EducationSheet(
                moment: tip,
                onDismiss: { shownTip = nil },
                budgetMinutes: tipBudgetMinutes
            )
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                // Re-check the Screen Time permission: it can be revoked in
                // Settings while we're backgrounded.
                ScreenTimeService.shared.refreshAuthorizationStatus()
                vm.refreshActiveStates()
            }
        } 
        // The guided three-step build (apps → schedule → break budget), shown
        // once, for the first rule only. Every rule after it is made in the
        // plain form behind the + button.
        .fullScreenCover(isPresented: $isCreatingFirstRule) {
            FirstRuleOnboardingFlow { saved in
                vm.saveRule(saved)
                if !hasSeenFirstRuleTip {
                    hasSeenFirstRuleTip = true
                    shownTip = .firstRule
                }
            }
        }
    }

    /// Both ways into a rule form ask for Screen Time first: without it the
    /// `FamilyActivityPicker` shows an empty list and a saved rule enforces
    /// nothing. Refusing the prompt leaves the user on home rather than in a
    /// form that can't work. There is no welcome screen to ask ahead of time
    /// any more, so the ask lives at the two doors instead.
    private func withScreenTime(_ present: @escaping () -> Void) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task {
            if !screenTime.isAuthorized {
                await screenTime.requestAuthorization()
            }
            if screenTime.isAuthorized { present() }
        }
    }

    private func startFirstRuleTapped() {
        withScreenTime { isCreatingFirstRule = true }
    }

    /// The title: the word alone, no mark. Drawn twice at two sizes — once in
    /// the content and once in the navigation bar, which trade places on
    /// scroll. ADD YOUR OWN — put a mark beside it here (an `Image` in an
    /// `HStack`) if you have one.
    private func titleLockup(font: Font) -> some View {
        Text(Copy.appName)
            .font(font)
            .foregroundStyle(Color.c100)
    }
}

// MARK: - Empty state card

/// Home's first-run state: one card where the rule list will be. It wears the
/// same surface as a rule card, so the first thing the user makes lands in the
/// slot the placeholder was holding.
///
/// The button is the app's only entry point on a fresh install — it's where the
/// Screen Time permission gets requested (see `withScreenTime`).
struct EmptyRuleCard: View {
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: Spacing.cardInner) {
            VStack(spacing: Spacing.sm) {
                Text(Copy.EmptyState.title)
                    .font(.sectionHeader)
                    .foregroundStyle(Color.c100)
                Text(Copy.EmptyState.body)
                    .font(.cardHeader)
                    .foregroundStyle(Color.c100.opacity(0.75))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            Button(action: onTap) {
                Text(Copy.EmptyState.cta)
                    .font(.value)
                    .foregroundStyle(Color.c100.opacity(0.75))
                    .pillChrome(horizontal: 24, vertical: 12)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Spacing.cardPad)
        .frame(maxWidth: .infinity, minHeight: 213)
        .cardSurface()
    }
}

// MARK: - Rule card

struct RuleCard: View {
    let rule: CactusRule
    let isActive: Bool
    let isPaused: Bool
    let pauseEndTime: Date?
    let onTap: () -> Void
    let onResume: () -> Void

    // Streaks reward permanent Always-on rules; a vacation rule shows a countdown
    // instead, so it must never earn the streak highlight. Earning it only
    // brightens the streak pill — the card itself wears no special treatment.
    private var hasEarnedStreak: Bool { rule.isPermanent && !isPaused && rule.streakDays >= 3 }

    private var streakText: String {
        switch rule.streakDays {
        case 0:  return "Day one"
        case 1:  return "1 day streak"
        default: return "\(rule.streakDays) days streak"
        }
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onTap()
        } label: {
            cardContent
        }
        .buttonStyle(.plain)
    }

    // Every bottom variant reserves at least the height of the tallest common one —
    // Always-on + streak, whose StatePill (24pt icon + pillChrome vertical padding)
    // sits in a 12pt-padded row. This keeps the short variants (the end-date
    // countdown, the permanent "Always on" line) from rendering a stunted card.
    private static let bottomMinHeight: CGFloat = 24 + Spacing.sm * 2 + 12 * 2

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            topSection
            bottomSection
                .frame(maxWidth: .infinity, minHeight: Self.bottomMinHeight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Color.c010
                glow
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .containerShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .cardBorder()
    }

    // The card's one glow is the white active wash. Streaks no longer earn a
    // rainbow and a paused card goes dark — the streak lives in its pill, and
    // the orange Stop-break pill alone carries the break state.
    private var showsGlow: Bool { isActive && !isPaused }

    private var glow: some View {
        ellipticalGlow(stops: Self.soloStops(.white.opacity(0.1)))
            .opacity(showsGlow ? 1 : 0)
            .animation(.easeInOut(duration: 0.35), value: showsGlow)
    }

    private static func soloStops(_ color: Color) -> [Gradient.Stop] {
        [.init(color: color, location: 0), .init(color: .clear, location: 0.89)]
    }

    private func ellipticalGlow(stops: [Gradient.Stop]) -> some View {
        EllipticalGradient(
            stops: stops,
            center: .bottom,
            startRadiusFraction: 0,
            endRadiusFraction: 1.0
        )
    }

    // MARK: Top section

    private var topSection: some View {
        topRow
            .padding(Spacing.cardPad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.c100.opacity(0.05))
                    .frame(height: 1)
            }
    }

    @ViewBuilder
    private var topRow: some View {
        Group {
            if !rule.name.isEmpty {
                Text(rule.name).lineLimit(1)
            } else {
                let parts = selectionPillsParts(rule.selection, webDomains: rule.webDomains, blocksAdult: rule.blocksAdultWebsites)
                let showLabel = parts.count == 1
                HStack(spacing: 20) {
                    if parts.isEmpty {
                        IconLabel(icon: "slash.circle", text: "None")
                    } else {
                        ForEach(0..<parts.count, id: \.self) { i in
                            IconLabel(
                                icon: parts[i].icon,
                                text: showLabel ? parts[i].full : parts[i].compact
                            )
                        }
                    }
                }
            }
        }
        .font(.action)
        .foregroundStyle(Color.c100)
    }

    // MARK: Bottom section

    @ViewBuilder
    private var bottomSection: some View {
        if isPaused, let pauseEndTime {
            pausedBottom(pauseEndTime: pauseEndTime)
        } else if rule.isExpired, let endDate = rule.endDate {
            endDateBottom(endDate, ended: true)
        } else if let endDate = rule.endDate {
            endDateBottom(endDate, ended: false)
        } else if rule.isAlways {
            alwaysOnBottom
        } else {
            scheduleBottom
        }
    }

    /// Any rule with an end date, live or expired. The left keeps the rule's own
    /// identity — its schedule, or the "Always on" label — while the end date lives
    /// in the trailing pill: a countdown while live, the ended date once past.
    private func endDateBottom(_ endDate: Date, ended: Bool) -> some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            leftModeSummary
            Spacer(minLength: 0)
            // Same pill as the streak (icon leading, text, c075) so the trailing
            // status reads consistently across every card. Once expired the pill
            // itself dims to read as inert; the left summary stays full strength.
            StatePill(
                icon: ended ? "lock.open.fill" : "calendar",
                text: ended
                    ? Copy.EndDate.ended(shortDate(endDate))
                    : Copy.EndDate.daysLeft(daysLeft(until: endDate)),
                tint: Color.c075
            )
            .opacity(ended ? 0.5 : 1)
        }
        .padding(.horizontal, Spacing.cardPad)
        .padding(.vertical, Spacing.cardInner)
    }

    /// The left-hand identity shared by the end-date rows: a scheduled rule shows
    /// its days/times, an always-on rule its "Always on" label.
    @ViewBuilder private var leftModeSummary: some View {
        if rule.isAlways {
            Text(Copy.alwaysOnModeTitle)
                .font(.label)
                .foregroundStyle(Color.c075)
        } else {
            daysTimeColumn
        }
    }

    private var alwaysOnBottom: some View {
        HStack(spacing: Spacing.sm) {
            Text(Copy.alwaysOnModeTitle)
                .font(.label)
                .foregroundStyle(Color.c075)
            Spacer(minLength: 0)
            StatePill(
                icon: "checkmark.seal.fill",
                text: streakText,
                tint: hasEarnedStreak ? Color.c100 : Color.c075
            )
        }
        .padding(.horizontal, Spacing.cardPad)
        .padding(.vertical, 12)
    }

    /// Whole days remaining until the end date. The rule goes inert *on* the end
    /// date, so today counts but the end day itself does not.
    private func daysLeft(until endDate: Date) -> Int {
        let cal = Calendar.current
        let span = cal.dateComponents([.day],
                                      from: cal.startOfDay(for: Date()),
                                      to: cal.startOfDay(for: endDate)).day ?? 0
        return max(1, span)
    }

    private func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f.string(from: date)
    }

    private func pausedBottom(pauseEndTime: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let remaining = max(0, pauseEndTime.timeIntervalSince(ctx.date))
            let mins = Int(remaining) / 60
            let secs = Int(remaining) % 60
            HStack {
                Spacer(minLength: 0)
                // Tapping the pill stops the break (resumes blocking); tapping
                // anywhere else on the card still opens the rule. A nested
                // Button captures the tap so the card's own Button doesn't fire.
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onResume()
                } label: {
                    StatePill(
                        text: Copy.stopBreakButton(minutes: mins, seconds: secs),
                        tint: .orange
                    )
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.cardPad)
            .padding(.top, Spacing.cardInner)
            .padding(.bottom, Spacing.cardInner)
        }
    }

    private var scheduleBottom: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            daysTimeColumn
            Spacer(minLength: 0)
            countdownPill
        }
        .padding(.horizontal, Spacing.cardPad)
        .padding(.top, Spacing.cardInner)
        .padding(.bottom, Spacing.cardInner)
    }

    private var countdownPill: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            // Same pill as the streak and end-date rows: icon leading, text, c075.
            // Active vs inactive now reads from the lock glyph alone (closed vs
            // open), not opacity.
            StatePill(
                icon: isActive ? "lock.fill" : "lock.open.fill",
                text: countdownText(at: ctx.date),
                tint: Color.c075
            )
        }
    }

    private func countdownText(at date: Date) -> String {
        if rule.isAlways { return "Always" }
        let target = isActive ? rule.nextBlockEndDate : rule.nextBlockStartDate
        guard let target else {
            return isActive ? "Active" : "Inactive"
        }
        let remaining = max(0, target.timeIntervalSince(date))
        let totalMinutes = Int(remaining) / 60
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        let secs = Int(remaining) % 60

        if remaining >= 86400 {
            let days = Int(remaining / 86400)
            return days == 1 ? "1 day" : "\(days) days"
        }
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }

    private var daysTimeColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            if rule.timeBlocks.count <= 1 {
                if let block = rule.timeBlocks.first {
                    daysRow(for: block.activeDays)
                    timeRow(block)
                }
            } else if allBlocksShareDays {
                daysRow(for: rule.timeBlocks[0].activeDays)
                ForEach(rule.timeBlocks) { block in
                    timeRow(block)
                }
            } else {
                Text(Copy.multipleSchedulesLabel)
                    .font(.label)
                    .foregroundStyle(Color.c075)
            }
        }
    }

    private var allBlocksShareDays: Bool {
        guard let first = rule.timeBlocks.first else { return true }
        return rule.timeBlocks.dropFirst().allSatisfy { $0.activeDays == first.activeDays }
    }

    @ViewBuilder
    private func daysRow(for activeDays: Set<Weekday>) -> some View {
        if activeDays.count == 7 {
            Text(Copy.everyDayLabel)
                .font(.label)
                .foregroundStyle(Color.c075)
        } else {
            HStack(spacing: 12) {
                ForEach(Weekday.displayOrder, id: \.self) { day in
                    Text(day.letter)
                        .font(.label)
                        .foregroundStyle(activeDays.contains(day) ? Color.c075 : Color.c025)
                }
            }
        }
    }

    private func timeRow(_ block: TimeBlock) -> some View {
        HStack(spacing: Spacing.sm) {
            Text(block.startTime.formattedTime())
            Text(Copy.timeRangeSeparator)
            Text(block.endTime.formattedTime())
        }
        .font(.label)
        .foregroundStyle(Color.c075)
    }
}

// MARK: - Rule card pill (used by RuleFormView)

struct RuleCardPill: View {
    let icon: String
    let label: String

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: icon)
                .frame(minWidth: 24, minHeight: 24)
            Text(label)
                .lineLimit(1)
        }
        .font(.action)
        .foregroundStyle(Color.c100)
        .padding(.leading, Spacing.sm)
        .padding(.trailing, Spacing.cardInner)
        .padding(.vertical, Spacing.sm)
        // A pill, so it wears the pill shape — same capsule family as the
        // status pills and chips, not the rectangular button radius. Plain
        // glass, not interactive: it labels the selection, it isn't tappable.
        .glassEffect(.regular, in: .capsule)
    }
}

// MARK: - State pill

struct StatePill: View {
    var icon: String? = nil
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                IconImage(icon: icon)
            }
            AnimatedDigitText(text: text)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(tint)
        .pillChrome()
    }
}

// MARK: - Small shared building blocks

/// 24×24 SF Symbol at `.cardHeader` size — the icon style used throughout RuleCard.
struct IconImage: View {
    let icon: String
    var body: some View {
        Image(systemName: icon)
            .font(.cardHeader)
            .frame(minWidth: 24, minHeight: 24)
    }
}

/// Monospaced label that animates numeric changes — used by pill countdowns.
struct AnimatedDigitText: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.label)
            .monospacedDigit()
            .contentTransition(.numericText())
            .animation(.easeInOut(duration: 0.4), value: text)
    }
}

/// HStack(icon + text) used in the card's top row.
struct IconLabel: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 4) {
            IconImage(icon: icon)
            Text(text)
        }
    }
}

// MARK: - Card button style

struct CardButtonStyle: ButtonStyle {
    var filled: Bool = false
    var fullWidth: Bool = false
    /// Circular icon button: no side padding, a 40pt square floor, capsule clip
    /// (a circle at the floor; still round-ended if Dynamic Type widens it).
    var round: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.action)
            .foregroundStyle(filled ? Color.c000 : Color.c100)
            .padding(.horizontal, fullWidth || round ? 0 : Spacing.cardInner)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(minWidth: round ? 40 : nil, minHeight: 40)
            .background(filled ? Color.c100 : .clear)
            .clipShape(round
                ? AnyShape(Capsule())
                : AnyShape(RoundedRectangle(cornerRadius: Radius.button, style: .continuous)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Floating glass button

/// Bottom-floating glass pill, worn by the rule sheet's break controls.
struct FloatingGlassButton: View {
    let label: String
    var tint: Color = Color.c100
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.action)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
        }
        .buttonStyle(GlassButtonStyle(tint: tint))
        .padding(.bottom, 24)
    }
}

// MARK: - Glass button style (iOS 26+)

struct GlassButtonStyle: ButtonStyle {
    /// Label colour.
    var tint: Color = Color.c100
    var filled: Bool = false
    /// Tints the glass itself, for prominent CTAs. `nil` leaves it untinted —
    /// the resting look of the break pills.
    var glassTint: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        if filled {
            configuration.label
                .foregroundStyle(Color.c000)
                .opacity(configuration.isPressed ? 0.7 : 1)
                .background(Color.c100)
                .clipShape(Capsule())
        } else {
            let label = configuration.label
                .foregroundStyle(tint)
                .opacity(configuration.isPressed ? 0.7 : 1)

            if #available(iOS 26.0, *) {
                label.glassEffect(.regular.tint(glassTint).interactive())
            } else {
                label
                    .background(Color.c100.opacity(0.15))
                    .clipShape(Capsule())
            }
        }
    }
}

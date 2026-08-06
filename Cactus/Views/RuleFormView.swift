import SwiftUI
import FamilyControls

struct RuleFormView: View {
    @StateObject private var vm: RuleFormViewModel
    @State private var showAppsPicker = false
    @State private var showAddMorePicker = false
    @State private var lockedSelection: FamilyActivitySelection? = nil
    @State private var addMorePickerHadRemovals = false
    @State private var showRemovedWarning = false
    @State private var showUnsavedChangesSheet = false
    @State private var showStartPicker = false
    @State private var showEndPicker = false
    @State private var editingBlockIndex: Int = 0
    @State private var showPauseSheet = false
    @State private var showDeleteSheet = false
    @FocusState private var nameFieldFocused: Bool
    @Environment(\.dismiss) private var dismiss

    let isReadOnly: Bool
    let pauseEndTime: Date?
    let remainingBudget: TimeInterval
    /// Friction for the next break on this rule, computed by HomeViewModel from
    /// today's break count. `.none` starts the break instantly (no quote sheet);
    /// `.short`/`.full` present the quote gate. Defaults to `.full` so a missing
    /// value fails safe toward more friction, never less.
    let breakTier: BreakFrictionTier
    let onPause: (() -> Void)?
    let onResume: (() -> Void)?
    let onSave: (CactusRule) -> Void
    let onDelete: (() -> Void)?

    init(rule: CactusRule?, isReadOnly: Bool = false, pauseEndTime: Date? = nil, remainingBudget: TimeInterval = 300, breakTier: BreakFrictionTier = .full, onPause: (() -> Void)? = nil, onResume: (() -> Void)? = nil, onSave: @escaping (CactusRule) -> Void, onDelete: (() -> Void)?) {
        _vm = StateObject(wrappedValue: RuleFormViewModel(rule: rule))
        self.isReadOnly = isReadOnly
        self.pauseEndTime = pauseEndTime
        self.remainingBudget = remainingBudget
        self.breakTier = breakTier
        self.onPause = onPause
        self.onResume = onResume
        self.onSave = onSave
        self.onDelete = onDelete
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color.c000.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 12) {
                        nameCard
                        appsCard
                        modeChoiceRow
                        if !vm.isAlways {
                            daysHoursSection
                        }
                        // The end date is now a mode-agnostic parameter, so the Ends
                        // card sits below whichever mode is selected rather than
                        // being a mode of its own. It self-hides when a live rule is
                        // permanent (read-only, no date).
                        EndDateField(vm: vm, isReadOnly: endsFieldReadOnly)
                        breakBudgetCard
                        hardModeCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, nameFieldFocused ? 12 : (showsFloatingButton ? 100 : 36))
                    .animation(.easeInOut(duration: 0.2), value: vm.breakBudgetMinutes)
                    .animation(.easeInOut(duration: 0.2), value: vm.isAlways)
                    .animation(.easeInOut(duration: 0.2), value: vm.hasEndDate)
                    .animation(.easeInOut(duration: 0.2), value: vm.isHardMode)
                }

                if !nameFieldFocused, let onResume {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        let label: String = {
                            guard let end = pauseEndTime else { return Copy.stopBreakButton }
                            let remaining = max(0, end.timeIntervalSince(ctx.date))
                            let mins = Int(remaining) / 60
                            let secs = Int(remaining) % 60
                            return Copy.stopBreakButton(minutes: mins, seconds: secs)
                        }()
                        FloatingGlassButton(label: label, tint: .orange) {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onResume()
                            dismiss()
                        }
                    }
                } else if !nameFieldFocused && onPause != nil {
                    let budgetSecs = Int(remainingBudget)
                    FloatingGlassButton(label: Copy.takeABreakButton(minutes: budgetSecs / 60, seconds: budgetSecs % 60), tint: .orange) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        // First break of the day is frictionless: start it straight
                        // away. Later breaks escalate through the quote gate.
                        if breakTier == .none {
                            onPause?()
                            dismiss()
                        } else {
                            showPauseSheet = true
                        }
                    }
                }

            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if hasUnsavedActiveAdditions {
                            showUnsavedChangesSheet = true
                        } else {
                            dismiss()
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(Color.c100)
                    }
                }
                // Deleting lives in the ellipsis menu, off the form itself. A
                // hard-locked rule arrives with onDelete == nil, so the menu —
                // whose only concern is delete — doesn't exist there at all.
                if !vm.isNew && onDelete != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button(role: .destructive) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                // An expired rule is no longer a commitment —
                                // delete without the quote-confirmation
                                // friction used for live rules.
                                if vm.wasExpired {
                                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                                    onDelete?()
                                    dismiss()
                                } else {
                                    showDeleteSheet = true
                                }
                            } label: {
                                Label(Copy.deleteRuleButton, systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(Color.c100)
                        }
                        .tint(nil)
                    }
                }
                if vm.canSave && (vm.isNew || vm.isDirty || vm.wasExpired) {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            onSave(vm.buildRule())
                            dismiss()
                        } label: {
                            Text(Copy.saveButton)
                                .foregroundStyle(Color.c000)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.c100)
                    }
                }
            }
            .preferredColorScheme(.dark)
            .sheet(isPresented: $showAppsPicker) {
                AppsPickerModal(
                    selection: $vm.selection,
                    webDomains: $vm.webDomains,
                    blocksAdultWebsites: $vm.blocksAdultWebsites
                )
            }
            .sheet(isPresented: $showAddMorePicker, onDismiss: {
                guard let locked = lockedSelection else { return }
                var merged = vm.selection
                merged.applicationTokens.formUnion(locked.applicationTokens)
                merged.webDomainTokens.formUnion(locked.webDomainTokens)
                merged.categoryTokens.formUnion(locked.categoryTokens)
                vm.selection = merged
                if addMorePickerHadRemovals { showRemovedWarning = true }
            }) {
                AppsPickerModal(
                    selection: $vm.selection,
                    webDomains: $vm.webDomains,
                    blocksAdultWebsites: $vm.blocksAdultWebsites,
                    allowClear: false,
                    lockedSelection: vm.originalSelection
                ) {
                    addMorePickerHadRemovals = true
                }
            }
            .sheet(isPresented: $showRemovedWarning) {
                EducationSheet(moment: .cannotRemoveFromActive) {
                    showRemovedWarning = false
                }
            }
            .sheet(isPresented: $showUnsavedChangesSheet) {
                EducationSheet(moment: .unsavedActiveRuleChanges, onDismiss: {
                    showUnsavedChangesSheet = false
                    dismiss()
                }, onAction: {
                    onSave(vm.buildRule())
                    showUnsavedChangesSheet = false
                    dismiss()
                })
            }
            .sheet(isPresented: $showPauseSheet) {
                QuoteConfirmSheet(
                    quoteSource: breakTier == .short ? .gradedShort : .gradedFull,
                    promptText: Copy.QuoteConfirm.unlockPrompt,
                    confirmIcon: "lock.open",
                    confirmTint: .orange
                ) {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onPause?()
                    dismiss()
                }
            }
            .sheet(isPresented: $showDeleteSheet) {
                // Delete never rides the graduated ladder — it starts at the
                // top: the full-length quote, every time. Undoing a commitment
                // outright is the heaviest ask in the app.
                QuoteConfirmSheet(
                    quoteSource: .gradedFull,
                    promptText: Copy.QuoteConfirm.deletePrompt,
                    confirmIcon: "trash",
                    confirmTint: .red
                ) {
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                    onDelete?()
                    dismiss()
                }
            }
        }
        .sheet(isPresented: $showStartPicker) {
            TimePickerSheet(title: Copy.startTimeTitle, selection: startBinding)
        }
        .sheet(isPresented: $showEndPicker) {
            TimePickerSheet(title: Copy.endTimeTitle, selection: endBinding)
        }
    }

    // MARK: - Mode choice row

    /// Outside first-rule onboarding, vacation is no longer a mode — it's the end
    /// date parameter (the Ends card). So the mode row is just two peers: Always on
    /// and Time of day.
    /// Pre-save, both are freely togglable. Post-save, lock is based on the
    /// *original* saved state:
    ///  - "Time of day" is locked iff the rule was originally always-on (you can't
    ///    loosen a permanent block into a schedule).
    ///  - "Always on" is locked while the form is read-only — a running rule's
    ///    commitment can't be changed.
    private var isScheduleLocked: Bool {
        // Only protects a *live* always-on commitment from being loosened into a
        // schedule. An expired rule is inert and re-arms as a fresh rule, so it may
        // convert to any mode — just like a brand-new rule.
        vm.originalIsAlways && !vm.wasExpired
    }

    private var isAlwaysGroupLocked: Bool {
        isReadOnly
    }

    /// The Ends field freezes once the rule carries a saved (live) end date — the
    /// commitment can't be pulled closer, extended, or removed until it expires —
    /// and whenever the whole form is read-only. A new rule, an expired rule being
    /// re-armed, or a scheduled rule sitting between blocks with no date yet may all
    /// still set one.
    private var endsFieldReadOnly: Bool {
        isReadOnly || vm.originalHasEndDate
    }

    // Two compact square cards side by side. The selected mode's sub-selector (the
    // schedule editor) shows as a separate section below; the Ends card follows.
    private var modeChoiceRow: some View {
        HStack(spacing: 12) {
            ModeChoiceCard(
                icon: "infinity",
                title: Copy.alwaysOnModeTitle,
                layout: .square,
                isSelected: vm.isAlways,
                isLocked: isAlwaysGroupLocked,
                onTap: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    if !isAlwaysGroupLocked { vm.isAlways = true }
                }
            )
            ModeChoiceCard(
                icon: "clock",
                title: Copy.scheduledModeTitle,
                layout: .square,
                isSelected: !vm.isAlways,
                isLocked: isScheduleLocked,
                onTap: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    if !isScheduleLocked { vm.isAlways = false }
                }
            )
        }
        .opacity(isReadOnly ? 0.4 : 1)
    }

    // MARK: - Apps card

    private var appsCard: some View {
        VStack(alignment: .leading, spacing: Spacing.cardInner) {
            CardHeaderView(icon: "menucard.fill", title: Copy.appsAndWebsitesCardHeader)
            // The 18+ filter yields its own part ("0+ Websites"), so the
            // parts list alone decides whether anything is selected.
            let hasSelection = !selectionPillsParts(vm.selection, webDomains: vm.webDomains, blocksAdult: vm.blocksAdultWebsites).isEmpty
            if hasSelection {
                selectionPillsRow
            } else {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showAppsPicker = true
                } label: {
                    Text(Copy.chooseWhatToBlockButton)
                        .font(.action)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(GlassButtonStyle(tint: Color.c000, glassTint: Color.c100))
                .disabled(isReadOnly)
            }
        }
        .cardStyle()
    }

    // isReadOnly && active ⟹ the user can only append items, not freely edit.
    private var isAddOnlyMode: Bool { isReadOnly }

    @ViewBuilder private var selectionPillsRow: some View {
        let parts = selectionPillsParts(vm.selection, webDomains: vm.webDomains, blocksAdult: vm.blocksAdultWebsites)
        let showLabel = parts.count == 1
        HStack(spacing: 8) {
            ForEach(0..<parts.count, id: \.self) { i in
                RuleCardPill(
                    icon: parts[i].icon,
                    label: showLabel ? parts[i].full : parts[i].compact
                )
            }
            if isAddOnlyMode {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    lockedSelection = vm.selection
                    addMorePickerHadRemovals = false
                    showAddMorePicker = true
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(CardButtonStyle(filled: true, round: true))
            } else if !isReadOnly {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showAppsPicker = true
                } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(CardButtonStyle(filled: true, round: true))
            }
        }
    }

    // MARK: - Days & Hours section

    private var daysHoursSection: some View {
        VStack(spacing: 12) {
            ForEach(Array(vm.timeBlocks.enumerated()), id: \.element.id) { index, block in
                timeBlockCard(index: index, block: block, isOnly: vm.timeBlocks.count == 1)
            }
            if !isReadOnly {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation { vm.addTimeBlock() }
                } label: {
                    Text(Copy.addAnotherScheduleButton)
                        .font(.label)
                        .foregroundStyle(Color.c100)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(Color.c010)
                        // At 44pt tall the old Radius.card (24) silently clamped
                        // to a capsule anyway — make the pill shape intentional.
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func timeBlockCard(index: Int, block: TimeBlock, isOnly: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.cardInner) {
            HStack {
                CardHeaderView(icon: "clock.fill", title: Copy.blockingScheduleCardHeader)
                Spacer()
                if !isOnly && !isReadOnly {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation { vm.removeTimeBlock(at: index) }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(Color.c100)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 0) {
                ForEach(Weekday.displayOrder, id: \.self) { day in
                    let selected = vm.timeBlocks[index].activeDays.contains(day)
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        if selected { vm.timeBlocks[index].activeDays.remove(day) } else { vm.timeBlocks[index].activeDays.insert(day) }
                    } label: {
                        Text(day.letter)
                            .font(.label)
                            .foregroundStyle(selected ? Color.c010 : Color.c100)
                            .frame(width: 40, height: 40)
                            .background(selected ? Color.c100 : Color.c025)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isReadOnly)
                    if day != Weekday.displayOrder.last {
                        Spacer(minLength: 0)
                    }
                }
            }
            .animation(nil, value: vm.timeBlocks[index].activeDays)
            // Seven fixed 40pt circles can't fit AX text sizes side by side, so this
            // row alone caps its scaling — the rest of the card keeps growing.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            HStack(spacing: Spacing.sm) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    editingBlockIndex = index
                    showStartPicker = true
                } label: {
                    Text(vm.timeBlocks[index].startTime.formattedTime())
                        .font(.value)
                        .foregroundStyle(Color.c100)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 40)
                        .overlay(Capsule().stroke(Color.c025, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .disabled(isReadOnly)

                Text(Copy.timeRangeSeparator)
                    .font(.value)
                    .foregroundStyle(Color.c100)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    editingBlockIndex = index
                    showEndPicker = true
                } label: {
                    Text(vm.timeBlocks[index].endTime.formattedTime())
                        .font(.value)
                        .foregroundStyle(Color.c100)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 40)
                        .overlay(Capsule().stroke(Color.c025, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .disabled(isReadOnly)
            }

            if !RuleFormViewModel.meetsMinimumInterval(vm.timeBlocks[index]) {
                Text(Copy.minimumIntervalError(minutes: RuleFormViewModel.minimumIntervalMinutes))
                    .font(.hint)
                    .foregroundStyle(.orange)
            }
        }
        .cardStyle()
        .opacity(isReadOnly ? 0.4 : 1)
    }

    // MARK: - Daily breaks card

    private let budgetSteps = [0, 2, 5, 10, 15]

    private var breakBudgetCard: some View {
        VStack(alignment: .leading, spacing: Spacing.cardInner) {
            CardHeaderView(icon: "hourglass.bottomhalf.filled", title: Copy.dailyBreaksCardHeader)
            HStack(spacing: 12) {
                Slider(
                    value: Binding(
                        get: { Double(budgetSteps.firstIndex(of: vm.breakBudgetMinutes) ?? budgetSteps.firstIndex(where: { $0 >= vm.breakBudgetMinutes }) ?? budgetSteps.count - 1) },
                        set: { vm.breakBudgetMinutes = budgetSteps[min(Int($0.rounded()), budgetSteps.count - 1)] }
                    ),
                    in: 0...Double(budgetSteps.count - 1),
                    step: 1
                )
                .disabled(isReadOnly)
                .tint(Color.c100)
                Text(vm.breakBudgetMinutes == 0 ? "None" : "\(vm.breakBudgetMinutes) min")
                    .font(.label)
                    .foregroundStyle(Color.c100)
                    .frame(minWidth: 52, alignment: .trailing)
                    .monospacedDigit()
            }
        }
        .cardStyle()
        .opacity(isReadOnly ? 0.4 : 1)
    }

    // MARK: - Hard mode card

    /// One card, three lives, and it's always on the form (first-rule
    /// onboarding builds its own steps, so rule #1 still can't be hard):
    ///
    ///  - **Off** — any soft rule, new or saved, active or not. Hardening is
    ///    a tightening, so like the apps card's `+` it stays available even
    ///    when the rest of the form is read-only. Keyed to
    ///    `originalIsHardMode`, not `isReadOnly`, for exactly that reason.
    ///  - **Armed** — flipped on but not yet saved: warm orange, send-off
    ///    hint. Committing is just the ordinary Save (the flip marks the form
    ///    dirty); flipping back off before saving is still allowed.
    ///  - **Saved hard** — faded, silent, the toggle's track melted into the
    ///    card surface with the knob's position as the only tell. One-way
    ///    from here; only the rule's end date releases it.
    private var hardModeCard: some View {
        VStack(alignment: .leading, spacing: Spacing.cardInner) {
            HStack {
                CardHeaderView(icon: "diamond.circle.fill", title: Copy.HardMode.cardHeader)
                Spacer()
                Toggle(Copy.HardMode.cardHeader, isOn: $vm.isHardMode)
                    .labelsHidden()
                    // Armed wears the light grey highlight (not white, not a
                    // hot color); saved-hard melts into the card surface.
                    .tint(vm.originalIsHardMode ? Color.c010 : Color.c075)
                    .disabled(vm.originalIsHardMode)
            }
            if !vm.originalIsHardMode {
                if vm.isHardMode {
                    Text(Copy.HardMode.toggleHintOn)
                        .font(.hint)
                        .foregroundStyle(Color.c075)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    Text(Copy.HardMode.toggleHintOff)
                        .font(.hint)
                        .foregroundStyle(Color.c075)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(Spacing.cardPad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(warm: vm.isHardMode && !vm.originalIsHardMode, tint: Color.c075)
        .opacity(vm.originalIsHardMode ? 0.4 : 1)
    }

    // MARK: - Name card

    // The name stays editable in every state — active, always-on, hard-locked.
    // A name is a label, not part of the commitment: renaming loosens nothing,
    // so it rides outside the read-only treatment (save it with the ordinary
    // Save button, which appears once the name differs).
    private var nameCard: some View {
        VStack(alignment: .leading, spacing: Spacing.cardInner) {
            TextField("e.g. Quiet time", text: $vm.name)
                .font(.value)
                .foregroundStyle(Color.c100)
                .autocorrectionDisabled()
                .focused($nameFieldFocused)
        }
        .cardStyle()
    }

    // MARK: - Helpers

    private var startBinding: Binding<Date> {
        Binding(
            get: { Calendar.current.date(from: vm.timeBlocks[editingBlockIndex].startTime) ?? Date() },
            set: { vm.timeBlocks[editingBlockIndex].startTime = Calendar.current.dateComponents([.hour, .minute], from: $0) }
        )
    }

    private var endBinding: Binding<Date> {
        Binding(
            get: { Calendar.current.date(from: vm.timeBlocks[editingBlockIndex].endTime) ?? Date() },
            set: { vm.timeBlocks[editingBlockIndex].endTime = Calendar.current.dateComponents([.hour, .minute], from: $0) }
        )
    }

    private var hasUnsavedActiveAdditions: Bool {
        lockedSelection != nil && vm.isDirty && vm.canSave
    }

    private var showsFloatingButton: Bool {
        if nameFieldFocused { return false }
        return onResume != nil || onPause != nil
    }

}

// MARK: - Mode choice card (Schedule / Always on)

struct ModeChoiceCard: View {
    /// `.square` is the compact icon-over-title card used three-across in the main
    /// rule form; `.row` is the taller icon-beside-title-and-subtitle card stacked
    /// vertically in first-rule onboarding.
    enum Layout { case square, row }

    let icon: String
    let title: String
    var subtitle: String? = nil
    var layout: Layout = .row
    let isSelected: Bool
    let isLocked: Bool
    let onTap: () -> Void

    /// The rainbow "Vacation mode" glyph is the one symbol we let break the
    /// monochrome treatment: when selected it renders multicolor and draws on once.
    private var isRainbow: Bool { icon == "rainbow" }

    /// The mode glyphs that draw themselves on once when their card is selected.
    /// The rainbow draws as a whole (its strokes share a path); the line-art
    /// clock/infinity read better drawing their elements individually.
    private var drawOnEffect: DrawOnSymbolEffect {
        isRainbow ? .drawOn.wholeSymbol : .drawOn.individually
    }

    var body: some View {
        Button(action: onTap) {
            content
                .opacity(isSelected ? 1 : 0.4)
                .cardSurface()
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
    }

    @ViewBuilder private var content: some View {
        switch layout {
        case .square:
            VStack(spacing: Spacing.sm) {
                iconView(style: .title)
                    .frame(minHeight: 32)
                    .animation(.easeInOut(duration: 0.28), value: isSelected)
                // One line, always — three-across leaves "Vacation mode" barely
                // enough room, so it scales down rather than wrapping or
                // truncating. Single-line titles keep the three cards equal height.
                Text(title)
                    .font(.label)
                    .foregroundStyle(Color.c100)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .padding(.horizontal, 8)
        case .row:
            HStack(spacing: Spacing.cardInner) {
                iconView(style: .title2)
                    .frame(minWidth: 32, minHeight: 32)
                    .animation(.easeInOut(duration: 0.28), value: isSelected)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.label)
                        .foregroundStyle(Color.c100)
                        .lineLimit(1)
                    if let subtitle {
                        Text(subtitle)
                            .font(.hint)
                            .foregroundStyle(Color.c075)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 18)
            .padding(.horizontal, 18)
        }
    }

    @ViewBuilder private func iconView(style: Font.TextStyle) -> some View {
        if isSelected {
            // drawOn is a transition effect (not discrete), so we play it once by
            // swapping in the "drawn" glyph on selection via a symbol transition.
            // The rainbow additionally renders multicolor; the rest stay monochrome.
            Image(systemName: icon)
                .font(.system(style))
                .symbolRenderingMode(isRainbow ? .multicolor : .monochrome)
                .foregroundStyle(Color.c100)
                .transition(.symbolEffect(drawOnEffect, options: .nonRepeating))
        } else {
            Image(systemName: icon)
                .font(.system(style))
                .foregroundStyle(Color.c100)
        }
    }
}

// MARK: - Quote confirm sheet (shared by unlock and delete)

struct QuoteConfirmSheet: View {
    /// Which form of the graded quote the user has to type. Both draw from
    /// `Copy.quotesLong`: `gradedShort` asks for the line's first clause,
    /// `gradedFull` the whole line. Breaks and moment concessions climb the
    /// ladder; delete skips it and always demands `gradedFull` — the heaviest
    /// tier there is.
    enum QuoteSource {
        case gradedShort
        case gradedFull
    }

    let promptText: String      // e.g. "unlock" or "delete this rule"
    let confirmIcon: String     // system image name for the confirm button
    let confirmTint: Color      // tint of the confirm button when matched
                                // — orange for break actions, white for
                                // take-a-moment actions, red for delete
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var showError = false
    @FocusState private var isFocused: Bool

    @State private var quote: String
    /// Credited under the quote. Displayed only — `isMatch` never looks at it,
    /// so the user types the line and not the name.
    @State private var author: String

    init(quoteSource: QuoteSource,
         promptText: String,
         confirmIcon: String,
         confirmTint: Color,
         onConfirm: @escaping () -> Void) {
        self.promptText = promptText
        self.confirmIcon = confirmIcon
        self.confirmTint = confirmTint
        self.onConfirm = onConfirm
        let picked = Self.resolveQuote(quoteSource)
        _quote = State(initialValue: picked.text)
        _author = State(initialValue: picked.author)
    }

    private static func resolveQuote(_ source: QuoteSource) -> (text: String, author: String) {
        let picked = Copy.quotesLong.randomElement()!
        switch source {
        case .gradedShort: return (picked.short, picked.author)
        case .gradedFull:  return (picked.full, picked.author)
        }
    }

    private var placeholderText: String {
        let words = quote.components(separatedBy: " ")
        return words.prefix(3).joined(separator: " ") + "..."
    }

    private var isMatch: Bool {
        #if DEBUG
        return normalized(input) == normalized(quote) || normalized(input) == "test"
        #else
        return normalized(input) == normalized(quote)
        #endif
    }

    private func normalized(_ s: String) -> String {
        s.lowercased()
         .unicodeScalars.filter { CharacterSet.letters.union(.whitespaces).contains($0) }
         .map { String($0) }.joined()
         .components(separatedBy: .whitespaces).filter { !$0.isEmpty }
         .joined(separator: " ")
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color.c000.ignoresSafeArea()

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            // Instruction + quote group (no card background)
                            VStack(alignment: .leading, spacing: Spacing.sm) {
                                Text(Copy.QuoteConfirm.instruction(promptText))
                                    .font(.prose)
                                    .foregroundStyle(Color.c075)
                                    .lineSpacing(4)
                                Text("\(quote).")
                                    .font(.system(.title, weight: .semibold))
                                    .foregroundStyle(Color.c100)
                                    .fixedSize(horizontal: false, vertical: true)
                                // No credit line for an unattributed quote —
                                // an em dash over nothing reads as a bug.
                                if !author.isEmpty {
                                    Text("— \(author)")
                                        .font(.hint)
                                        .foregroundStyle(Color.c075)
                                }
                            }

                            // Input card (same design as name card in RuleFormView)
                            VStack(alignment: .leading, spacing: 0) {
                                TextField(placeholderText, text: $input, axis: .vertical)
                                    .font(.value)
                                    .foregroundStyle(Color.c100)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                                    .focused($isFocused)
                                    .onChange(of: input) { showError = false }
                                if showError {
                                    Text(Copy.QuoteConfirm.error)
                                        .font(.hint)
                                        .foregroundStyle(.red)
                                        .padding(.top, Spacing.sm)
                                }
                            }
                            .padding(Spacing.cardPad)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .cardSurface()
                            .id("inputCard")
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 32)
                        .padding(.bottom, isFocused ? 12 : 36)
                    }
                    .onChange(of: isFocused) { _, focused in
                        if focused {
                            withAnimation { proxy.scrollTo("inputCard", anchor: .bottom) }
                        }
                    }
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(Color.c100)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isMatch {
                        Button {
                            dismiss()
                            onConfirm()
                        } label: {
                            Image(systemName: confirmIcon)
                                // A white button flips its glyph dark, same
                                // as GlassButtonStyle's selected state.
                                .foregroundStyle(confirmTint == .white ? Color.c000 : Color.c100)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(confirmTint)
                    } else {
                        Button {
                            UINotificationFeedbackGenerator().notificationOccurred(.error)
                            showError = true
                        } label: {
                            Image(systemName: confirmIcon)
                                .foregroundStyle(Color.c100)
                        }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .onAppear { isFocused = true }
        .presentationDetents([.large])
    }
}


// MARK: - Apps picker modal

struct AppsPickerModal: View {
    @Binding var selection: FamilyActivitySelection
    @Binding var webDomains: [String]
    @Binding var blocksAdultWebsites: Bool
    var allowClear: Bool = true
    var lockedSelection: FamilyActivitySelection? = nil
    var onAttemptedRemoval: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var pickerID = UUID()
    @State private var originalSelection: FamilyActivitySelection
    @State private var trackingActive = false
    @State private var showAdditionalWebsites = false

    // @State, not `let`: when the Additional Websites sheet commits into the
    // form's bindings, the parent re-renders and re-creates this struct — a
    // plain `let` would re-capture the *edited* values as the baseline, so
    // `isModified` stayed false and the confirm checkmark never appeared for
    // website-only edits. State survives the re-init; the baseline holds.
    @State private var originalDomains: Set<String>
    @State private var originalAdult: Bool

    init(selection: Binding<FamilyActivitySelection>, webDomains: Binding<[String]>, blocksAdultWebsites: Binding<Bool>, allowClear: Bool = true, lockedSelection: FamilyActivitySelection? = nil, onAttemptedRemoval: (() -> Void)? = nil) {
        self._selection = selection
        self._webDomains = webDomains
        self._blocksAdultWebsites = blocksAdultWebsites
        self.allowClear = allowClear
        self.lockedSelection = lockedSelection
        self.onAttemptedRemoval = onAttemptedRemoval
        self._originalSelection = State(initialValue: selection.wrappedValue)
        self._originalDomains = State(initialValue: Set(webDomains.wrappedValue))
        self._originalAdult = State(initialValue: blocksAdultWebsites.wrappedValue)
    }

    private var selectionCount: Int {
        selection.applicationTokens.count +
        selection.webDomainTokens.count +
        selection.categoryTokens.count
    }

    private var hasSelection: Bool { selectionCount > 0 }

    /// Anything the picker flow can commit — tokens, or the string-domain
    /// blocks managed by the Additional Websites sheet.
    private var hasContent: Bool {
        hasSelection || !webDomains.isEmpty || blocksAdultWebsites
    }

    /// Website/adult edits made in the Additional Websites sheet count as
    /// modifications, so returning from it surfaces this picker's own
    /// confirm step instead of leaving only the ✕.
    private var isModified: Bool {
        selection != originalSelection
            || Set(webDomains) != originalDomains
            || blocksAdultWebsites != originalAdult
    }

    var body: some View {
        NavigationStack {
            FamilyActivityPicker(selection: $selection)
                .id(pickerID)
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .foregroundStyle(Color.c100)
                        }
                    }
                    // One trailing group so the Additional Websites entry
                    // point keeps its slot and the save control, when
                    // present, stays outermost.
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            showAdditionalWebsites = true
                        } label: {
                            Image(systemName: "plus.app")
                                .foregroundStyle(Color.c100)
                        }
                        if allowClear && hasSelection && !isModified {
                            Button(Copy.clearButton) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                selection = FamilyActivitySelection()
                                pickerID = UUID()
                            }
                        }
                        if hasContent && isModified {
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                dismiss()
                            } label: {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.black)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.c100)
                        }
                    }
                }
        }
        .fullScreenCover(isPresented: $showAdditionalWebsites) {
            AdditionalWebsitesSheet(
                webDomains: $webDomains,
                blocksAdultWebsites: $blocksAdultWebsites,
                addOnly: lockedSelection != nil
            )
        }
        .presentationDetents([.large])
        .task {
            // Delay before tracking removals so FamilyActivityPicker's
            // initialization reset doesn't trigger a false positive.
            try? await Task.sleep(nanoseconds: 300_000_000)
            trackingActive = true
        }
        .onChange(of: selection) { _, newValue in
            guard trackingActive, let locked = lockedSelection else { return }
            let removedApps = !locked.applicationTokens.isSubset(of: newValue.applicationTokens)
            let removedWeb = !locked.webDomainTokens.isSubset(of: newValue.webDomainTokens)
            let removedCats = !locked.categoryTokens.isSubset(of: newValue.categoryTokens)
            if removedApps || removedWeb || removedCats {
                onAttemptedRemoval?()
            }
        }
    }
}

// MARK: - Time picker sheet

struct TimePickerSheet: View {
    let title: String
    @Binding var selection: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Button(Copy.doneButton) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dismiss()
                }.fontWeight(.semibold)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)
            WheelTimePicker(selection: $selection)
                .frame(maxWidth: .infinity)
        }
        .presentationDetents([.height(280)])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - End date field (always-on only)
//
// A single minimal inline chip selector, reused across every rule-creation
// surface (main form + first-rule onboarding). The header is static ("Rule
// ends"); the chips alone carry the state, with "Never" — the no-end-date
// default — selected out of the box. Duration presets cover the "set a goal"
// case in one tap; "Choose end date" opens a graphical calendar for an exact
// day (e.g. a vacation return) and, once picked, wears the chosen date as its
// own label. A saved (read-only) rule shows a compact summary when it has a
// date, nothing when permanent.

struct EndDateField: View {
    @ObservedObject var vm: RuleFormViewModel
    var isReadOnly: Bool = false
    @State private var showCalendar = false
    /// What the calendar shows on open: the current month (seeded to tomorrow)
    /// unless a specific date is already chosen, in which case its own month.
    @State private var draftDate: Date = RuleFormViewModel.minimumEndDate

    private var presets: [(label: String, days: Int)] {
        [(Copy.EndDate.preset5, 5), (Copy.EndDate.preset10, 10)]
    }

    /// Picking through the inline calendar commits a specific end date.
    private var specificDateBinding: Binding<Date> {
        Binding(
            get: { draftDate },
            set: { draftDate = $0; vm.endDate = $0; vm.hasEndDate = true }
        )
    }

    var body: some View {
        if isReadOnly {
            if vm.hasEndDate { readOnlySummary }
        } else {
            editable
        }
    }

    private var editable: some View {
        VStack(alignment: .leading, spacing: Spacing.cardInner) {
            CardHeaderView(icon: "calendar", title: Copy.EndDate.title)
            FlowLayout(spacing: 8) {
                // "Never" is the explicit way back to no-end-date — selected by
                // default on a fresh rule, since hasEndDate starts false.
                chip(title: Copy.EndDate.never, isSelected: !vm.hasEndDate) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        vm.hasEndDate = false
                        showCalendar = false
                    }
                }
                ForEach(presets, id: \.days) { preset in
                    chip(title: preset.label, isSelected: isPresetSelected(preset.days)) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            vm.hasEndDate = true
                            vm.endDate = presetDate(preset.days)
                            showCalendar = false
                        }
                    }
                }
                // The chip toggles the calendar, which expands inline below the
                // chips — content in place, Calendar-app style, never a popover
                // or a second modal layer over the form. Once a date is picked
                // the chip wears it, since the static header no longer does.
                chip(
                    title: isSpecificSelected ? captionDate(vm.endDate) : Copy.EndDate.specificDate,
                    isSelected: isSpecificSelected
                ) {
                    draftDate = isSpecificSelected ? vm.endDate : RuleFormViewModel.minimumEndDate
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showCalendar.toggle()
                    }
                }
            }
            if showCalendar {
                DatePicker(
                    "",
                    selection: specificDateBinding,
                    in: RuleFormViewModel.minimumEndDate...RuleFormViewModel.maximumEndDate,
                    displayedComponents: [.date]
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(Color.c100)
                .transition(.opacity)
            }
        }
        .cardStyle()
    }

    // Only rendered when the rule has an end date, so the header can carry it —
    // the one place the resolved date still lives in a title.
    private var readOnlySummary: some View {
        VStack(alignment: .leading, spacing: Spacing.cardInner) {
            CardHeaderView(icon: "calendar", title: Copy.EndDate.titleEnds(captionDate(vm.endDate)))
        }
        .cardStyle()
        .opacity(0.4)
    }

    /// Glass capsule; selected tints the glass white and flips the label dark.
    /// The style supplies only the glass, so the metrics stay here.
    private func chip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Text(title)
                .font(.label)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
        }
        .buttonStyle(GlassButtonStyle(
            tint: isSelected ? Color.c000 : Color.c100,
            glassTint: isSelected ? Color.c100 : nil
        ))
    }

    // MARK: Selection helpers

    private func presetDate(_ days: Int) -> Date {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: Date())) ?? vm.endDate
    }

    private func isPresetSelected(_ days: Int) -> Bool {
        vm.hasEndDate && Calendar.current.isDate(vm.endDate, inSameDayAs: presetDate(days))
    }

    private var isSpecificSelected: Bool {
        vm.hasEndDate && !presets.contains { isPresetSelected($0.days) }
    }

    private func captionDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f.string(from: date)
    }
}

// MARK: - Flow layout
//
// Wrapping row that lets each subview hug its own content (used for the end-date
// chips so a long label like "Specific date" sizes to its text, not a grid cell).

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxLineWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + spacing + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += (x > 0 ? spacing : 0) + size.width
            rowHeight = max(rowHeight, size.height)
            maxLineWidth = max(maxLineWidth, x)
        }
        return CGSize(width: maxLineWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct WheelTimePicker: UIViewRepresentable {
    @Binding var selection: Date

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.datePickerMode = .time
        picker.preferredDatePickerStyle = .wheels
        picker.minuteInterval = 5
        picker.date = selection
        picker.addTarget(context.coordinator, action: #selector(Coordinator.dateChanged(_:)), for: .valueChanged)
        return picker
    }

    func updateUIView(_ uiView: UIDatePicker, context: Context) {
        if abs(uiView.date.timeIntervalSince(selection)) > 1 {
            uiView.date = selection
        }
    }

    final class Coordinator: NSObject {
        var parent: WheelTimePicker
        init(_ parent: WheelTimePicker) { self.parent = parent }

        @objc func dateChanged(_ picker: UIDatePicker) {
            parent.selection = picker.date
        }
    }
}

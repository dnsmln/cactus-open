import SwiftUI
import FamilyControls

// MARK: - Flow

enum FirstRuleStep: Hashable {
    case modeSchedule
    case budget
}

struct FirstRuleOnboardingFlow: View {
    let onSave: (CactusRule) -> Void

    @StateObject private var vm = RuleFormViewModel()
    @State private var path: [FirstRuleStep] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $path) {
            AppsPickerStep(
                title: Copy.FirstRule.appsStepTitle,
                description: Copy.FirstRule.appsStepDescription,
                selection: $vm.selection,
                webDomains: $vm.webDomains,
                blocksAdultWebsites: $vm.blocksAdultWebsites,
                onPrimary: { path.append(.modeSchedule) },
                onClose: { dismiss() }
            )
            .navigationDestination(for: FirstRuleStep.self) { step in
                switch step {
                case .modeSchedule:
                    ModeAndScheduleStep(vm: vm, onContinue: {
                        path.append(.budget)
                    })
                case .budget:
                    BudgetWheelStep(vm: vm, onSave: {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onSave(vm.buildRule())
                        dismiss()
                    })
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
    }
}

// MARK: - Step chrome

/// Shared layout for every onboarding step: title + description (EducationSheet style),
/// scrollable content. Primary action lives in the navigation toolbar.
private struct OnboardingStepChrome<Content: View>: View {
    let title: String
    let description: String
    let primaryLabel: String
    let primaryEnabled: Bool
    let onPrimary: () -> Void
    var onClose: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: .top) {
            Color.c000.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(title)
                            .font(.display)
                            .foregroundStyle(.white)
                        Text(description)
                            .font(.prose)
                            .foregroundStyle(.white.opacity(0.7))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    content()
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 36)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button { onClose() } label: {
                        Image(systemName: "xmark").foregroundStyle(Color.c100)
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onPrimary()
                } label: {
                    Text(primaryLabel).foregroundStyle(Color.c000)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.c100)
                .disabled(!primaryEnabled)
            }
        }
    }
}

// MARK: - Apps step

/// Title + description over a full-height `FamilyActivityPicker`, primary
/// action in the toolbar. Expects to be hosted in a `NavigationStack`.
struct AppsPickerStep: View {
    let title: String
    let description: String
    var primaryLabel: String = Copy.nextButton
    @Binding var selection: FamilyActivitySelection
    /// The manual website list and the 18+ toggle, when the caller has
    /// somewhere to put them. Nil hides the Additional Websites entry point
    /// rather than offering a field with no home.
    var webDomains: Binding<[String]>? = nil
    var blocksAdultWebsites: Binding<Bool>? = nil
    let onPrimary: () -> Void
    var onClose: (() -> Void)? = nil

    @State private var showAdditionalWebsites = false

    private var hasSelection: Bool {
        !selection.applicationTokens.isEmpty
            || !selection.webDomainTokens.isEmpty
            || !selection.categoryTokens.isEmpty
            || !(webDomains?.wrappedValue.isEmpty ?? true)
            || (blocksAdultWebsites?.wrappedValue ?? false)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .font(.display)
                    .foregroundStyle(.white)
                Text(description)
                    .font(.prose)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            FamilyActivityPicker(selection: $selection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button { onClose() } label: {
                        Image(systemName: "xmark").foregroundStyle(Color.c100)
                    }
                }
            }
            // One trailing group so the Additional Websites entry point sits
            // beside the primary, which stays outermost.
            ToolbarItemGroup(placement: .topBarTrailing) {
                if webDomains != nil {
                    Button {
                        showAdditionalWebsites = true
                    } label: {
                        Image(systemName: "plus.app").foregroundStyle(Color.c100)
                    }
                }
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onPrimary()
                } label: {
                    Text(primaryLabel).foregroundStyle(Color.c000)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.c100)
                .disabled(!hasSelection)
            }
        }
        .fullScreenCover(isPresented: $showAdditionalWebsites) {
            if let webDomains, let blocksAdultWebsites {
                AdditionalWebsitesSheet(
                    webDomains: webDomains,
                    blocksAdultWebsites: blocksAdultWebsites,
                    addOnly: false
                )
            }
        }
    }
}

// MARK: - Mode + schedule step

private struct ModeAndScheduleStep: View {
    @ObservedObject var vm: RuleFormViewModel
    let onContinue: () -> Void

    private var canContinue: Bool {
        if vm.isAlways { return true }
        let hasActiveDays = vm.timeBlocks.contains { !$0.activeDays.isEmpty }
        let allBlocksLongEnough = vm.timeBlocks.allSatisfy(RuleFormViewModel.meetsMinimumInterval)
        return hasActiveDays && allBlocksLongEnough
    }

    var body: some View {
        OnboardingStepChrome(
            title: Copy.FirstRule.modeStepTitle,
            description: Copy.FirstRule.modeStepDescription,
            primaryLabel: Copy.nextButton,
            primaryEnabled: canContinue,
            onPrimary: onContinue
        ) {
            VStack(spacing: 12) {
                ModeChoiceCard(
                    icon: "infinity",
                    title: Copy.alwaysOnModeTitle,
                    subtitle: Copy.alwaysOnModeSubtitle,
                    isSelected: vm.mode == .alwaysBlocked,
                    isLocked: false,
                    onTap: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        vm.mode = .alwaysBlocked
                    }
                )

                ModeChoiceCard(
                    icon: "rainbow",
                    title: Copy.ruleEndsModeTitle,
                    subtitle: Copy.ruleEndsModeSubtitle,
                    isSelected: vm.mode == .ruleEnds,
                    isLocked: false,
                    onTap: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        vm.mode = .ruleEnds
                    }
                )
                // Rule-ends picker nests directly under the Vacation mode card.
                if vm.mode == .ruleEnds {
                    EndDateField(vm: vm)
                        .transition(.opacity)
                }

                ModeChoiceCard(
                    icon: "clock",
                    title: Copy.scheduledModeTitle,
                    subtitle: Copy.scheduledModeSubtitle,
                    isSelected: vm.mode == .onSchedule,
                    isLocked: false,
                    onTap: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        vm.mode = .onSchedule
                    }
                )
                // Blocking schedule nests directly under the Time of day card.
                if vm.mode == .onSchedule {
                    OnboardingScheduleEditor(vm: vm)
                        .transition(.opacity)
                }
            }
            // One coordinated animation for the whole selector: when the mode
            // changes, cards reflow and sub-selectors cross-fade smoothly instead
            // of the icon-only animation snapping against an instant layout jump.
            .animation(.easeInOut(duration: 0.28), value: vm.mode)
        }
    }
}

// MARK: - Schedule editor

private struct OnboardingScheduleEditor: View {
    @ObservedObject var vm: RuleFormViewModel
    @State private var editingBlockIndex: Int = 0
    @State private var showStartPicker = false
    @State private var showEndPicker = false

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

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Array(vm.timeBlocks.enumerated()), id: \.element.id) { index, block in
                blockCard(index: index, isOnly: vm.timeBlocks.count == 1)
            }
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
        .sheet(isPresented: $showStartPicker) {
            TimePickerSheet(title: Copy.startTimeTitle, selection: startBinding)
        }
        .sheet(isPresented: $showEndPicker) {
            TimePickerSheet(title: Copy.endTimeTitle, selection: endBinding)
        }
    }

    private func blockCard(index: Int, isOnly: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.cardInner) {
            HStack {
                CardHeaderView(icon: "clock.fill", title: Copy.blockingScheduleCardHeader)
                Spacer()
                if !isOnly {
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
                        if selected { vm.timeBlocks[index].activeDays.remove(day) }
                        else { vm.timeBlocks[index].activeDays.insert(day) }
                    } label: {
                        Text(day.letter)
                            .font(.label)
                            .foregroundStyle(selected ? Color.c010 : Color.c100)
                            .frame(width: 40, height: 40)
                            .background(selected ? Color.c100 : Color.c025)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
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
            }

            if !RuleFormViewModel.meetsMinimumInterval(vm.timeBlocks[index]) {
                Text(Copy.minimumIntervalError(minutes: RuleFormViewModel.minimumIntervalMinutes))
                    .font(.hint)
                    .foregroundStyle(.orange)
            }
        }
        .cardStyle()
    }
}

// MARK: - Budget wheel step

private struct BudgetWheelStep: View {
    @ObservedObject var vm: RuleFormViewModel
    let onSave: () -> Void

    private var canSave: Bool { vm.canSave }

    var body: some View {
        OnboardingStepChrome(
            title: Copy.dailyBreaksCardHeader,
            description: Copy.FirstRule.budgetStepDescription,
            primaryLabel: Copy.saveButton,
            primaryEnabled: canSave,
            onPrimary: onSave
        ) {
            BudgetSwiper(value: $vm.breakBudgetMinutes)
                .frame(minHeight: 320)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
    }
}

// MARK: - Budget swiper
//
// Big centered number + "minutes per day" subtitle. Drag vertically to step
// through the snaps, or tap the chevrons — the visible tap path doubles as the
// VoiceOver-reachable alternative to the drag gesture.

private struct BudgetSwiper: View {
    @Binding var value: Int

    static let snaps: [Int] = [0, 2, 5, 10, 15]
    private static let pxPerStep: CGFloat = 64

    // No text style is 72pt, so scale the display numeral by hand to keep it
    // tracking Dynamic Type like every other token.
    @ScaledMetric(relativeTo: .largeTitle) private var numeralSize: CGFloat = 72

    @State private var dragStartIndex: Int? = nil

    private var currentIndex: Int {
        Self.snaps.firstIndex(of: value) ?? 0
    }

    /// Moves one snap up or down — the chevrons' tap path. Mirrors the drag
    /// gesture's animation + haptic so both inputs feel identical.
    private func step(_ delta: Int) {
        let newIndex = max(0, min(Self.snaps.count - 1, currentIndex + delta))
        guard newIndex != currentIndex else { return }
        withAnimation(.snappy(duration: 0.15)) {
            value = Self.snaps[newIndex]
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    var body: some View {
        VStack(spacing: 40) {
            Button {
                step(1)
            } label: {
                Image(systemName: "chevron.up.dotted.2")
                    .font(.system(.largeTitle))
                    .foregroundStyle(Color.c100.opacity(currentIndex == Self.snaps.count - 1 ? 0.15 : 0.4))
                    .symbolEffect(.wiggle.up.byLayer, options: .repeat(.continuous))
                    .padding(Spacing.sm)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(currentIndex == Self.snaps.count - 1)
            .accessibilityLabel("More break time")

            VStack(spacing: 16) {
                Text("\(value)")
                    .font(.system(size: numeralSize, weight: .semibold))
                    .foregroundStyle(Color.c100)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(Copy.FirstRule.budgetSwiperSubtitle)
                    .font(.cardHeader)
                    .foregroundStyle(Color.c100.opacity(0.4))
            }

            Button {
                step(-1)
            } label: {
                Image(systemName: "chevron.down.dotted.2")
                    .font(.system(.largeTitle))
                    .foregroundStyle(Color.c100.opacity(currentIndex == 0 ? 0.15 : 0.4))
                    .symbolEffect(.wiggle.down.byLayer, options: .repeat(.continuous))
                    .padding(Spacing.sm)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(currentIndex == 0)
            .accessibilityLabel("Less break time")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    let start = dragStartIndex ?? currentIndex
                    if dragStartIndex == nil { dragStartIndex = start }
                    // Drag up (negative height) increases; down decreases. 0 is the floor.
                    let offset = Int((-gesture.translation.height / Self.pxPerStep).rounded())
                    let newIndex = max(0, min(Self.snaps.count - 1, start + offset))
                    if newIndex != currentIndex {
                        let newValue = Self.snaps[newIndex]
                        withAnimation(.snappy(duration: 0.15)) {
                            value = newValue
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }
                .onEnded { _ in
                    dragStartIndex = nil
                }
        )
    }
}

import Foundation
import Combine
import FamilyControls

/// How much the user has to type to start the next break on a rule. Escalates
/// with the number of breaks already taken today: none on the first, a short
/// quote on the second, the full quote on the third and after.
enum BreakFrictionTier {
    case none
    case short
    case full
}

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var rules: [CactusRule] = []
    @Published private(set) var activeRuleIds: Set<UUID> = []
    @Published private(set) var pausedRuleIds: Set<UUID> = []
    @Published private(set) var pauseEndTimes: [UUID: Date] = [:]

    /// Cactus's own tokens, captured by the shield extensions while we're
    /// suspended. Held here only so `reapplyRestrictions` can pass them on.
    private var selfExempt = SelfExemptState()

    private var timer: AnyCancellable?
    private var pauseTasks: [UUID: Task<Void, Never>] = [:]
    private var pauseStartTimes: [UUID: Date] = [:]
    private var budgetAtPauseStart: [UUID: TimeInterval] = [:]

    private lazy var budgetDefaults = UserDefaults(suiteName: AppGroupStore.suiteName)!

    init() {
        rules = AppGroupStore.shared.loadRules()
        selfExempt = AppGroupStore.shared.loadSelfExemptState()
        refreshActiveStates()
        startTimer()
    }

    func requestAuthorization() async {
        await ScreenTimeService.shared.requestAuthorization()
    }

    func refreshActiveStates() {
        // Re-read from the App Group: the shield extensions capture Cactus's
        // own token while we're suspended. Every mutation on our side saves
        // immediately, so disk is the source of truth.
        selfExempt = AppGroupStore.shared.loadSelfExemptState()
        // Rules move behind our back too — the share extension appends
        // domains — so re-read before every reapply. A stale in-memory copy
        // would hide those edits and clobber them on the next save.
        rules = AppGroupStore.shared.loadRules()
        activeRuleIds = Set(rules.filter { $0.isCurrentlyActive }.map { $0.id })
        reapplyRestrictions()
    }

    func isActive(_ rule: CactusRule) -> Bool {
        activeRuleIds.contains(rule.id)
    }

    func isPaused(_ rule: CactusRule) -> Bool {
        pausedRuleIds.contains(rule.id)
    }

    func pauseEndTime(_ rule: CactusRule) -> Date? {
        pauseEndTimes[rule.id]
    }

    func saveRule(_ rule: CactusRule) {
        do {
            try DeviceActivityService.shared.scheduleRule(rule)
            rules = AppGroupStore.shared.loadRules()
            refreshActiveStates()
        } catch {
            print("Failed to schedule rule: \(error)")
        }
    }

    func deleteRule(_ rule: CactusRule) {
        pauseTasks[rule.id]?.cancel()
        pauseTasks[rule.id] = nil
        pausedRuleIds.remove(rule.id)
        pauseEndTimes.removeValue(forKey: rule.id)
        pauseStartTimes.removeValue(forKey: rule.id)
        budgetAtPauseStart.removeValue(forKey: rule.id)
        budgetDefaults.removeObject(forKey: budgetKey(rule.id))
        budgetDefaults.removeObject(forKey: budgetDayKey(rule.id))
        budgetDefaults.removeObject(forKey: breakCountKey(rule.id))
        budgetDefaults.removeObject(forKey: breakCountDayKey(rule.id))
        DeviceActivityService.shared.cancelRule(rule)
        rules = AppGroupStore.shared.loadRules()
        refreshActiveStates()
    }

    func resumeRule(_ rule: CactusRule) {
        pauseTasks[rule.id]?.cancel()
        pauseTasks[rule.id] = nil
        if let start = pauseStartTimes[rule.id], let budget = budgetAtPauseStart[rule.id] {
            let consumed = Date().timeIntervalSince(start)
            saveBudget(max(0, budget - consumed), for: rule.id)
        }
        pauseStartTimes.removeValue(forKey: rule.id)
        budgetAtPauseStart.removeValue(forKey: rule.id)
        pausedRuleIds.remove(rule.id)
        pauseEndTimes.removeValue(forKey: rule.id)
        reapplyRestrictions()
    }

    func pauseRule(_ rule: CactusRule) {
        let budget = persistedBudget(for: rule.id, max: TimeInterval(rule.breakBudgetMinutes) * 60)
        guard budget > 0 else { return }
        let now = Date()
        resetStreakIfFirstBreakToday(rule, now: now)
        incrementBreakCount(for: rule.id)
        pauseStartTimes[rule.id] = now
        budgetAtPauseStart[rule.id] = budget
        pauseEndTimes[rule.id] = now.addingTimeInterval(budget)
        pausedRuleIds.insert(rule.id)
        reapplyRestrictions()

        pauseTasks[rule.id]?.cancel()
        pauseTasks[rule.id] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(budget) * 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.pausedRuleIds.remove(rule.id)
            self.pauseEndTimes.removeValue(forKey: rule.id)
            self.pauseStartTimes.removeValue(forKey: rule.id)
            self.budgetAtPauseStart.removeValue(forKey: rule.id)
            self.saveBudget(0, for: rule.id)
            self.pauseTasks[rule.id] = nil
            self.reapplyRestrictions()
        }
    }

    /// Resets the rule's streak anchor to the start of today the first time the user
    /// breaks the rule on a given calendar day. Subsequent pauses the same day are no-ops.
    private func resetStreakIfFirstBreakToday(_ rule: CactusRule, now: Date) {
        let cal = Calendar.current
        if cal.isDate(rule.streakAnchorDate, inSameDayAs: now) { return }
        var updated = rule
        updated.streakAnchorDate = cal.startOfDay(for: now)
        AppGroupStore.shared.saveRule(updated)
        if let idx = rules.firstIndex(where: { $0.id == rule.id }) {
            rules[idx] = updated
        }
    }

    func remainingBudget(for rule: CactusRule) -> TimeInterval {
        if let start = pauseStartTimes[rule.id], let budget = budgetAtPauseStart[rule.id] {
            return max(0, budget - Date().timeIntervalSince(start))
        }
        return persistedBudget(for: rule.id, max: TimeInterval(rule.breakBudgetMinutes) * 60)
    }

    // MARK: - Graduated break friction

    /// How much friction the *next* break on this rule carries, based on how many
    /// breaks have already started today. The count resets daily, so this returns
    /// `.none` again each morning.
    func breakTier(for rule: CactusRule) -> BreakFrictionTier {
        switch breaksToday(for: rule.id) {
        case 0:  return .none
        case 1:  return .short
        default: return .full
        }
    }

    private func breakCountKey(_ id: UUID) -> String { "cactus.breakCount.\(id)" }
    private func breakCountDayKey(_ id: UUID) -> String { "cactus.breakCountDay.\(id)" }

    /// Breaks started today, or 0 if the stored count is from an earlier day.
    /// The stale-day check is what makes the counter reset daily — no scheduled job.
    private func breaksToday(for id: UUID) -> Int {
        guard budgetDefaults.string(forKey: breakCountDayKey(id)) == todayString() else { return 0 }
        return budgetDefaults.integer(forKey: breakCountKey(id))
    }

    private func incrementBreakCount(for id: UUID) {
        let next = breaksToday(for: id) + 1
        budgetDefaults.set(next, forKey: breakCountKey(id))
        budgetDefaults.set(todayString(), forKey: breakCountDayKey(id))
    }

    // MARK: - Budget persistence

    private func budgetKey(_ id: UUID) -> String { "cactus.budget.\(id)" }
    private func budgetDayKey(_ id: UUID) -> String { "cactus.budgetDay.\(id)" }

    private func persistedBudget(for id: UUID, max: TimeInterval) -> TimeInterval {
        let today = todayString()
        guard budgetDefaults.string(forKey: budgetDayKey(id)) == today,
              budgetDefaults.object(forKey: budgetKey(id)) != nil else {
            return max
        }
        return min(budgetDefaults.double(forKey: budgetKey(id)), max)
    }

    private func saveBudget(_ seconds: TimeInterval, for id: UUID) {
        budgetDefaults.set(seconds, forKey: budgetKey(id))
        budgetDefaults.set(todayString(), forKey: budgetDayKey(id))
    }

    private func todayString() -> String {
        CactusDay.stamp()
    }

    private func reapplyRestrictions() {
        ShieldPlan.compute(
            rules: rules,
            selfExempt: selfExempt,
            pausedRuleIds: pausedRuleIds
        ).apply()
    }

    private func startTimer() {
        timer = Timer.publish(every: 60, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                Task { @MainActor [weak self] in self?.refreshActiveStates() }
            }
    }
}

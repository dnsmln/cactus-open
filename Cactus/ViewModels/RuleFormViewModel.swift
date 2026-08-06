import Foundation
import FamilyControls

/// The three mutually-exclusive ways a rule can run, derived from the
/// underlying `isAlways` + `hasEndDate` flags.
enum RuleMode: Equatable {
    case alwaysBlocked  // always on, no end date
    case onSchedule     // time-block schedule
    case ruleEnds       // always on, with an end date
}

@MainActor
final class RuleFormViewModel: ObservableObject {
    @Published var name: String
    @Published var selection: FamilyActivitySelection
    /// Domains blocked by string, edited in the picker's Additional Websites
    /// screen (and appended to by the share extension).
    @Published var webDomains: [String]
    /// 18+ toggle from the Additional Websites screen.
    @Published var blocksAdultWebsites: Bool
    @Published var timeBlocks: [TimeBlock]
    @Published var breakBudgetMinutes: Int
    @Published var isAlways: Bool
    @Published var hasEndDate: Bool
    @Published var endDate: Date
    /// Hard mode (see `CactusRule.isHardMode`). Chosen with the form's Set in
    /// stone toggle — on any soft rule — and committed by the ordinary Save.
    /// One-way once saved.
    @Published var isHardMode: Bool

    let isNew: Bool
    /// True when editing a rule that has already passed its end date. Such a rule
    /// is inert; saving it re-arms a *fresh* commitment (new streak), so the form
    /// stays editable and saveable even with no other change.
    let wasExpired: Bool
    private let id: UUID
    private let createdAt: Date
    private let originalStreakAnchorDate: Date

    private let originalName: String
    private let originalWebDomains: [String]
    private let originalBlocksAdultWebsites: Bool
    let originalSelection: FamilyActivitySelection
    private let originalTimeBlocks: [TimeBlock]
    private let originalBreakBudgetMinutes: Int
    let originalIsAlways: Bool
    /// True when the rule was opened already carrying a (non-expired) end date.
    /// Such a date is a live commitment: the Ends field freezes so it can't be
    /// pulled closer, extended, or removed until the rule expires.
    let originalHasEndDate: Bool
    private let originalEndDate: Date
    /// True when the rule was opened already hard-locked (hard mode on and not
    /// expired). An expired hard rule opens with this false: expiry released
    /// the lock, and re-arming is a fresh commitment that must opt in again.
    let originalIsHardMode: Bool

    /// The shortest coherent always-on commitment: ends tomorrow (active today only).
    static var minimumEndDate: Date {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
    }

    /// The furthest out a vacation rule may end: 90 days from today.
    static var maximumEndDate: Date {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: 90, to: cal.startOfDay(for: Date())) ?? Date()
    }

    init(rule: CactusRule? = nil) {
        let r = rule ?? CactusRule()
        self.id = r.id
        self.name = r.name
        self.selection = r.selection
        self.timeBlocks = r.timeBlocks
        self.breakBudgetMinutes = r.breakBudgetMinutes
        self.createdAt = r.createdAt
        self.isAlways = rule == nil ? true : r.isAlways
        self.isNew = rule == nil
        self.wasExpired = r.isExpired
        self.originalStreakAnchorDate = r.streakAnchorDate
        self.webDomains = r.webDomains
        self.blocksAdultWebsites = r.blocksAdultWebsites
        self.originalWebDomains = r.webDomains
        self.originalBlocksAdultWebsites = r.blocksAdultWebsites
        // Expiry releases hard mode along with everything else, so an expired
        // hard rule re-opens soft and the toggle starts from off.
        self.isHardMode = r.isHardMode && !r.isExpired
        self.originalIsHardMode = r.isHardMode && !r.isExpired

        // An expired rule is being re-armed: start from a clean (toggle-off) state
        // with a fresh 7-day default rather than its stale past date.
        let cal = Calendar.current
        let defaultEnd = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: Date())) ?? Date()
        if let existing = r.endDate, !r.isExpired {
            self.hasEndDate = true
            self.endDate = existing
        } else {
            self.hasEndDate = false
            self.endDate = defaultEnd
        }

        self.originalName = r.name
        self.originalSelection = r.selection
        self.originalTimeBlocks = r.timeBlocks
        self.originalBreakBudgetMinutes = r.breakBudgetMinutes
        self.originalIsAlways = r.isAlways
        self.originalHasEndDate = (r.endDate != nil && !r.isExpired)
        self.originalEndDate = (r.endDate != nil && !r.isExpired) ? r.endDate! : defaultEnd
    }

    /// Current mode, mapped from the underlying flags. Setting it keeps the
    /// flags coherent (e.g. entering `.ruleEnds` seeds a default end date).
    var mode: RuleMode {
        get {
            if !isAlways { return .onSchedule }
            return hasEndDate ? .ruleEnds : .alwaysBlocked
        }
        set {
            switch newValue {
            case .alwaysBlocked:
                isAlways = true
                hasEndDate = false
            case .onSchedule:
                isAlways = false
            case .ruleEnds:
                isAlways = true
                if !hasEndDate {
                    let cal = Calendar.current
                    endDate = cal.date(byAdding: .day, value: 30, to: cal.startOfDay(for: Date())) ?? endDate
                    hasEndDate = true
                }
            }
        }
    }

    var isDirty: Bool {
        name != originalName ||
        selection != originalSelection ||
        Set(webDomains) != Set(originalWebDomains) ||
        blocksAdultWebsites != originalBlocksAdultWebsites ||
        timeBlocks != originalTimeBlocks ||
        breakBudgetMinutes != originalBreakBudgetMinutes ||
        isAlways != originalIsAlways ||
        hasEndDate != originalHasEndDate ||
        (hasEndDate && endDate != originalEndDate) ||
        isHardMode != originalIsHardMode
    }

    var canSave: Bool {
        let hasContent = !selection.applicationTokens.isEmpty
            || !selection.webDomainTokens.isEmpty
            || !selection.categoryTokens.isEmpty
            || !webDomains.isEmpty
            || blocksAdultWebsites
        if isAlways { return hasContent }
        let hasActiveDays = timeBlocks.contains { !$0.activeDays.isEmpty }
        let allBlocksLongEnough = timeBlocks.allSatisfy(Self.meetsMinimumInterval)
        return hasContent && hasActiveDays && allBlocksLongEnough
    }

    // Apple's DeviceActivity framework rejects schedules shorter than 15 min
    // with `intervalTooShort`. Enforce the floor in the form so saves don't
    // silently fail downstream.
    static let minimumIntervalMinutes = 15

    static func meetsMinimumInterval(_ block: TimeBlock) -> Bool {
        intervalMinutes(block) >= minimumIntervalMinutes
    }

    static func intervalMinutes(_ block: TimeBlock) -> Int {
        let start = (block.startTime.hour ?? 0) * 60 + (block.startTime.minute ?? 0)
        let end   = (block.endTime.hour   ?? 0) * 60 + (block.endTime.minute   ?? 0)
        if end > start { return end - start }
        // Overnight window or same-time (treated as 24h wrap).
        return (24 * 60) - start + end
    }

    func addTimeBlock() {
        timeBlocks.append(TimeBlock())
    }

    func removeTimeBlock(at index: Int) {
        guard timeBlocks.count > 1 else { return }
        timeBlocks.remove(at: index)
    }

    func buildRule() -> CactusRule {
        CactusRule(
            id: id,
            name: name,
            selection: selection,
            webDomains: webDomains,
            blocksAdultWebsites: blocksAdultWebsites,
            timeBlocks: timeBlocks,
            breakBudgetMinutes: breakBudgetMinutes,
            createdAt: createdAt,
            isAlways: isAlways,
            // Re-arming an expired rule starts a fresh streak; otherwise preserve it.
            streakAnchorDate: wasExpired ? Date() : originalStreakAnchorDate,
            // The end date is mode-agnostic — a scheduled rule keeps it just like an
            // always-on one.
            endDate: hasEndDate ? endDate : nil,
            isHardMode: isHardMode
        )
    }
}

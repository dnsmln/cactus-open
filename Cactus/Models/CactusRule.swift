import Foundation
import FamilyControls
import ManagedSettings

struct TimeBlock: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var activeDays: Set<Weekday>
    var startTime: DateComponents
    var endTime: DateComponents

    init(
        id: UUID = UUID(),
        activeDays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday],
        startTime: DateComponents = DateComponents(hour: 7, minute: 0),
        endTime: DateComponents = DateComponents(hour: 19, minute: 0)
    ) {
        self.id = id
        self.activeDays = activeDays
        self.startTime = startTime
        self.endTime = endTime
    }

    /// Returns the consecutive run of active days containing `day`, or nil.
    func consecutiveGroup(containing day: Weekday) -> (first: Weekday, last: Weekday, count: Int)? {
        guard activeDays.contains(day) else { return nil }
        var first = day
        var steps = 0
        while steps < 6, activeDays.contains(first.previous) {
            first = first.previous
            steps += 1
        }
        var last = first
        var count = 1
        while count < 7, activeDays.contains(last.next) {
            last = last.next
            count += 1
        }
        return (first, last, count)
    }

    var isCurrentlyActive: Bool {
        let now = Date()
        let calendar = Calendar.current
        let current = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let start = (startTime.hour ?? 0) * 60 + (startTime.minute ?? 0)
        let end   = (endTime.hour   ?? 0) * 60 + (endTime.minute   ?? 0)
        guard let today = Weekday(rawValue: calendar.component(.weekday, from: now)) else { return false }

        if start < end {
            return activeDays.contains(today) && current >= start && current < end
        }

        // Overnight window
        if let group = consecutiveGroup(containing: today) {
            if group.count >= 7 { return true }
            if group.count == 1 {
                return current >= start || current < end
            }
            if today == group.first { return current >= start }
            if today == group.last  { return current < end }
            return true
        }

        if let group = consecutiveGroup(containing: today.previous), group.count == 1 {
            return current < end
        }

        return false
    }

    /// Human-readable string like "unlocks at 6:55 PM" for this block, or nil if not active.
    var availableAgainDescription: String? {
        guard isCurrentlyActive else { return nil }
        let now = Date()
        let calendar = Calendar.current
        let current = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let start = (startTime.hour ?? 0) * 60 + (startTime.minute ?? 0)
        let end   = (endTime.hour   ?? 0) * 60 + (endTime.minute   ?? 0)
        guard let today = Weekday(rawValue: calendar.component(.weekday, from: now)) else { return nil }

        let daysUntilEnd: Int
        if start < end {
            daysUntilEnd = 0
        } else if let group = consecutiveGroup(containing: today) {
            if group.count == 1 {
                daysUntilEnd = current >= start ? 1 : 0
            } else if today == group.last {
                daysUntilEnd = 0
            } else {
                var d = 0
                var day = today
                while day != group.last { day = day.next; d += 1 }
                daysUntilEnd = d
            }
        } else {
            daysUntilEnd = 0
        }

        let timeFmt = DateFormatter()
        timeFmt.dateFormat = "h:mm a"
        guard let sample = calendar.date(bySettingHour: endTime.hour ?? 0,
                                         minute: endTime.minute ?? 0,
                                         second: 0, of: now) else { return nil }
        let timeStr = timeFmt.string(from: sample)

        switch daysUntilEnd {
        case 0:  return "unlocks at \(timeStr)"
        case 1:  return "unlocks tomorrow at \(timeStr)"
        default:
            var day = today
            for _ in 0..<daysUntilEnd { day = day.next }
            return "unlocks \(day.displayName) at \(timeStr)"
        }
    }
}

struct CactusRule: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var selection: FamilyActivitySelection
    /// Websites blocked by plain domain string ("youtube.com"), added from the
    /// share extension or the picker's Additional Websites screen. Unlike
    /// `selection.webDomainTokens` these aren't opaque picker tokens, so
    /// enforcement routes them through the web-content filter
    /// (`webContent.blockedByFilter`) rather than the shield.
    var webDomains: [String]
    /// Adds Apple's automatic adult-content filter (`FilterPolicy.auto`) to
    /// this rule's blocking. Set from the Additional Websites screen.
    var blocksAdultWebsites: Bool
    var timeBlocks: [TimeBlock]
    var breakBudgetMinutes: Int
    var createdAt: Date
    var isAlways: Bool
    var streakAnchorDate: Date
    /// Always-on only: the rule goes inert at the end of this calendar day.
    /// nil means the rule is permanent.
    var endDate: Date?
    /// Hard mode welds the rule shut: while it's live (not expired) the rule
    /// can't be edited or deleted from the app — only added to, exactly like
    /// an active rule. Turning it on is one-way; the only release is the
    /// rule's own end date passing. Breaks are untouched: the budget saved
    /// with the rule keeps working. Enforcement doesn't change either — this
    /// flag only hardens the editing UI.
    var isHardMode: Bool

    init(
        id: UUID = UUID(),
        name: String = "",
        selection: FamilyActivitySelection = FamilyActivitySelection(),
        webDomains: [String] = [],
        blocksAdultWebsites: Bool = false,
        timeBlocks: [TimeBlock] = [TimeBlock()],
        breakBudgetMinutes: Int = 2,
        createdAt: Date = Date(),
        isAlways: Bool = false,
        streakAnchorDate: Date? = nil,
        endDate: Date? = nil,
        isHardMode: Bool = false
    ) {
        self.id = id
        self.name = name
        self.selection = selection
        self.webDomains = webDomains
        self.blocksAdultWebsites = blocksAdultWebsites
        self.timeBlocks = timeBlocks
        self.breakBudgetMinutes = breakBudgetMinutes
        self.createdAt = createdAt
        self.isAlways = isAlways
        self.streakAnchorDate = streakAnchorDate ?? createdAt
        self.endDate = endDate
        self.isHardMode = isHardMode
    }

    // Migration: old rules have flat activeDays/startTime/endTime, new rules have timeBlocks
    enum CodingKeys: String, CodingKey {
        case id, name, selection, webDomains, blocksAdultWebsites, timeBlocks, breakBudgetMinutes, createdAt, isAlways, streakAnchorDate, endDate, isHardMode
        // Legacy keys
        case activeDays, startTime, endTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id                 = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name               = (try? c.decode(String.self, forKey: .name)) ?? ""
        selection          = try c.decode(FamilyActivitySelection.self, forKey: .selection)
        webDomains         = (try? c.decode([String].self, forKey: .webDomains)) ?? []
        blocksAdultWebsites = (try? c.decode(Bool.self, forKey: .blocksAdultWebsites)) ?? false
        breakBudgetMinutes = (try? c.decode(Int.self, forKey: .breakBudgetMinutes)) ?? 2 // keep in sync with the init default
        createdAt          = try c.decode(Date.self, forKey: .createdAt)
        isAlways           = (try? c.decode(Bool.self, forKey: .isAlways)) ?? false
        streakAnchorDate   = (try? c.decode(Date.self, forKey: .streakAnchorDate)) ?? createdAt
        endDate            = try? c.decode(Date.self, forKey: .endDate)
        isHardMode         = (try? c.decode(Bool.self, forKey: .isHardMode)) ?? false

        if let blocks = try? c.decode([TimeBlock].self, forKey: .timeBlocks) {
            timeBlocks = blocks
        } else {
            // Migrate from legacy flat format
            let days = try c.decode(Set<Weekday>.self, forKey: .activeDays)
            let start = try c.decode(DateComponents.self, forKey: .startTime)
            let end = try c.decode(DateComponents.self, forKey: .endTime)
            timeBlocks = [TimeBlock(activeDays: days, startTime: start, endTime: end)]
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(selection, forKey: .selection)
        try c.encode(webDomains, forKey: .webDomains)
        try c.encode(blocksAdultWebsites, forKey: .blocksAdultWebsites)
        try c.encode(timeBlocks, forKey: .timeBlocks)
        try c.encode(breakBudgetMinutes, forKey: .breakBudgetMinutes)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(isAlways, forKey: .isAlways)
        try c.encode(streakAnchorDate, forKey: .streakAnchorDate)
        try c.encodeIfPresent(endDate, forKey: .endDate)
        try c.encode(isHardMode, forKey: .isHardMode)
    }

    /// Whole calendar days since the streak was last broken (a pause).
    var streakDays: Int {
        let cal = Calendar.current
        let anchor = cal.startOfDay(for: streakAnchorDate)
        let today  = cal.startOfDay(for: Date())
        return max(0, cal.dateComponents([.day], from: anchor, to: today).day ?? 0)
    }

    /// A rule with an end date goes inert at the start of `endDate`'s calendar day
    /// — i.e. it ends *on* the chosen date, and the last fully active day is the one
    /// before it. The end date is a mode-agnostic parameter: an always-on rule ends
    /// its continuous block, a scheduled rule stops running its schedule.
    /// Always false for a rule with no end date (permanent, whatever the mode).
    var isExpired: Bool {
        guard let endDate else { return false }
        let cal = Calendar.current
        return cal.startOfDay(for: Date()) >= cal.startOfDay(for: endDate)
    }

    /// Always-on with no end date: blocks forever. Distinct from an end-dated rule,
    /// which goes inert once `isExpired`.
    var isPermanent: Bool { isAlways && endDate == nil }

    /// Whether Hard mode is binding right now. Expiry is the one release
    /// valve: an expired rule is inert and re-arms as a fresh commitment, so
    /// a passed end date unlocks a hard rule the same way it unlocks
    /// everything else about it.
    var isHardLocked: Bool { isHardMode && !isExpired }

    var isCurrentlyActive: Bool {
        if isExpired { return false }
        if isAlways { return true }
        return timeBlocks.contains { $0.isCurrentlyActive }
    }

    var availableAgainDescription: String? {
        if isAlways {
            // An always-on rule with an end date unlocks at the start of that date.
            // Mirror the scheduled-rule phrasing: "unlocks tomorrow", "unlocks
            // Friday", "unlocks Aug 21". Permanent rules (no end date) and
            // already-expired rules report nothing.
            guard let endDate, isCurrentlyActive else { return nil }
            let cal = Calendar.current
            let days = cal.dateComponents([.day],
                                          from: cal.startOfDay(for: Date()),
                                          to: cal.startOfDay(for: endDate)).day ?? 0
            let fmt = DateFormatter()
            switch days {
            case ...0: return nil
            case 1:    return "unlocks tomorrow"
            case 2...6:
                fmt.dateFormat = "EEEE"
            default:
                fmt.dateFormat = "MMM d"
            }
            return "unlocks \(fmt.string(from: endDate))"
        }
        // Return the description from the first currently-active block
        for block in timeBlocks {
            if let desc = block.availableAgainDescription {
                return desc
            }
        }
        return nil
    }

    /// The Date when the currently active block will end, or nil if no block is active.
    var nextBlockEndDate: Date? {
        if isAlways { return nil }
        guard let block = timeBlocks.first(where: { $0.isCurrentlyActive }) else { return nil }
        let calendar = Calendar.current
        let now = Date()
        let current = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let start = (block.startTime.hour ?? 0) * 60 + (block.startTime.minute ?? 0)
        let end   = (block.endTime.hour   ?? 0) * 60 + (block.endTime.minute   ?? 0)

        var daysUntilEnd = 0
        if start >= end, let today = Weekday(rawValue: calendar.component(.weekday, from: now)) {
            if let group = block.consecutiveGroup(containing: today) {
                if group.count == 1 {
                    daysUntilEnd = current >= start ? 1 : 0
                } else if today != group.last {
                    var d = 0; var day = today
                    while day != group.last { day = day.next; d += 1 }
                    daysUntilEnd = d
                }
            }
        }

        guard var endDate = calendar.date(
            bySettingHour: block.endTime.hour ?? 0,
            minute: block.endTime.minute ?? 0,
            second: 0, of: now
        ) else { return nil }
        if daysUntilEnd > 0 {
            endDate = calendar.date(byAdding: .day, value: daysUntilEnd, to: endDate) ?? endDate
        }
        return endDate
    }

    /// The Date when the next block will start, or nil if none is scheduled within a week.
    var nextBlockStartDate: Date? {
        if isAlways { return nil }
        let calendar = Calendar.current
        let now = Date()
        let currentMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        for dayOffset in 0..<7 {
            guard let checkDate = calendar.date(byAdding: .day, value: dayOffset, to: now),
                  let checkWeekday = Weekday(rawValue: calendar.component(.weekday, from: checkDate))
            else { continue }

            // Pick the earliest-starting eligible block on this day
            let candidates = timeBlocks
                .filter { $0.activeDays.contains(checkWeekday) }
                .compactMap { block -> Date? in
                    let startMinutes = (block.startTime.hour ?? 0) * 60 + (block.startTime.minute ?? 0)
                    if dayOffset == 0 && startMinutes <= currentMinutes { return nil }
                    return calendar.date(
                        bySettingHour: block.startTime.hour ?? 0,
                        minute: block.startTime.minute ?? 0,
                        second: 0, of: checkDate
                    )
                }
                .sorted()

            if let earliest = candidates.first { return earliest }
        }
        return nil
    }
}

enum Weekday: Int, Codable, CaseIterable, Hashable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    var next: Weekday     { Weekday(rawValue: rawValue % 7 + 1)! }
    var previous: Weekday { Weekday(rawValue: (rawValue + 5) % 7 + 1)! }

    var displayName: String { Calendar.current.weekdaySymbols[rawValue - 1] }
    var shortName: String   { Calendar.current.shortWeekdaySymbols[rawValue - 1] }
    var letter: String      { String(Calendar.current.veryShortWeekdaySymbols[rawValue - 1]) }

    static let displayOrder: [Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
}

extension CactusRule {
    /// The web-content policy for a set of active rules. String domains ride
    /// the web-content filter (they aren't shieldable tokens — see
    /// ScreenTimeService): `.auto` blocks the domains *and* turns on Apple's
    /// adult-content filter, `.specific` blocks just the domains, nil leaves
    /// web content alone. Shared by the app, the monitor extension, and the
    /// share extension so the three appliers can't drift.
    static func webContentPolicy(blocksAdult: Bool, domains: Set<WebDomain>) -> WebContentSettings.FilterPolicy? {
        if blocksAdult { return .auto(domains, except: []) }
        return domains.isEmpty ? nil : .specific(domains)
    }
}

/// Shared DeviceActivity naming scheme. The main app builds these names when
/// registering schedules ([DeviceActivityService.swift]); the monitor extension
/// parses them back. Living in a file compiled into every target keeps the
/// writer and the parser from silently drifting apart.
enum CactusActivityNaming {
    // These two only have to be stable and unique to the app — DeviceActivity
    // never checks them against a bundle ID. Don't derive them from
    // `Bundle.main`: an extension's bundle ID differs from the app's, and the
    // writer and the parser would stop agreeing on the name.
    static let rulePrefix = "com.example.cactus.rule."

    /// Extracts the rule UUID from an activity name. Handles all three formats:
    /// `<prefix><uuid>` (legacy), `<prefix><uuid>.block.<blockUUID>`, and
    /// `<prefix><uuid>.always` — a UUID string never contains a dot, so
    /// everything before the first dot after the prefix is the rule id.
    static func ruleId(fromActivityName raw: String) -> UUID? {
        guard raw.hasPrefix(rulePrefix) else { return nil }
        let afterPrefix = raw.dropFirst(rulePrefix.count)
        if let dot = afterPrefix.firstIndex(of: ".") {
            return UUID(uuidString: String(afterPrefix[..<dot]))
        }
        return UUID(uuidString: String(afterPrefix))
    }
}

import FamilyControls
import Foundation

/// Single source of truth for in-app copy.
/// Edit a string here and it changes everywhere it's used.
enum Copy {

    // MARK: - Brand

    static let appName = "Cactus"

    // MARK: - Empty state
    //
    // What home says before the first rule exists. There is no welcome screen
    // in front of it: the card *is* the first run, and its button is where the
    // Screen Time permission gets asked for.

    enum EmptyState {
        static let title = "Nothing blocked yet"
        static let body  = "Pick the apps and sites that pull at you, then the hours they should be gone."
        static let cta   = "Set your first rule"
    }

    // MARK: - Typed quotes
    //
    // Powers the escalating friction on breaks: the user has to type the line
    // back before the break starts.
    //
    // Each entry has a split point: `short` is the opening of the line and reads
    // as a complete-ish phrase; `full` is the whole thought. The break tier
    // decides which one is asked for — nothing on the first break of the day,
    // `short` on the second, `full` on the third and after.
    //
    // ADD YOUR OWN — one generic line ships here. Keep each `full` under about
    // fifteen words: every character of it gets typed on a phone keyboard by
    // someone who is already impatient. `author` is displayed under the quote
    // and never typed; leave it empty and no credit line is drawn. If you add
    // borrowed lines, check that you have the right to ship them — quoting a
    // living author in a product is not automatically fair use.

    struct GradedQuote {
        let short: String
        let full: String
        let author: String
    }

    static let quotesLong: [GradedQuote] = [
        GradedQuote(short: "The hour is yours",
                    full: "The hour is yours, spend it on purpose",
                    author: ""),
    ]

    // MARK: - Quote confirmation sheet

    enum QuoteConfirm {
        static let unlockPrompt       = "start a break"
        static let deletePrompt       = "delete this rule"

        static func instruction(_ promptText: String) -> String {
            "Repeat the following to \(promptText)"
        }

        static let error = "Not exactly the quote, try again"
    }

    // MARK: - Shield (lock screen shown over blocked apps/sites)

    enum Shield {
        /// Fallback when the OS doesn't give us an app/domain name.
        static let unknownAppLabel = "This"

        /// Used when no active rule reports an "available again" time.
        static func blocked(_ appLabel: String) -> String {
            "\(appLabel) is blocked."
        }

        /// Used when an active rule reports availability (e.g. "available at 7:00 PM").
        static func availability(_ appLabel: String, _ availability: String) -> String {
            "\(appLabel) \(availability)."
        }

        static let closeButton = "Close"
    }

    // MARK: - Share extension (Safari share sheet → add a website to a rule)

    enum ShareExtension {
        static let title         = "Block website"
        static let unnamedRule   = "Unnamed rule"
        static let noRules       = "No rules yet. Create one in Cactus first."
        static let noURL         = "Nothing to block here. Share a website from Safari."
        static let removalFooter = "Tap a checked rule to remove this website from it. Removal locks while the rule is running."
    }

    // MARK: - Additional websites (picker's 18+ / custom-domain modal)

    enum AdditionalWebsites {
        static func title(_ count: Int) -> String { "Additional Websites (\(count))" }
        /// The Adult row lives inside the Provided Websites card (top row),
        /// not under a section of its own.
        static let adultTitle      = "Adult"
        static let adultSubtitle   = "Block adult websites"
        static let providedSection = "Provided Websites"
        static let customSection   = "Custom Websites"
        static let addNewWebsite   = "Add New Website"
        static func websitesCount(_ n: Int) -> String { "\(n) websites" }
    }

    // MARK: - First-rule flow
    //
    // Three-step guided build (apps → mode + schedule → daily breaks), opened
    // from home's empty-state card. See `FirstRuleOnboardingFlow.swift`.

    enum FirstRule {
        // Step 1 — apps picker
        static let appsStepTitle       = "Pick what to block"
        static let appsStepDescription = "Choose the apps, sites or categories that pull your attention. You can always add more later."
        // Step 2 — mode + schedule
        static let modeStepTitle       = "Set blocking schedule"
        static let modeStepDescription = "No rush here. Schedule changes are locked once the rule is running."

        // Step 3 — daily breaks wheel
        // The title for this step reuses `Copy.dailyBreaksCardHeader`.
        static let budgetStepDescription = "Going all-in works, but we recommend starting gentler."
        static let budgetSwiperSubtitle  = "minutes per day"
    }

    // MARK: - Hard mode ("Set in stone")
    //
    // Hard mode welds a rule shut: while it's live it can't be edited or
    // deleted — only added to, like an active rule. The one release is the
    // rule's own end date passing. Breaks keep working as the rule set them.
    // The user-facing name is "Set in stone"; `HardMode` stays the internal
    // name throughout the code and docs. The whole surface is one toggle card
    // on the rule form — flip it, save, done; no menu, no confirmation sheet.

    enum HardMode {
        /// Card header for the toggle card, present on every rule form except
        /// first-rule onboarding (which builds its own steps).
        static let cardHeader = "Set in stone"
        /// Under the toggle while it's off: the plain consequence.
        static let toggleHintOff = "Once saved, you'll have no way out"
        /// The single line once the toggle is on but unsaved — a send-off,
        /// not a warning title; the warm orange card carries the weight. A
        /// saved hard rule's faded card shows no hint at all.
        static let toggleHintOn = "Whoa! Look at you, good luck out there"
    }

    // MARK: - Education sheets

    enum Education {
        // Titles
        static let firstRuleTitle                = "Rule #1"
        static let firstPauseTitle               = "On the clock"
        static let firstResumeTitle              = "Back in effect"
        static let cannotRemoveFromActiveTitle   = "Addition only"
        static let unsavedActiveRuleChangesTitle = "Heads up"

        // Bodies
        static let firstRuleBody                = "You can always add more to block. Everything else unlocks when the rule is inactive."
        static let firstResumeBody              = "Break over. The rule's back on."
        static let cannotRemoveFromActiveBody   = "You can add to this rule, but removing waits until it's inactive."
        static let unsavedActiveRuleChangesBody = "You added to this rule but haven't saved the changes yet."

        // Dynamic
        static func firstPauseBody(minutes: Int) -> String {
            "Your break ends in \(minutes == 1 ? "1 minute" : "\(minutes) minutes"). The rule comes back on its own."
        }

        // Buttons
        static let dismissDefault   = "Ok, got it"
        static let saveChanges      = "Save changes"
        static let discardChanges   = "Discard changes"
    }

    // MARK: - Card headers

    static let appsAndWebsitesCardHeader  = "Apps, Sites & Categories"
    static let blockingScheduleCardHeader = "Blocking schedule"
    static let dailyBreaksCardHeader      = "Daily break"

    // MARK: - Buttons

    // Generic
    static let saveButton  = "Save"
    static let nextButton  = "Next"
    static let doneButton  = "Done"
    static let clearButton = "Clear"

    // Rule form
    static let chooseWhatToBlockButton  = "Pick what to block"
    static let addAnotherScheduleButton = "Add another schedule"
    static let deleteRuleButton         = "Delete rule"
    // Break controls share one vocabulary: "Take a break" to start, "Stop break"
    // to end — both rendered as "Verb · m:ss" wherever a countdown is shown.
    static func takeABreakButton(minutes: Int, seconds: Int) -> String {
        String(format: "Take a break · %d:%02d", minutes, seconds)
    }
    static let stopBreakButton          = "Stop break"
    static func stopBreakButton(minutes: Int, seconds: Int) -> String {
        String(format: "Stop break · %d:%02d", minutes, seconds)
    }

    // Support
    /// Subject line on the support mail opened by the home-screen quick action.
    static let contactSubject = "Not working for you?"

    // MARK: - Schedule / time pickers

    static let startTimeTitle     = "Start Time"
    static let endTimeTitle       = "End Time"
    static let timeRangeSeparator = "→"
    /// Schedule text shared by the home card's bottom row and the share
    /// extension's rule subtitles.
    static let everyDayLabel          = "Every day"
    static let multipleSchedulesLabel = "Multiple schedules"
    static func minimumIntervalError(minutes: Int) -> String {
        "Must be at least \(minutes) minutes long"
    }

    // MARK: - Mode choice (always blocked / on schedule / rule ends)

    static let alwaysOnModeTitle  = "Always on"
    static let scheduledModeTitle = "Time of day"
    static let ruleEndsModeTitle  = "Vacation mode"

    /// Subtitles shown under each mode title in the first-rule onboarding selector.
    static let alwaysOnModeSubtitle  = "No schedule, no off-days"
    static let ruleEndsModeSubtitle  = "Block for a few days"
    static let scheduledModeSubtitle = "Only during the hours you pick"

    // MARK: - End date (always-on only)

    enum EndDate {
        /// Static card header — the chips carry the state ("Never" is the
        /// no-end-date default).
        static let title = "Rule ends"
        /// Read-only summary header on a saved end-dated rule: the one place
        /// the resolved date still lives in a title.
        static func titleEnds(_ date: String) -> String { "Rule ends \(date)" }

        /// Chip labels. "Never" is the no-end-date (permanent) option,
        /// selected by default on a fresh rule.
        static let never        = "Never"
        static let preset5      = "5 days"
        static let preset10     = "10 days"
        /// Label for the calendar chip; once a date is picked the chip shows
        /// the date itself instead.
        static let specificDate = "Choose end date"

        /// Home card status for an active always-on rule that has an end date.
        static func activeUntil(_ date: String) -> String { "Until \(date)" }

        /// Home card status for a rule-ends rule: days remaining (inclusive of today).
        static func daysLeft(_ days: Int) -> String {
            days == 1 ? "1 day left" : "\(days) days left"
        }

        /// Home card status for an expired (inert) rule.
        static func ended(_ date: String) -> String { "Ended \(date)" }
    }
}

// MARK: - Rule display summaries
//
// Copy assembled from rule state, shared by the main app and the share
// extension (this file is compiled into both — CactusRule.swift alone isn't
// enough, because these reuse strings like `alwaysOnModeTitle` above).

/// Returns display parts for a FamilyActivitySelection — one entry per non-empty bucket,
/// ordered: websites, apps, categories. Used to render RuleCardPills consistently.
/// String-domain blocks (share extension / Additional Websites) count into the
/// Websites bucket alongside the picker's tokens.
/// One entry per kind of thing a rule blocks, preformatted in both widths:
/// `full` ("2 Websites") for single-part rows and text summaries, `compact`
/// ("2") for the multi-part icon rows. With the 18+ filter on, the site count
/// wears a trailing "+" — "2+ Websites" — Apple's adult filter blocks an
/// uncounted set on top of the listed domains, so the number stays honest and
/// the plus carries the rest. The part exists even with zero listed sites
/// then ("0+ Websites"), so a filter-only rule never reads as blocking
/// nothing.
func selectionPillsParts(_ selection: FamilyActivitySelection, webDomains: [String] = [], blocksAdult: Bool = false) -> [(icon: String, full: String, compact: String)] {
    var parts: [(String, String, String)] = []
    let siteCount = selection.webDomainTokens.count + webDomains.count
    if siteCount > 0 || blocksAdult {
        let n = blocksAdult ? "\(siteCount)+" : "\(siteCount)"
        // "+" means "more than the number shown", so it always pluralizes.
        let noun = (siteCount == 1 && !blocksAdult) ? "Website" : "Websites"
        parts.append(("safari.fill", "\(n) \(noun)", n))
    }
    let appCount = selection.applicationTokens.count
    if appCount > 0 {
        parts.append(("square.grid.2x2.fill", "\(appCount) \(appCount == 1 ? "App" : "Apps")", "\(appCount)"))
    }
    let catCount = selection.categoryTokens.count
    if catCount > 0 {
        parts.append(("folder.fill", "\(catCount) \(catCount == 1 ? "Category" : "Categories")", "\(catCount)"))
    }
    return parts
}

extension DateComponents {
    /// Formats hour/minute components as a locale-aware short time string (e.g. "7:00 AM").
    func formattedTime() -> String {
        let date = Calendar.current.date(from: self) ?? Date()
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: date)
    }
}

extension CactusRule {
    /// Plain-text form of the unnamed rule's home-card identity — "1 Website · 2 Apps".
    /// Empty when nothing is selected.
    var selectionSummary: String {
        selectionPillsParts(selection, webDomains: webDomains, blocksAdult: blocksAdultWebsites)
            .map(\.full)
            .joined(separator: " · ")
    }

    /// One-line schedule identity — "Always on", "Every day, 7:00 AM → 7:00 PM",
    /// "Mon – Fri, 9:00 AM → 5:00 PM". Follows the home card's bottom-row rules:
    /// blocks that share their days list every time range; blocks that disagree
    /// collapse to "Multiple schedules".
    var scheduleSummary: String {
        if isAlways { return Copy.alwaysOnModeTitle }
        guard let first = timeBlocks.first else { return "" }
        guard timeBlocks.dropFirst().allSatisfy({ $0.activeDays == first.activeDays }) else {
            return Copy.multipleSchedulesLabel
        }
        let times = timeBlocks
            .map { "\($0.startTime.formattedTime()) \(Copy.timeRangeSeparator) \($0.endTime.formattedTime())" }
            .joined(separator: ", ")
        let days = Self.daysSummary(first)
        return days.isEmpty ? times : "\(days), \(times)"
    }

    /// "Every day", a consecutive run as "Mon – Fri" (wrap-around included,
    /// e.g. "Sat – Mon"), anything else as "Mon, Wed, Fri".
    private static func daysSummary(_ block: TimeBlock) -> String {
        let days = block.activeDays
        if days.count == 7 { return Copy.everyDayLabel }
        guard let anchor = days.first else { return "" }
        if days.count > 2, let group = block.consecutiveGroup(containing: anchor), group.count == days.count {
            return "\(group.first.shortName) – \(group.last.shortName)"
        }
        return Weekday.displayOrder.filter(days.contains).map(\.shortName).joined(separator: ", ")
    }
}

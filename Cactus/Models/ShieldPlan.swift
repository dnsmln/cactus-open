import Foundation
import FamilyControls
import ManagedSettings

// Compiled into every target (like CactusRule and AppGroupStore) so the main
// app and the monitor extension compute the shield the same way. Before this
// type existed the union-of-active-rules logic lived in two near-copies.

/// Day stamp used by every read-time daily reset (break budgets, break
/// counts). Pinned to Gregorian: with `Calendar.current`, a device switched to
/// a non-Gregorian calendar would change the stamp and silently reset
/// everything. Local timezone is intentional — resets track the user's
/// midnight.
enum CactusDay {
    static func stamp(for date: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone.current
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
}

/// Cactus's own ApplicationTokens, stored once in the App Group (not per rule —
/// the one place Cactus departs from its per-rule storage convention, because
/// what it holds is global).
///
/// The app can never mint its own token: tokens only exist by way of a picker
/// or a Screen Time callback. The shield extensions get one handed to them the
/// first time iOS asks them to cover Cactus itself, and stash it here. Every
/// plan then subtracts it — see `CactusSelfProtection`.
struct SelfExemptState: Codable {
    var applications: Set<ApplicationToken> = []

    // Field-tolerant decoding: a missing key (state written by an older build)
    // must not throw the whole state away.
    enum CodingKeys: String, CodingKey { case applications }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        applications = (try? c.decode(Set<ApplicationToken>.self, forKey: .applications)) ?? []
    }
}

/// The one place shield contents are computed. Every ManagedSettings write —
/// from the app or the monitor extension — goes through `compute` + `apply`.
struct ShieldPlan {
    let applications: Set<ApplicationToken>
    let webDomains: Set<WebDomainToken>
    let categories: Set<ActivityCategoryToken>
    /// Holes punched through *category* shields. Subtracting an app token from
    /// `applications` frees an individually-selected app, but an app blocked
    /// via its category is untouched by that — the category policy's own
    /// `except:` list is the only way through.
    let categoryExceptApps: Set<ApplicationToken>
    let categoryExceptWebs: Set<WebDomainToken>
    /// Sites typed by hand or sent in from the share extension. These are
    /// plain strings, not shieldable tokens, so they ride the web-content
    /// filter rather than the shield — as does `blocksAdultWebsites`, which
    /// layers Apple's own adult filter on top. `CactusRule.webContentPolicy`
    /// owns the case table.
    let blockedDomains: Set<WebDomain>
    let blocksAdultWebsites: Bool

    /// The union of currently-active, un-paused rules, minus Cactus itself.
    static func compute(
        rules: [CactusRule],
        selfExempt: SelfExemptState,
        pausedRuleIds: Set<UUID> = []
    ) -> ShieldPlan {
        var apps = Set<ApplicationToken>()
        var webs = Set<WebDomainToken>()
        var cats = Set<ActivityCategoryToken>()
        var domains = Set<WebDomain>()
        var blocksAdult = false

        for rule in rules where rule.isCurrentlyActive && !pausedRuleIds.contains(rule.id) {
            apps.formUnion(rule.selection.applicationTokens)
            webs.formUnion(rule.selection.webDomainTokens)
            cats.formUnion(rule.selection.categoryTokens)
            domains.formUnion(rule.webDomains.map { WebDomain(domain: $0) })
            blocksAdult = blocksAdult || rule.blocksAdultWebsites
        }
        apps.subtract(selfExempt.applications)

        return ShieldPlan(
            applications: apps,
            webDomains: webs,
            categories: cats,
            categoryExceptApps: selfExempt.applications,
            categoryExceptWebs: [],
            blockedDomains: domains,
            blocksAdultWebsites: blocksAdult
        )
    }

    /// Writes the plan to ManagedSettings. Empty sets clear their slot, so an
    /// all-empty plan is equivalent to removing every restriction.
    func apply(to store: ManagedSettingsStore = ManagedSettingsStore()) {
        store.shield.applications = applications.isEmpty ? nil : applications
        store.shield.applicationCategories = categories.isEmpty
            ? nil : .specific(categories, except: categoryExceptApps)
        store.shield.webDomains = webDomains.isEmpty ? nil : webDomains
        store.shield.webDomainCategories = categories.isEmpty
            ? nil : .specific(categories, except: categoryExceptWebs)
        store.webContent.blockedByFilter = CactusRule.webContentPolicy(
            blocksAdult: blocksAdultWebsites,
            domains: blockedDomains
        )
    }
}

/// Keeps Cactus itself out of its own shield — nothing stops a user picking
/// Cactus in the app picker, and a rule that shields the app hides the only
/// screen where that rule can be lifted.
///
/// The main app can never learn its own ApplicationToken directly, but the
/// shield extensions receive the real bundle identifier and token of whatever
/// they're covering — so the first time a shield is ever asked to cover
/// Cactus, they capture the token here, exempt it, and rewrite the shield.
/// The shield that frame draws is blank; the next open goes straight through.
enum CactusSelfProtection {
    /// CHANGE ME — your main app's bundle IDs, exactly as set in `project.yml`.
    /// Get this wrong and the app can shield itself out of existence: the user
    /// is locked out of the one place the rule can be lifted.
    ///
    /// Both build variants are listed, so a Release rule can't lock out the Dev
    /// build on a development device (they share a phone, not an App Group).
    /// These are the *app's* IDs, never an extension's.
    static let protectedBundleIDs: Set<String> = [
        "com.example.cactus",
        "com.example.cactus.dev",
    ]

    /// Call from a shield extension with the Application it was asked to
    /// cover. If that app is Cactus itself, captures the token, re-applies
    /// the corrected plan, and returns true (the caller should render a
    /// blank/momentary shield — the very next open goes through).
    @discardableResult
    static func captureIfSelf(_ application: Application) -> Bool {
        guard let bundleID = application.bundleIdentifier,
              protectedBundleIDs.contains(bundleID),
              let token = application.token else { return false }

        var selfExempt = AppGroupStore.shared.loadSelfExemptState()
        if !selfExempt.applications.contains(token) {
            selfExempt.applications.insert(token)
            AppGroupStore.shared.saveSelfExemptState(selfExempt)
        }

        ShieldPlan.compute(
            rules: AppGroupStore.shared.loadRules(),
            selfExempt: selfExempt
        ).apply()
        return true
    }
}

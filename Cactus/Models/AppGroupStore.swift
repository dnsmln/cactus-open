import Foundation

final class AppGroupStore {
    static let shared = AppGroupStore()

    // Exposed so other types (e.g. HomeViewModel) can share the same suite
    // without duplicating the literal. Sourced from Info.plist (`AppGroupID`,
    // resolved at build time from the `APP_GROUP_ID` setting) so Debug and
    // Release builds can coexist on the same device with separate storage.
    // The literal below is only a fallback for a target whose Info.plist is
    // missing the key — set the real value in `project.yml`.
    static let suiteName: String = {
        Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String ?? "group.com.example.cactus"
    }()

    private let rulesKey = "cactus.rules"
    private let legacyRuleKey = "cactus.rule"
    // Global, not rule-suffixed: Cactus's own tokens are exempt from every
    // rule, so they aren't stored under one.
    private let selfExemptKey = "cactus.selfExempt"

    // lazy avoids re-creating the instance on every access. UserDefaults is
    // cached by the system per suite name, but force-unwrapping a computed
    // property meant a crash risk on every call if the entitlement was missing.
    private lazy var defaults: UserDefaults = UserDefaults(suiteName: Self.suiteName)!

    func saveRule(_ rule: CactusRule) {
        var rules = loadRules()
        if let idx = rules.firstIndex(where: { $0.id == rule.id }) {
            rules[idx] = rule
        } else {
            rules.append(rule)
        }
        persist(rules)
    }

    func loadRules() -> [CactusRule] {
        // Migrate single legacy rule to array format
        if let legacyData = defaults.data(forKey: legacyRuleKey),
           let legacyRule = try? JSONDecoder().decode(CactusRule.self, from: legacyData) {
            defaults.removeObject(forKey: legacyRuleKey)
            persist([legacyRule])
            return [legacyRule]
        }
        guard let data = defaults.data(forKey: rulesKey) else { return [] }
        // Decode element-by-element: a single corrupt rule (e.g. an
        // undecodable FamilyActivitySelection) must drop only itself. The old
        // all-or-nothing decode collapsed the whole list to [] — and the next
        // save would persist that, losing every rule permanently.
        let elements = (try? JSONDecoder().decode([FailableRule].self, from: data)) ?? []
        return elements.compactMap(\.rule)
    }

    /// Wraps a `CactusRule` decode so one element's failure doesn't abort the
    /// surrounding array decode.
    private struct FailableRule: Decodable {
        let rule: CactusRule?
        init(from decoder: Decoder) throws {
            rule = try? CactusRule(from: decoder)
        }
    }

    func deleteRule(id: UUID) {
        var rules = loadRules()
        rules.removeAll { $0.id == id }
        persist(rules)
    }

    private func persist(_ rules: [CactusRule]) {
        if let data = try? JSONEncoder().encode(rules) {
            defaults.set(data, forKey: rulesKey)
        }
    }

    // MARK: - Self-exempt tokens

    func loadSelfExemptState() -> SelfExemptState {
        guard let data = defaults.data(forKey: selfExemptKey),
              let state = try? JSONDecoder().decode(SelfExemptState.self, from: data) else {
            return SelfExemptState()
        }
        return state
    }

    func saveSelfExemptState(_ state: SelfExemptState) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: selfExemptKey)
        }
    }
}

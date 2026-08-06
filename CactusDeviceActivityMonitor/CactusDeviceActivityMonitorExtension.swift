import DeviceActivity
import Foundation
import ManagedSettings

class CactusDeviceActivityMonitorExtension: DeviceActivityMonitor {

    private let store = ManagedSettingsStore()

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        reapplyShields()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        // Parse the rule ID and check if it's still active (another block may keep it going).
        let id = ruleId(from: activity)
        let stillActive = id.flatMap { endedId in
            AppGroupStore.shared.loadRules().first { $0.id == endedId }?.isCurrentlyActive
        } ?? false
        reapplyShields(excluding: stillActive ? nil : id)
    }

    private func ruleId(from activity: DeviceActivityName) -> UUID? {
        // Shared with the writer side (DeviceActivityService) so the formats
        // can't drift; handles block, always-on, and legacy names.
        CactusActivityNaming.ruleId(fromActivityName: activity.rawValue)
    }

    private func reapplyShields(excluding endedId: UUID? = nil) {
        let rules = AppGroupStore.shared.loadRules().filter { $0.id != endedId }
        ShieldPlan.compute(
            rules: rules,
            selfExempt: AppGroupStore.shared.loadSelfExemptState()
        ).apply(to: store)
    }
}

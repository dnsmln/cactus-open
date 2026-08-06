import Foundation
import DeviceActivity

final class DeviceActivityService {
    static let shared = DeviceActivityService()

    private let center = DeviceActivityCenter()

    private func activityName(for ruleId: UUID, blockId: UUID) -> DeviceActivityName {
        DeviceActivityName("\(CactusActivityNaming.rulePrefix)\(ruleId.uuidString).block.\(blockId.uuidString)")
    }

    private func alwaysOnActivityName(for ruleId: UUID) -> DeviceActivityName {
        DeviceActivityName("\(CactusActivityNaming.rulePrefix)\(ruleId.uuidString).always")
    }

    /// All activity names that belong to a given rule (one per time block).
    private func activityNames(for rule: CactusRule) -> [DeviceActivityName] {
        rule.timeBlocks.map { activityName(for: rule.id, blockId: $0.id) }
    }

    private func stopAllMonitors(for rule: CactusRule) {
        center.stopMonitoring(activityNames(for: rule))
        // Legacy single-block monitor name
        center.stopMonitoring([DeviceActivityName("\(CactusActivityNaming.rulePrefix)\(rule.id.uuidString)")])
        // Always-on monitor name
        center.stopMonitoring([alwaysOnActivityName(for: rule.id)])
    }

    func scheduleRule(_ rule: CactusRule) throws {
        stopAllMonitors(for: rule)

        if rule.isAlways {
            let schedule = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: 0, minute: 0),
                intervalEnd:   DateComponents(hour: 23, minute: 59),
                repeats: true
            )
            try center.startMonitoring(alwaysOnActivityName(for: rule.id), during: schedule)
        } else {
            // Schedule one monitor per time block
            for block in rule.timeBlocks {
                let name = activityName(for: rule.id, blockId: block.id)
                let schedule = DeviceActivitySchedule(
                    intervalStart: block.startTime,
                    intervalEnd: block.endTime,
                    repeats: true
                )
                try center.startMonitoring(name, during: schedule)
            }
        }

        AppGroupStore.shared.saveRule(rule)
    }

    func cancelRule(_ rule: CactusRule) {
        stopAllMonitors(for: rule)
        AppGroupStore.shared.deleteRule(id: rule.id)
    }
}

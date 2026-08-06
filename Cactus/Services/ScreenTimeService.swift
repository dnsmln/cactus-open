import Combine
import Foundation
import FamilyControls
import ManagedSettings

final class ScreenTimeService: ObservableObject {
    static let shared = ScreenTimeService()

    @Published var isAuthorized: Bool

    private init() {
        isAuthorized = AuthorizationCenter.shared.authorizationStatus == .approved
    }

    func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            await MainActor.run {
                self.isAuthorized = true
            }
        } catch {
            print("FamilyControls authorization failed: \(error)")
        }
    }

    /// Re-reads iOS's source of truth for the permission. Called on app
    /// foreground: the user can revoke Screen Time access in Settings while
    /// the app is backgrounded, and `ManagedSettings` writes silently no-op
    /// once revoked — a stale `true` here would hide total enforcement
    /// failure.
    func refreshAuthorizationStatus() {
        isAuthorized = AuthorizationCenter.shared.authorizationStatus == .approved
    }

    // Shield writes live in ShieldPlan (shared with the monitor extension) —
    // this service now only owns the FamilyControls authorization lifecycle.
    // That includes the web-content filter the manual website list and the 18+
    // toggle ride on: `ShieldPlan.apply` writes it, so there is one place that
    // decides what the phone blocks.
}

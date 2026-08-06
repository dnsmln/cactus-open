import SwiftUI

private let contactShortcutType = AppConfiguration.contactShortcutType

/// No-op when no support address is configured — see `AppConfiguration`.
private func openContactEmail() {
    if let url = AppConfiguration.supportMailURL {
        UIApplication.shared.open(url)
    }
}

// The home screen quick action ("Not working for you?") is delivered through
// the UIScene lifecycle on iOS 13+. On iOS 26 the legacy
// `launchOptions[.shortcutItem]` path was deprecated, so we route both the
// cold-launch (`willConnectTo`) and warm-launch (`windowScene(performActionFor:)`)
// paths through a scene delegate.
final class CactusSceneDelegate: UIResponder, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let shortcut = connectionOptions.shortcutItem,
           shortcut.type == contactShortcutType {
            DispatchQueue.main.async { openContactEmail() }
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        if shortcutItem.type == contactShortcutType {
            openContactEmail()
            completionHandler(true)
        } else {
            completionHandler(false)
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = CactusSceneDelegate.self
        return config
    }
}

@main
struct CactusApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            HomeView()
        }
    }
}
